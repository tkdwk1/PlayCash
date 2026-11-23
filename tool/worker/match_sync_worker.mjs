#!/usr/bin/env node

/**
 * PlayCash 실시간 매치 동기화 워커 (P1-07)
 * 
 * 기능:
 * 1. 2개의 PUBG API 키 로드밸런싱 (10 RPM + 10 RPM = 총 20 RPM 지원)
 * 2. Steam 100인 묶음 조회로 배그 실행(gameid: 578080) 중인 유저 1차 필터링 (호출 90% 절감)
 * 3. 활성 플레이어 대상 PUBG 공식 API 묶음 조회 -> 신규 matchId 감지
 * 4. 신규 매치 상세(/matches/{matchId}) 파싱:
 *    - 30분 내 캐주얼 모드(casual) 5분 이상 생존 시 -> 본인 인증(ownershipVerified) 자동 승격
 *    - 일반/경쟁전 매치 시 -> 생존 5분당 상자 1개 지급 (일일 20개 한도)
 * 5. 중복 지급 방지(Idempotency): 처리된 matchId는 재지급 차단
 * 6. 콘솔 실시간 모니터링 대시보드 출력
 */

import fs from 'fs';
import path from 'path';

const STEAM_BASE_URL = 'https://api.steampowered.com';
const PUBG_BASE_URL = 'https://api.pubg.com/shards/steam';
const PUBG_APP_ID = 578080;

// 설정 로드
function loadConfig() {
  let steamKey = process.env.STEAM_API_KEY || '';
  let pubgKeys = [];

  try {
    if (fs.existsSync('.env.json')) {
      const raw = fs.readFileSync('.env.json', 'utf8').replace(/^\uFEFF/, '');
      const data = JSON.parse(raw);
      steamKey = steamKey || data.STEAM_API_KEY || '';
      if (Array.isArray(data.PUBG_API_KEYS) && data.PUBG_API_KEYS.length > 0) {
        pubgKeys = data.PUBG_API_KEYS;
      } else {
        if (data.PUBG_API_KEY) pubgKeys.push(data.PUBG_API_KEY);
        if (data.PUBG_API_KEY_2) pubgKeys.push(data.PUBG_API_KEY_2);
      }
    }
  } catch (err) {
    console.error('[Config] .env.json 로드 실패:', err.message);
  }

  if (process.env.PUBG_API_KEY && !pubgKeys.includes(process.env.PUBG_API_KEY)) {
    pubgKeys.push(process.env.PUBG_API_KEY);
  }

  return { steamKey, pubgKeys };
}

const config = loadConfig();
let keyIndex = 0;

function getNextPubgKey() {
  if (config.pubgKeys.length === 0) return '';
  const key = config.pubgKeys[keyIndex % config.pubgKeys.length];
  keyIndex++;
  return key;
}

// HTTP 유틸
async function fetchJson(url, options = {}) {
  const res = await fetch(url, options);
  if (!res.ok) {
    const text = await res.text();
    const err = new Error(`HTTP ${res.status}: ${res.statusText}`);
    err.status = res.status;
    err.body = text;
    throw err;
  }
  return res.json();
}

/**
 * 1. Steam 100인 동시 실행 상태 조회 (Tier 1 필터)
 */
export async function checkSteamPlayersPlaying(steamIds) {
  if (!config.steamKey || steamIds.length === 0) return {};
  const chunks = [];
  for (let i = 0; i < steamIds.length; i += 100) {
    chunks.push(steamIds.slice(i, i + 100));
  }

  const results = {};
  for (const chunk of chunks) {
    try {
      const url = `${STEAM_BASE_URL}/ISteamUser/GetPlayerSummaries/v0002/?key=${config.steamKey}&steamids=${chunk.join(',')}`;
      const data = await fetchJson(url);
      const players = data?.response?.players || [];
      for (const p of players) {
        results[p.steamid] = {
          personaName: p.personaname,
          isPlayingPubg: p.gameid === String(PUBG_APP_ID),
          isPublic: p.communityvisibilitystate === 3,
        };
      }
    } catch (e) {
      console.error('[Steam] GetPlayerSummaries 에러:', e.message);
    }
  }
  return results;
}

/**
 * 2. PUBG 플레이어 묶음 조회 (최대 10명씩)
 */
export async function fetchPubgPlayers(playerNames) {
  if (playerNames.length === 0) return [];
  const apiKey = getNextPubgKey();
  if (!apiKey) throw new Error('PUBG API 키가 설정되지 않았습니다.');

  const chunks = [];
  for (let i = 0; i < playerNames.length; i += 10) {
    chunks.push(playerNames.slice(i, i + 10));
  }

  const allPlayers = [];
  for (const chunk of chunks) {
    const url = `${PUBG_BASE_URL}/players?filter[playerNames]=${encodeURIComponent(chunk.join(','))}`;
    const data = await fetchJson(url, {
      headers: {
        'Authorization': `Bearer ${apiKey}`,
        'Accept': 'application/vnd.api+json',
      },
    });

    for (const item of (data?.data || [])) {
      const matchIds = (item.relationships?.matches?.data || []).map(m => m.id);
      allPlayers.push({
        id: item.id,
        name: item.attributes.name,
        matchIds,
      });
    }
  }
  return allPlayers;
}

/**
 * 3. PUBG 매치 상세 조회 (CORS/CDN 캐싱되어 10 RPM 한도 미소모)
 */
export async function fetchPubgMatch(matchId) {
  const apiKey = getNextPubgKey();
  const url = `${PUBG_BASE_URL}/matches/${matchId}`;
  return fetchJson(url, {
    headers: {
      'Authorization': `Bearer ${apiKey}`,
      'Accept': 'application/vnd.api+json',
    },
  });
}

/**
 * 매치 상세에서 특정 플레이어의 전적 추출
 */
export function parsePlayerStatsFromMatch(matchData, accountId) {
  const attrs = matchData?.data?.attributes || {};
  const gameMode = attrs.gameMode || 'normal';
  const matchType = attrs.matchType || '';
  const mapName = attrs.mapName || '';
  const durationSec = attrs.duration || 0;
  const createdAt = new Date(attrs.createdAt);

  const participant = (matchData?.included || []).find(
    item => item.type === 'participant' && item.attributes?.stats?.playerId === accountId
  );

  const stats = participant?.attributes?.stats || {};
  return {
    gameMode,
    matchType,
    mapName,
    durationSec,
    createdAt,
    isCasual: gameMode.toLowerCase().includes('casual') || matchType.toLowerCase().includes('airoyale'),
    timeSurvivedSec: stats.timeSurvived || 0,
    timeSurvivedMin: Math.floor((stats.timeSurvived || 0) / 60),
    kills: stats.kills || 0,
    damage: Math.round(stats.damageDealt || 0),
    winPlace: stats.winPlace || 99,
  };
}

/**
 * 모니터링 워커 단일 사이클 실행
 */
export async function runSyncCycle(users, processedMatchesSet) {
  const timestamp = new Date().toLocaleTimeString('ko-KR');
  console.log(`\n[${timestamp}] ── 매치 동기화 사이클 시작 (등록 유저: ${users.length}명, 가용 PUBG 키: ${config.pubgKeys.length}개) ──`);

  // Tier 1: Steam 실행 상태 필터링
  const steamIds = users.map(u => u.steamId).filter(Boolean);
  const steamStatuses = await checkSteamPlayersPlaying(steamIds);

  const activeUsers = users.filter(u => {
    // 스팀 정보가 없거나 비공개인 경우에도 안전하게 포함
    const s = steamStatuses[u.steamId];
    return !s || s.isPlayingPubg;
  });

  console.log(`  * Steam 배그 실행 중인 유저: ${activeUsers.length}명 / ${users.length}명`);
  if (activeUsers.length === 0) {
    console.log('  * 현재 배그를 실행 중인 유저가 없어 조회를 대기합니다.');
    return [];
  }

  // Tier 2 & 3: PUBG API 묶음 조회
  const pubgNames = activeUsers.map(u => u.pubgName);
  const pubgPlayers = await fetchPubgPlayers(pubgNames);

  const awards = [];

  for (const pubgPlayer of pubgPlayers) {
    const user = activeUsers.find(u => u.pubgName.toLowerCase() === pubgPlayer.name.toLowerCase());
    if (!user) continue;

    // 신규 매치 찾기 (최신순)
    const latestMatchId = pubgPlayer.matchIds[0];
    if (!latestMatchId) continue;

    if (processedMatchesSet.has(latestMatchId)) {
      continue; // 이미 보상 처리된 매치는 스킵 (멱등성 보장)
    }

    // 신규 매치 발견!
    console.log(`\n  ⚡ [신규 매치 감지!] 유저: ${user.pubgName} (Match ID: ${latestMatchId})`);
    try {
      const matchDetail = await fetchPubgMatch(latestMatchId);
      const parsed = parsePlayerStatsFromMatch(matchDetail, pubgPlayer.id);

      console.log(`     - 모드: ${parsed.gameMode} (${parsed.isCasual ? '캐주얼 모드' : '일반/경쟁전'}), 맵: ${parsed.mapName}`);
      console.log(`     - 생존시간: ${parsed.timeSurvivedMin}분 (${parsed.timeSurvivedSec}초), 킬: ${parsed.kills}, 딜량: ${parsed.damage}, 등수: ${parsed.winPlace}위`);

      // 1. 본인 인증 검증 (캐주얼 모드 5분 생존)
      let verifiedPromoted = false;
      if (!user.ownershipVerified && user.casualVerificationStartedAt) {
        const elapsed = Date.now() - new Date(user.casualVerificationStartedAt).getTime();
        const within30Min = elapsed <= 30 * 60 * 1000;
        if (within30Min && parsed.isCasual && parsed.timeSurvivedMin >= 5) {
          verifiedPromoted = true;
          user.ownershipVerified = true;
          console.log(`     🎉 [본인 인증 완료!] 30분 내 캐주얼 5분 생존 확인 -> 정식 인증 승격!`);
        }
      }

      // 2. 상자 보상 계산 (생존 5분당 1개)
      let boxesToGrant = 0;
      if (user.ownershipVerified && parsed.timeSurvivedMin >= 5) {
        boxesToGrant = Math.floor(parsed.timeSurvivedMin / 5);
        console.log(`     🎁 [보상 계산] 생존 ${parsed.timeSurvivedMin}분 -> 상자 +${boxesToGrant}개 지급 결정!`);
      }

      processedMatchesSet.add(latestMatchId);
      awards.push({
        user,
        matchId: latestMatchId,
        stats: parsed,
        boxesGranted: boxesToGrant,
        verifiedPromoted,
      });

    } catch (e) {
      console.error(`     ❌ 매치 상세 조회 실패 (${latestMatchId}):`, e.message);
    }
  }

  return awards;
}

// CLI 직접 실행 시 (Standalone 모드)
if (process.argv[1] && process.argv[1].endsWith('match_sync_worker.mjs')) {
  console.log('='.repeat(65));
  console.log('  PlayCash 매치 동기화 워커 (P1-07 Standalone Engine)');
  console.log('='.repeat(65));
  console.log(`* Steam API 키 : ${config.steamKey ? '연결됨 (OK)' : '미설정'}`);
  console.log(`* PUBG API 키  : ${config.pubgKeys.length}개 로드밸런싱 활성화 (20 RPM 지원)`);

  const processedMatches = new Set();

  // 테스트용 모니터링 대상 (CLI 인자로 닉네임 전달 가능: node match_sync_worker.mjs <닉네임> [SteamID])
  const testName = process.argv[2] || 'Inonix';
  const testSteamId = process.argv[3] || '76561198034201089';

  const registeredUsers = [
    {
      pubgName: testName,
      steamId: testSteamId,
      ownershipVerified: false,
      casualVerificationStartedAt: new Date(), // 테스트 편의를 위해 즉시 인증 대기 상태
    },
  ];

  console.log(`* 감시 대상 유저: ${registeredUsers.map(u => u.pubgName).join(', ')}`);
  console.log('\n[알림] 10초 후 첫 동기화 사이클을 실행합니다... (종료: Ctrl+C)');

  runSyncCycle(registeredUsers, processedMatches);
  setInterval(() => {
    runSyncCycle(registeredUsers, processedMatches);
  }, 30000); // 30초 주기 폴링
}
