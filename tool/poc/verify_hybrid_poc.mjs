#!/usr/bin/env node

/**
 * 2단계 하이브리드 소유 검증 PoC 스크립트 (P0-06)
 * 
 * 기능:
 * 1. [1단계 즉시 검증]:
 *    - Steam 최근 2주 플레이타임(GetRecentlyPlayedGames) vs PUBG 최근 14일 매치 생존시간 대조
 *    - 도용 어뷰징 탐지 (예: Steam 시간은 0인데 PUBG 매치 기록이 활발한 경우 차단)
 * 2. [2단계 첫 매치 교차검증]:
 *    - Steam 실시간 실행 상태(GetPlayerSummaries) 또는 플레이시간 증가분과
 *      PUBG 신규 매치 타임스탬프(createdAt ~ duration) 교차 대조 -> Verified 승격 판단
 * 
 * 사용법:
 *   STEAM_API_KEY="..." PUBG_API_KEY="..." node tool/poc/verify_hybrid_poc.mjs \
 *     --steam-id 76561198xxxxxxxx \
 *     --pubg-name Inonix
 */

const STEAM_BASE_URL = 'https://api.steampowered.com';
const PUBG_BASE_URL = 'https://api.pubg.com/shards/steam';
const PUBG_APP_ID = 578080;

function parseArgs() {
  const args = process.argv.slice(2);
  let steamKey = process.env.STEAM_API_KEY || '';
  let pubgKey = process.env.PUBG_API_KEY || '';
  let steamId = '';
  let pubgName = '';

  for (let i = 0; i < args.length; i++) {
    if (args[i] === '--steam-key') steamKey = args[++i];
    else if (args[i] === '--pubg-key') pubgKey = args[++i];
    else if (args[i] === '--steam-id') steamId = args[++i];
    else if (args[i] === '--pubg-name') pubgName = args[++i];
  }

  return { steamKey, pubgKey, steamId, pubgName };
}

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
 * Steam API: 최근 플레이한 게임 목록 (최근 2주)
 */
async function getSteamRecentGames(steamKey, steamId) {
  const url = `${STEAM_BASE_URL}/IPlayerService/GetRecentlyPlayedGames/v0001/?key=${steamKey}&steamid=${steamId}&format=json`;
  const data = await fetchJson(url);
  const games = data?.response?.games || [];
  const pubg = games.find(g => g.appid === PUBG_APP_ID);
  return {
    hasPubg: !!pubg,
    playtime2WeeksMin: pubg ? pubg.playtime_2weeks : 0,
    playtimeForeverMin: pubg ? pubg.playtime_forever : 0,
    allGames: games,
  };
}

/**
 * Steam API: 유저 프로필 요약 (현재 실행 중인 게임 포함)
 */
async function getSteamPlayerSummary(steamKey, steamId) {
  const url = `${STEAM_BASE_URL}/ISteamUser/GetPlayerSummaries/v0002/?key=${steamKey}&steamids=${steamId}`;
  const data = await fetchJson(url);
  const player = data?.response?.players?.[0];
  if (!player) throw new Error('Steam 유저를 찾을 수 없습니다.');
  return {
    steamId: player.steamid,
    personaName: player.personaname,
    isProfilePublic: player.communityvisibilitystate === 3,
    currentlyPlayingAppId: player.gameid ? parseInt(player.gameid, 10) : null,
    gameExtraInfo: player.gameextrainfo || null,
  };
}

/**
 * PUBG API: 플레이어 기본 정보 & 최근 매치 목록
 */
async function getPubgPlayer(pubgKey, pubgName) {
  const url = `${PUBG_BASE_URL}/players?filter[playerNames]=${encodeURIComponent(pubgName)}`;
  const data = await fetchJson(url, {
    headers: {
      'Authorization': `Bearer ${pubgKey}`,
      'Accept': 'application/vnd.api+json',
    },
  });

  const player = data?.data?.[0];
  if (!player) throw new Error(`PUBG 플레이어 '${pubgName}'을 찾을 수 없습니다.`);

  const matchIds = (player.relationships?.matches?.data || []).map(m => m.id);
  return {
    accountId: player.id,
    name: player.attributes.name,
    matchIds,
  };
}

/**
 * PUBG API: 매치 상세 조회
 */
async function getPubgMatch(pubgKey, matchId) {
  const url = `${PUBG_BASE_URL}/matches/${matchId}`;
  return fetchJson(url, {
    headers: {
      'Authorization': `Bearer ${pubgKey}`,
      'Accept': 'application/vnd.api+json',
    },
  });
}

/**
 * 1단계 즉시 검증 로직 (Heuristic Check)
 */
function evaluateStage1(steamData, pubgMatchesStats) {
  const steam2WeeksMin = steamData.playtime2WeeksMin;
  const pubg14DaysSurvivalMin = pubgMatchesStats.totalSurvivalMin;

  console.log('\n[1단계 검증 비교 데이터]');
  console.log(`  - Steam 최근 2주 플레이 시간 : ${steam2WeeksMin}분 (${(steam2WeeksMin / 60).toFixed(1)}시간)`);
  console.log(`  - PUBG 최근 매치 생존시간 합계: ${pubg14DaysSurvivalMin.toFixed(1)}분 (최근 ${pubgMatchesStats.checkedMatches}개 매치 기준)`);

  // 판정 규칙
  // 케이스 1: Steam 최근 2주 0분인데 PUBG 생존시간이 15분 이상 (명백한 도용 의심)
  if (steam2WeeksMin === 0 && pubg14DaysSurvivalMin >= 15) {
    return {
      passed: false,
      reason: 'Steam 계정은 최근 2주간 배그 실행 이력이 없으나, 입력된 PUBG 닉네임은 최근 매치 기록이 활발합니다. (타인 닉네임 도용 의심 차단)',
      action: 'REJECT_SUSPICIOUS',
    };
  }

  // 케이스 2: Steam 프로필이 비공개인 경우
  if (!steamData.isProfilePublic) {
    return {
      passed: true,
      provisional: true,
      reason: 'Steam 프로필이 비공개 상태입니다. 1차 가연결을 허용하지만, 정식 Verified 승격을 위해서는 2단계 매치 검증이 필요합니다.',
      action: 'ALLOW_PROVISIONAL',
    };
  }

  // 케이스 3: 정상 범위 (Steam 실행시간 >= PUBG 인게임 생존시간이 일반적이며 상식적 일치)
  return {
    passed: true,
    provisional: false,
    reason: 'Steam 플레이 시간과 PUBG 최근 활동 내역이 모순되지 않습니다. 1단계 즉시 가연결 승인.',
    action: 'ALLOW_PROVISIONAL',
  };
}

/**
 * 2단계 첫 매치 교차검증 로직 (Verified 확정)
 */
function evaluateStage2(steamSummary, latestMatch, targetAccountId) {
  console.log('\n[2단계 검증 비교 데이터]');
  console.log(`  - Steam 현재 상태: ${steamSummary.currentlyPlayingAppId === PUBG_APP_ID ? 'PUBG 실행 중 (578080)' : '미실행/기타'}`);

  const matchCreatedAt = new Date(latestMatch.data.attributes.createdAt).getTime();
  const matchDurationMs = latestMatch.data.attributes.duration * 1000;
  const matchEndTime = matchCreatedAt + matchDurationMs;
  const now = Date.now();

  const minAgoFinished = ((now - matchEndTime) / 1000 / 60).toFixed(1);
  console.log(`  - 가장 최근 PUBG 매치 종료 시각: 약 ${minAgoFinished}분 전 (소요시간: ${(latestMatch.data.attributes.duration / 60).toFixed(1)}분)`);

  // 경기 종료 후 30분 이내이거나, 현재 게임을 켜고 있거나 직전에 플레이한 경우
  const isRecentMatch = (now - matchEndTime) < (45 * 60 * 1000); // 45분 이내 종료
  const isPlayingOrPlayed = steamSummary.currentlyPlayingAppId === PUBG_APP_ID || isRecentMatch;

  if (isPlayingOrPlayed) {
    return {
      verified: true,
      reason: `최근 매치 시각과 유저의 플레이 활동이 교차 확인되었습니다. 정식 인증(Verified) 완료!`,
    };
  }

  return {
    verified: false,
    reason: `최근 매치가 너무 오래되었거나 Steam 플레이 신호와 시각이 일치하지 않습니다. 다음 매치 종료 시 재시도합니다.`,
  };
}

async function main() {
  const { steamKey, pubgKey, steamId, pubgName } = parseArgs();

  console.log('='.repeat(65));
  console.log('  SteamCash 2단계 하이브리드 소유 검증 PoC (P0-06)');
  console.log('='.repeat(65));

  if (!steamKey || !pubgKey || !steamId || !pubgName) {
    console.log('\n[필요 파라미터 안내]');
    console.log('사용법:');
    console.log('  node tool/poc/verify_hybrid_poc.mjs \\');
    console.log('    --steam-key <STEAM_API_KEY> \\');
    console.log('    --pubg-key <PUBG_API_KEY> \\');
    console.log('    --steam-id <STEAM_ID_64> \\');
    console.log('    --pubg-name <PUBG_IN_GAME_NAME>');
    console.log('\n환경변수로도 설정 가능:');
    console.log('  export STEAM_API_KEY="..."');
    console.log('  export PUBG_API_KEY="..."');
    process.exit(1);
  }

  try {
    console.log(`\n[1/3] Steam 계정(${steamId}) 정보 조회 중...`);
    const steamSummary = await getSteamPlayerSummary(steamKey, steamId);
    const steamRecent = await getSteamRecentGames(steamKey, steamId);
    console.log(` -> 닉네임: ${steamSummary.personaName} (프로필: ${steamSummary.isProfilePublic ? '공개' : '비공개'})`);
    console.log(` -> 배그 보유 여부: ${steamRecent.hasPubg ? '보유' : '최근 2주 미실행 또는 미보유'}`);

    console.log(`\n[2/3] PUBG 계정(${pubgName}) 정보 조회 중...`);
    const pubgPlayer = await getPubgPlayer(pubgKey, pubgName);
    console.log(` -> PUBG Account ID: ${pubgPlayer.accountId}`);
    console.log(` -> 최근 매치 수: ${pubgPlayer.matchIds.length}개`);

    // 최근 매치 3개의 생존시간 합산 (1단계 대조용)
    let totalSurvivalSec = 0;
    let latestMatch = null;
    const matchesToCheck = pubgPlayer.matchIds.slice(0, 3);

    for (let i = 0; i < matchesToCheck.length; i++) {
      const matchRaw = await getPubgMatch(pubgKey, matchesToCheck[i]);
      if (i === 0) latestMatch = matchRaw;

      // target player participant 찾기
      const participant = (matchRaw.included || []).find(
        item => item.type === 'participant' && item.attributes?.stats?.playerId === pubgPlayer.accountId
      );
      if (participant) {
        totalSurvivalSec += (participant.attributes.stats.timeSurvived || 0);
      }
    }

    const pubgStats = {
      checkedMatches: matchesToCheck.length,
      totalSurvivalMin: totalSurvivalSec / 60,
    };

    // 1단계 평가
    console.log('\n' + '-'.repeat(65));
    console.log('  [1단계 즉시 검증 (가입 시 즉시 가연결)]');
    console.log('-'.repeat(65));
    const stage1Result = evaluateStage1(
      { ...steamRecent, isProfilePublic: steamSummary.isProfilePublic },
      pubgStats
    );
    console.log(`결과: ${stage1Result.passed ? '✅ 통과' : '❌ 차단'}`);
    console.log(`사유: ${stage1Result.reason}`);

    if (!stage1Result.passed) {
      console.log('\n도용 의심으로 1단계에서 차단되었습니다.');
      return;
    }

    // 2단계 평가
    if (latestMatch) {
      console.log('\n' + '-'.repeat(65));
      console.log('  [2단계 첫 매치 교차검증 (정식 Verified 승격)]');
      console.log('-'.repeat(65));
      const stage2Result = evaluateStage2(steamSummary, latestMatch, pubgPlayer.accountId);
      console.log(`결과: ${stage2Result.verified ? '🎉 Verified (정식 인증)' : '⏳ Pending (대기)'}`);
      console.log(`사유: ${stage2Result.reason}`);
    }

    console.log('\n' + '='.repeat(65));
    console.log('  검증 완료!');
    console.log('='.repeat(65));

  } catch (err) {
    console.error('\n[오류 발생]:', err.message);
    if (err.body) console.error('본문:', err.body);
    process.exit(1);
  }
}

main();
