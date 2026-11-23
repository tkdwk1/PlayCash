#!/usr/bin/env node

/**
 * PUBG API PoC 스크립트 (P0-07)
 * 
 * 기능:
 * 1. 닉네임 묶음 조회 (최대 10명) -> accountId 및 최근 매치 목록 획득
 * 2. 최근 매치 상세 조회 -> 순위, 킬, 딜량, 생존시간(timeSurvived), 팀 로스터 파싱
 * 3. SteamCash 이코노미 규칙에 따른 상자 보상 계산 시뮬레이션 (생존 5분당 1개)
 * 4. API Rate Limit 상태 점검
 * 
 * 사용법:
 *   PUBG_API_KEY="YOUR_KEY" node tool/poc/pubg_api_poc.mjs <닉네임1> [닉네임2...]
 *   또는
 *   node tool/poc/pubg_api_poc.mjs --key YOUR_KEY <닉네임1>
 */

import fs from 'fs';

const BASE_URL = 'https://api.pubg.com/shards/steam';

function loadEnvKey() {
  if (process.env.PUBG_API_KEY) return process.env.PUBG_API_KEY;
  try {
    if (fs.existsSync('.env.json')) {
      const data = JSON.parse(fs.readFileSync('.env.json', 'utf8'));
      return data.PUBG_API_KEY || '';
    }
  } catch (_) {}
  return '';
}

function parseArgs() {
  const args = process.argv.slice(2);
  let apiKey = loadEnvKey();
  const names = [];

  for (let i = 0; i < args.length; i++) {
    if (args[i] === '--key' || args[i] === '-k') {
      apiKey = args[++i];
    } else if (args[i].startsWith('--key=')) {
      apiKey = args[i].split('=')[1];
    } else if (!args[i].startsWith('-')) {
      // 쉼표로 구분된 이름도 분리
      names.push(...args[i].split(',').map(s => s.trim()).filter(Boolean));
    }
  }

  return { apiKey, names };
}

async function fetchPubg(endpoint, apiKey) {
  const url = `${BASE_URL}${endpoint}`;
  const response = await fetch(url, {
    method: 'GET',
    headers: {
      'Authorization': `Bearer ${apiKey}`,
      'Accept': 'application/vnd.api+json',
    },
  });

  const rateLimit = {
    limit: response.headers.get('x-ratelimit-limit'),
    remaining: response.headers.get('x-ratelimit-remaining'),
    reset: response.headers.get('x-ratelimit-reset'),
  };

  if (!response.ok) {
    const errorBody = await response.text();
    const err = new Error(`HTTP ${response.status} ${response.statusText}`);
    err.status = response.status;
    err.body = errorBody;
    err.rateLimit = rateLimit;
    throw err;
  }

  const json = await response.json();
  return { data: json, rateLimit };
}

/**
 * 1. 플레이어 묶음 조회 (최대 10명)
 */
async function getPlayersByNames(names, apiKey) {
  if (names.length > 10) {
    throw new Error('PUBG API는 1회 요청당 최대 10명의 닉네임만 지원합니다.');
  }
  const filter = encodeURIComponent(names.join(','));
  const res = await fetchPubg(`/players?filter[playerNames]=${filter}`, apiKey);
  return res;
}

/**
 * 2. 매치 상세 조회
 */
async function getMatchDetails(matchId, apiKey) {
  const res = await fetchPubg(`/matches/${matchId}`, apiKey);
  return res;
}

/**
 * 매치 데이터 파싱 헬퍼
 */
function parseMatch(matchData, targetAccountIds = []) {
  const { data, included } = matchData;
  const matchInfo = {
    matchId: data.id,
    createdAt: data.attributes.createdAt,
    duration: data.attributes.duration, // 초
    gameMode: data.attributes.gameMode,
    mapName: data.attributes.mapName,
    matchType: data.attributes.matchType,
  };

  // participants, rosters 분리
  const participants = new Map();
  const rosters = [];

  for (const item of (included || [])) {
    if (item.type === 'participant') {
      participants.set(item.id, item.attributes.stats);
    } else if (item.type === 'roster') {
      const memberParticipantIds = item.relationships?.participants?.data?.map(p => p.id) || [];
      rosters.push({
        rosterId: item.id,
        rank: item.attributes.stats.rank,
        teamId: item.attributes.stats.teamId,
        participantIds: memberParticipantIds,
      });
    }
  }

  // 타겟 플레이어의 스탯 추출
  const targetStats = [];
  for (const [partId, stats] of participants.entries()) {
    if (targetAccountIds.length === 0 || targetAccountIds.includes(stats.playerId)) {
      // 해당 참가자가 속한 로스터 찾기
      const roster = rosters.find(r => r.participantIds.includes(partId));
      const teamMates = (roster?.participantIds || [])
        .map(id => participants.get(id))
        .filter(Boolean);

      // 생존 시간 기반 시간 보상 상자 계산 (5분당 1상자)
      const survivalMinutes = Math.floor(stats.timeSurvived / 60);
      const boxesEarned = Math.floor(survivalMinutes / 5);

      targetStats.push({
        playerId: stats.playerId,
        name: stats.name,
        rank: stats.winPlace,
        kills: stats.kills,
        assists: stats.assists,
        damageDealt: Math.round(stats.damageDealt),
        timeSurvivedSec: Math.round(stats.timeSurvived),
        timeSurvivedMin: (stats.timeSurvived / 60).toFixed(1),
        deathType: stats.deathType,
        calculatedBoxes: boxesEarned,
        teamRank: roster?.rank,
        teamSize: teamMates.length,
        teamMates: teamMates.map(m => m.name),
      });
    }
  }

  return { matchInfo, targetStats };
}

async function main() {
  const { apiKey, names } = parseArgs();

  console.log('='.repeat(60));
  console.log('  PUBG API PoC - 닉네임 및 매치 파싱 검증 (P0-07)');
  console.log('='.repeat(60));

  if (!apiKey) {
    console.error('\n[오류] PUBG API 키가 필요합니다.');
    console.error('사용법:');
    console.error('  export PUBG_API_KEY="YOUR_KEY"');
    console.error('  node tool/poc/pubg_api_poc.mjs <닉네임1> [닉네임2...]');
    console.error('  또는');
    console.error('  node tool/poc/pubg_api_poc.mjs --key YOUR_KEY <닉네임1>');
    process.exit(1);
  }

  const queryNames = names.length > 0 ? names : ['Inonix']; // 기본 샘플 닉네임 (유명 프로게이머)
  console.log(`\n[1/3] 플레이어 묶음 조회 요청 (대상: ${queryNames.join(', ')})`);

  try {
    const { data: playersData, rateLimit } = await getPlayersByNames(queryNames, apiKey);
    console.log(` -> 성공 (남은 Rate Limit: ${rateLimit.remaining} / ${rateLimit.limit})`);

    const players = playersData.data || [];
    if (players.length === 0) {
      console.log(' -> 조회 결과 없음 (해당 닉네임의 Steam PUBG 플레이어를 찾을 수 없습니다).');
      return;
    }

    const playerMap = new Map();
    for (const p of players) {
      const matchIds = (p.relationships?.matches?.data || []).map(m => m.id);
      playerMap.set(p.id, {
        accountId: p.id,
        name: p.attributes.name,
        matchIds,
      });

      console.log(`\n  * 플레이어: ${p.attributes.name}`);
      console.log(`    - Account ID : ${p.id}`);
      console.log(`    - 최근 매치 수: ${matchIds.length}개`);
      if (matchIds.length > 0) {
        console.log(`    - 최근 매치 ID (최신 3개): ${matchIds.slice(0, 3).join(', ')}`);
      }
    }

    // 첫 번째 플레이어의 가장 최근 매치 상세 조회
    const firstPlayer = players[0];
    const latestMatchId = firstPlayer.relationships?.matches?.data?.[0]?.id;

    if (!latestMatchId) {
      console.log('\n[2/3] 최근 매치 기록이 없습니다.');
      return;
    }

    console.log(`\n[2/3] 최근 매치 상세 조회 (${latestMatchId})`);
    const { data: matchRaw, rateLimit: matchRateLimit } = await getMatchDetails(latestMatchId, apiKey);
    console.log(` -> 성공 (남은 Rate Limit: ${matchRateLimit.remaining} / ${matchRateLimit.limit})`);

    console.log('\n[3/3] 매치 상세 및 보상 계산 파싱 결과');
    const targetAccountIds = Array.from(playerMap.keys());
    const parsed = parseMatch(matchRaw, targetAccountIds);

    console.log(`  * 경기 모드 : ${parsed.matchInfo.gameMode} (${parsed.matchInfo.matchType})`);
    console.log(`  * 맵        : ${parsed.matchInfo.mapName}`);
    console.log(`  * 경기 일시 : ${parsed.matchInfo.createdAt}`);
    console.log(`  * 총 시간   : ${Math.round(parsed.matchInfo.duration / 60)}분 (${parsed.matchInfo.duration}초)`);

    console.log('\n  [대상 유저 플레이 통계 & 상자 보상]');
    for (const stat of parsed.targetStats) {
      console.log(`  - 닉네임: ${stat.name} (순위: ${stat.rank}등 ${stat.rank === 1 ? '🍗 치킨!' : ''})`);
      console.log(`    * K/A/D      : ${stat.kills}킬 / ${stat.assists}어시 / 피해량 ${stat.damageDealt}`);
      console.log(`    * 생존 시간  : ${stat.timeSurvivedMin}분 (${stat.timeSurvivedSec}초)`);
      console.log(`    * 팀 로스터  : ${stat.teamSize}명 (${stat.teamMates.join(', ')})`);
      console.log(`    * 상자 지급분: ${stat.calculatedBoxes}개 (생존 5분당 1개 규칙 적용)`);
      console.log(`    * 사망 원인  : ${stat.deathType}`);
    }

    console.log('\n' + '='.repeat(60));
    console.log('  PoC 검증 완료: 정상적으로 닉네임->accountId->매치->생존시간 파싱 가능');
    console.log('='.repeat(60));

  } catch (err) {
    console.error('\n[API 요청 실패]:', err.message);
    if (err.body) {
      console.error('응답 본문:', err.body);
    }
    if (err.rateLimit) {
      console.error('Rate Limit:', err.rateLimit);
    }
    process.exit(1);
  }
}

main();
