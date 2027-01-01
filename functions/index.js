/**
 * PlayCash Firebase Cloud Functions (2nd Gen)
 * 5분 주기 실시간 매치 감지 및 상자 자동 적립 스케줄러 워커
 * 
 * 비용 0원 보장 최적화:
 * - memory: 256MiB (컴퓨팅 소비 최소화)
 * - minInstances: 0 (유휴 대기 비용 0원)
 * - maxInstances: 1 (동시 중복 실행 방지)
 * - schedule: every 5 minutes (월 8,640회 실행 -> 구글 월 200만 회 무료 쿼터의 0.4%)
 */

const { onSchedule } = require("firebase-functions/v2/scheduler");
const { onCall, HttpsError } = require("firebase-functions/v2/https");
const { logger } = require("firebase-functions");
const admin = require("firebase-admin");
const vm = require("vm");

admin.initializeApp();
const db = admin.firestore();

const STEAM_BASE_URL = "https://api.steampowered.com";
const PUBG_APP_ID = 578080;

function getPubgBaseUrl(platform) {
  const shard = platform === "kakao" ? "kakao" : "steam";
  return `https://api.pubg.com/shards/${shard}`;
}

function resolveNotificationChannel(settings = {}) {
  const popup = settings.alarmPopupEnabled !== false;
  const vibration = settings.alarmVibrationEnabled !== false;
  if (popup && vibration) return { channelId: "playcash_rewards_pv", priority: "high" };
  if (popup && !vibration) return { channelId: "playcash_rewards_p", priority: "high" };
  if (!popup && vibration) return { channelId: "playcash_rewards_v", priority: "normal" };
  return { channelId: "playcash_rewards_silent", priority: "normal" };
}

/**
 * P1-11: 안전한 FCM 푸시 발송 (알림 설정 반영 + 유효하지 않은 토큰이면 user 문서에서 정리)
 */
async function sendPushSafe(userRef, token, { title, body, data = {} }) {
  if (!token) return;
  try {
    let settings = {};
    try {
      const userSnap = await userRef.get();
      settings = userSnap.exists ? userSnap.data()?.notificationSettings || {} : {};
    } catch (_) {}

    if (settings.pushEnabled === false) {
      return;
    }
    const { channelId, priority } = resolveNotificationChannel(settings);

    await admin.messaging().send({
      token,
      notification: { title, body },
      data,
      android: {
        priority,
        notification: { channelId },
      },
    });
  } catch (err) {
    const code = err?.errorInfo?.code || err?.code || "";
    logger.warn(`FCM 발송 실패 (${code}):`, err.message);
    if (
      code === "messaging/registration-token-not-registered" ||
      code === "messaging/invalid-registration-token"
    ) {
      await userRef.update({
        fcmToken: admin.firestore.FieldValue.delete(),
      }).catch(() => {});
    }
  }
}

// API 키 로드 (환경변수 또는 Secret)
function getApiKeys() {
  const steamKey = process.env.STEAM_API_KEY || "C05F92A438938A9C4BAD302127319A0A";
  const pubgKeys = [
    process.env.PUBG_API_KEY || "eyJ0eXAiOiJKV1QiLCJhbGciOiJIUzI1NiJ9.eyJqdGkiOiI2NTUzZTc4MC0zMTdkLTAxM2YtZjA5ZC03NjQ4ZmM0MTg5YjMiLCJpc3MiOiJnYW1lbG9ja2VyIiwiaWF0IjoxNzc4NzMzODE3LCJwdWIiOiJibHVlaG9sZSIsInRpdGxlIjoicHViZyIsImFwcCI6InN0ZWFtY2FzaCJ9.GL37ZaGo2x9UEkjToAuggsUVdqJ5xhmvGBYrDaXam5k",
    process.env.PUBG_API_KEY_2 || "eyJ0eXAiOiJKV1QiLCJhbGciOiJIUzI1NiJ9.eyJqdGkiOiIxYjY1NWYxMC1iYTk5LTAxM2YtNTc3MS0wNjEzYTJjNDZmYTIiLCJpc3MiOiJnYW1lbG9ja2VyIiwiaWF0IjoxNzkzODA5MDI4LCJwdWIiOiJibHVlaG9sZSIsInRpdGxlIjoicHViZyIsImFwcCI6Ii05Njk1N2U1Yi0yZDRjLTQ4MzEtOWEzOS1kOGIzM2RjYjUxOGYifQ.y5alQiWFN-yjWxOzmGCTef6O1mwPN9aA0eIS6sG4xPc",
  ];
  return { steamKey, pubgKeys };
}

let keyRoundRobin = 0;
function getNextPubgKey(pubgKeys) {
  const key = pubgKeys[keyRoundRobin % pubgKeys.length];
  keyRoundRobin++;
  return key;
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

// ══════════════════════════════════════════════════════════════════
// P1-08: 시간 보상 & 일일/주간 미션 8종/7종 서버 자동 판정 및 보상
// ══════════════════════════════════════════════════════════════════

const DAILY_MISSION_CONFIG = {
  first_match: { target: 1, rewardBoxes: 1, name: "오늘 첫 매치 완주" },
  survive_60m: { target: 60, rewardBoxes: 1, name: "일일 누적 60분" },
  survive_120m: { target: 120, rewardBoxes: 2, name: "일일 누적 120분" },
  kills_5: { target: 5, rewardBoxes: 1, name: "일일 누적 5킬" },
  kills_12: { target: 12, rewardBoxes: 2, name: "일일 누적 12킬" },
  damage_1500: { target: 1500, rewardBoxes: 1, name: "일일 누적 딜량 1,500" },
  top10_3: { target: 3, rewardBoxes: 2, name: "TOP 10 진입 3회" },
  win_1: { target: 1, rewardBoxes: 2, name: "치킨 1회 (1위)" },
};

const WEEKLY_MISSION_CONFIG = {
  w_play_days_5: { target: 5, rewardBoxes: 3, name: "주간 5일 플레이" },
  w_daily_clear_3: { target: 3, rewardBoxes: 4, name: "일일 미션 올클리어 3회" },
  w_survive_600m: { target: 600, rewardBoxes: 3, name: "주간 누적 600분" },
  w_kills_50: { target: 50, rewardBoxes: 3, name: "주간 누적 50킬" },
  w_damage_10000: { target: 10000, rewardBoxes: 2, name: "주간 누적 딜량 10,000" },
  w_top10_15: { target: 15, rewardBoxes: 2, name: "주간 TOP 10 15회" },
  w_win_3: { target: 3, rewardBoxes: 3, name: "주간 치킨 3회" },
};

function getKstDate(d = new Date()) {
  return new Date(d.getTime() + 9 * 60 * 60 * 1000);
}

function getDailyPeriodKey(now = new Date()) {
  const kst = getKstDate(now);
  let y = kst.getUTCFullYear();
  let m = kst.getUTCMonth();
  let date = kst.getUTCDate();
  const hour = kst.getUTCHours();
  if (hour < 6) {
    const prev = new Date(Date.UTC(y, m, date - 1));
    y = prev.getUTCFullYear();
    m = prev.getUTCMonth();
    date = prev.getUTCDate();
  }
  const mm = String(m + 1).padStart(2, "0");
  const dd = String(date).padStart(2, "0");
  return `${y}-${mm}-${dd}`;
}

function getWeeklyPeriodKey(now = new Date()) {
  const kst = getKstDate(now);
  let y = kst.getUTCFullYear();
  let m = kst.getUTCMonth();
  let date = kst.getUTCDate();
  const hour = kst.getUTCHours();
  let dailyDate = new Date(Date.UTC(y, m, date));
  if (hour < 6) {
    dailyDate = new Date(Date.UTC(y, m, date - 1));
  }
  const jsDay = dailyDate.getUTCDay();
  const flutterWeekday = jsDay === 0 ? 7 : jsDay;
  const daysBack = (flutterWeekday - 3 + 7) % 7; // Wednesday = 3 (06:00 KST)
  const wedDate = new Date(dailyDate.getTime() - daysBack * 24 * 60 * 60 * 1000);
  const wy = wedDate.getUTCFullYear();
  const wm = String(wedDate.getUTCMonth() + 1).padStart(2, "0");
  const wd = String(wedDate.getUTCDate()).padStart(2, "0");
  return `${wy}-${wm}-${wd}`;
}

function initDailyMissionsData() {
  const missions = {};
  for (const [id, def] of Object.entries(DAILY_MISSION_CONFIG)) {
    missions[id] = {
      progress: 0,
      target: def.target,
      completed: false,
      claimed: false,
      rewardBoxes: def.rewardBoxes,
      name: def.name,
    };
  }
  return missions;
}

function initWeeklyMissionsData() {
  const missions = {};
  for (const [id, def] of Object.entries(WEEKLY_MISSION_CONFIG)) {
    missions[id] = {
      progress: 0,
      target: def.target,
      completed: false,
      claimed: false,
      rewardBoxes: def.rewardBoxes,
      name: def.name,
    };
  }
  return missions;
}

const PUBG_MAP_NAMES = {
  Baltic_Main: "에란겔",
  Erangel_Main: "에란겔",
  Erangel: "에란겔",
  Desert_Main: "미라마",
  Miramar: "미라마",
  Savage_Main: "사녹",
  Sanhok: "사녹",
  DihorOtok_Main: "비켄디",
  Snow_Main: "비켄디",
  Vikendi: "비켄디",
  Tiger_Main: "태이고",
  Tiger: "태이고",
  Taego: "태이고",
  태고: "태이고",
  Kiki_Main: "데스턴",
  Deston: "데스턴",
  Neon_Main: "론도",
  Rondo: "론도",
  Summerland_Main: "카라킨",
  Karakin: "카라킨",
  Chimera_Main: "파라모",
  Paramo: "파라모",
  Heaven_Main: "헤이븐",
  Haven: "헤이븐",
  Range_Main: "훈련장",
  Boardwalk_Main: "아케이드",
  Italie_Main: "리알토",
};

function formatPubgMapName(rawMap) {
  if (!rawMap) return "에란겔";
  const key = String(rawMap).trim();
  if (PUBG_MAP_NAMES[key]) return PUBG_MAP_NAMES[key];
  const stripped = key.replace(/_Main$/i, "");
  return PUBG_MAP_NAMES[stripped] || stripped;
}

let legacyRootMatchesMigrated = false;

/**
 * 루트 `/matches` 컬렉션에 남아있는 레거시 문서들을 유저별 `/users/{uid}/matches/{matchId}` 서브컬렉션으로 자동 이관 후 삭제
 * (이관 시 구 맵 표기 "태고" → "태이고" 보정 및 playedAt 필드 보장)
 */
async function migrateLegacyRootMatchesOnce() {
  if (legacyRootMatchesMigrated) return;
  try {
    const snap = await db.collection("matches").limit(200).get();
    if (snap.empty) {
      legacyRootMatchesMigrated = true;
      return;
    }

    let ops = 0;
    let batch = db.batch();
    for (const doc of snap.docs) {
      const d = doc.data() || {};
      const uid = d.uid || (doc.id.includes("_") ? doc.id.split("_")[0] : null);
      const matchId =
        d.matchId ||
        (uid && doc.id.startsWith(`${uid}_`) ? doc.id.slice(uid.length + 1) : doc.id);

      if (uid && matchId) {
        const subRef = db.collection("users").doc(uid).collection("matches").doc(matchId);
        const fixedMap = formatPubgMapName(d.rawMapName || d.mapName);
        const playedTs =
          d.playedAt ||
          (d.matchCreatedAt
            ? admin.firestore.Timestamp.fromMillis(new Date(d.matchCreatedAt).getTime())
            : null) ||
          d.processedAt ||
          admin.firestore.FieldValue.serverTimestamp();

        batch.set(
          subRef,
          {
            ...d,
            uid,
            matchId,
            mapName: fixedMap,
            playedAt: playedTs,
          },
          { merge: true }
        );
        ops++;
      }
      batch.delete(doc.ref);
      ops++;

      if (ops >= 400) {
        await batch.commit();
        batch = db.batch();
        ops = 0;
      }
    }
    if (ops > 0) {
      await batch.commit();
    }
    logger.info(`📦 [레거시 매치 이관 완료] 루트 matches ${snap.size}건을 users/{uid}/matches로 이동 완료`);
    if (snap.size < 200) {
      legacyRootMatchesMigrated = true;
    }
  } catch (e) {
    logger.warn("레거시 matches 이관 경고:", e.message);
  }
}

function isExcludedArcadeOrEventMatch(rawMode, rawMatchType, isCustomMatch) {
  if (isCustomMatch) return true;
  const m = String(rawMode || "").toLowerCase();
  const t = String(rawMatchType || "official").toLowerCase();
  if (
    t === "arcade" ||
    t === "event" ||
    t === "seasonal" ||
    t === "custom" ||
    t === "training"
  ) {
    return true;
  }
  const arcadeModes = ["tdm", "ibr", "hotdrop", "bluebomb", "conquest", "zombie", "war", "lab"];
  return arcadeModes.some((k) => m === k || m.includes(k));
}

function formatPubgGameMode(rawMode, rawMatchType, isCasual) {
  const m = String(rawMode || "squad").toLowerCase();
  const t = String(rawMatchType || "official").toLowerCase();
  if (isCasual) return "캐주얼 스쿼드";
  if (m === "tdm") return "팀 데스매치";
  if (m === "ibr") return "인텐스 배틀로얄";
  if (m === "hotdrop") return "핫 드롭";
  if (m.includes("bluebomb")) return "블루밤 러시";
  const prefix =
    t === "competitive"
      ? "경쟁전 "
      : t === "arcade"
        ? "아케이드 "
        : t === "event" || t === "seasonal"
          ? "이벤트 "
          : "";
  if (m === "solo") return `${prefix}솔로`;
  if (m === "solo-fpp") return `${prefix}솔로 FPP`;
  if (m === "duo") return `${prefix}듀오`;
  if (m === "duo-fpp") return `${prefix}듀오 FPP`;
  if (m === "squad") return `${prefix}스쿼드`;
  if (m === "squad-fpp") return `${prefix}스쿼드 FPP`;
  if (m === "esports-squad") return "이스포츠 스쿼드";
  if (m === "esports-squad-fpp") return "이스포츠 스쿼드 FPP";
  return `${prefix}${rawMode}`;
}

const BOX_LIFETIME_MS = 24 * 60 * 60 * 1000;
const BOX_OPEN_GRACE_MS = 2 * 60 * 1000;

function pruneBoxExpiries(rawList, nowMs = Date.now()) {
  if (!Array.isArray(rawList)) return [];
  const cutoff = nowMs - BOX_OPEN_GRACE_MS;
  return rawList
    .map((item) => {
      const ms = new Date(item).getTime();
      return Number.isNaN(ms) ? null : ms;
    })
    .filter((ms) => ms !== null && ms > cutoff)
    .sort((a, b) => a - b)
    .map((ms) => new Date(ms).toISOString());
}

function appendBoxExpiries(rawList, count, expMs, nowMs = Date.now()) {
  const pruned = pruneBoxExpiries(rawList, nowMs);
  if (count > 0 && expMs > nowMs - BOX_OPEN_GRACE_MS) {
    const expIso = new Date(expMs).toISOString();
    for (let i = 0; i < count; i++) {
      pruned.push(expIso);
    }
    pruned.sort((a, b) => new Date(a).getTime() - new Date(b).getTime());
  }
  return pruned.slice(0, 100);
}

function consumeOldestBoxExpiry(rawList, targetRemainingCount, nowMs = Date.now()) {
  const pruned = pruneBoxExpiries(rawList, nowMs);
  if (pruned.length > 0) {
    pruned.shift();
  }
  if (targetRemainingCount > pruned.length) {
    const fallbackIso = new Date(nowMs + BOX_LIFETIME_MS).toISOString();
    while (pruned.length < targetRemainingCount && pruned.length < 100) {
      pruned.push(fallbackIso);
    }
  }
  return pruned.slice(0, Math.max(0, targetRemainingCount));
}

const PUBG_TIER_KO = {
  Bronze: "브론즈",
  Silver: "실버",
  Gold: "골드",
  Platinum: "플래티넘",
  Crystal: "크리스탈",
  Diamond: "다이아몬드",
  Master: "마스터",
  Grandmaster: "그랜드마스터",
  Survivor: "서바이버",
  Unranked: "언랭크",
};

const ROMAN_TO_NUM = {
  I: "1",
  II: "2",
  III: "3",
  IV: "4",
  V: "5",
};

function formatPubgTier(tierObj, roundsPlayed = 0) {
  const rawTier = tierObj?.tier ? String(tierObj.tier) : "Unranked";
  if (!rawTier || rawTier === "Unranked") {
    return roundsPlayed > 0 ? `배치 중 (${roundsPlayed}/5)` : "언랭크";
  }
  const ko = PUBG_TIER_KO[rawTier] || rawTier;
  if (rawTier === "Master" || rawTier === "Survivor" || rawTier === "Grandmaster") {
    return ko;
  }
  const subRaw = String(tierObj?.subTier || "").trim();
  const sub = ROMAN_TO_NUM[subRaw] || subRaw;
  return sub ? `${ko} ${sub}` : ko;
}

const cachedSeasonByShard = {};
const SEASON_CACHE_TTL_MS = 6 * 60 * 60 * 1000; // 6시간 캐싱 (RPM 절약)

async function getCurrentSeasonId(shard, pubgKeys) {
  const cached = cachedSeasonByShard[shard];
  if (cached && Date.now() - cached.fetchedAtMs < SEASON_CACHE_TTL_MS) {
    return cached.seasonId;
  }
  try {
    const key = getNextPubgKey(pubgKeys);
    const data = await fetchJson(`${getPubgBaseUrl(shard)}/seasons`, {
      headers: {
        Authorization: `Bearer ${key}`,
        Accept: "application/vnd.api+json",
      },
    });
    const list = Array.isArray(data?.data) ? data.data : [];
    const current =
      list.find((s) => s.attributes?.isCurrentSeason === true) ||
      list.filter((s) => String(s.id || "").includes("pc-2018-")).pop();
    if (current?.id) {
      cachedSeasonByShard[shard] = {
        seasonId: current.id,
        fetchedAtMs: Date.now(),
      };
      return current.id;
    }
  } catch (e) {
    logger.warn(`시즌 목록 조회 실패 (${shard}):`, e.message);
  }
  return cached?.seasonId || "division.bro.official.pc-2018-44";
}

async function fetchPlayerRankedInfo(shard, accountId, pubgKeys) {
  try {
    const seasonId = await getCurrentSeasonId(shard, pubgKeys);
    const key = getNextPubgKey(pubgKeys);
    const url = `${getPubgBaseUrl(shard)}/players/${accountId}/seasons/${seasonId}/ranked`;
    const res = await fetchJson(url, {
      headers: {
        Authorization: `Bearer ${key}`,
        Accept: "application/vnd.api+json",
      },
    });

    const modeMap = res?.data?.attributes?.rankedGameModeStats || {};
    let bestModeKey = null;
    let bestModeStats = null;

    for (const [modeKey, mStats] of Object.entries(modeMap)) {
      if (!mStats || typeof mStats !== "object") continue;
      if (!bestModeStats) {
        bestModeKey = modeKey;
        bestModeStats = mStats;
        continue;
      }
      const curRp = Number(mStats.currentRankPoint || 0);
      const prevRp = Number(bestModeStats.currentRankPoint || 0);
      const curRanked = mStats.currentTier?.tier && mStats.currentTier.tier !== "Unranked";
      const prevRanked =
        bestModeStats.currentTier?.tier && bestModeStats.currentTier.tier !== "Unranked";
      if (curRanked !== prevRanked) {
        if (curRanked) {
          bestModeKey = modeKey;
          bestModeStats = mStats;
        }
      } else if (curRp > prevRp) {
        bestModeKey = modeKey;
        bestModeStats = mStats;
      } else if (
        curRp === prevRp &&
        Number(mStats.roundsPlayed || 0) > Number(bestModeStats.roundsPlayed || 0)
      ) {
        bestModeKey = modeKey;
        bestModeStats = mStats;
      }
    }

    if (!bestModeStats) {
      return {
        seasonId,
        tier: "언랭크",
        rawTier: "Unranked",
        rankPoint: 0,
        bestTier: "언랭크",
        bestRankPoint: 0,
        rankedMode: null,
        rankedRounds: 0,
      };
    }

    const rounds = Number(bestModeStats.roundsPlayed || 0);
    const tierKo = formatPubgTier(bestModeStats.currentTier, rounds);
    const bestTierKo = formatPubgTier(bestModeStats.bestTier, rounds);
    const rp = Number(bestModeStats.currentRankPoint || 0);
    const bestRp = Number(bestModeStats.bestRankPoint || rp);

    return {
      seasonId,
      tier: tierKo,
      rawTier: String(bestModeStats.currentTier?.tier || "Unranked"),
      rankPoint: rp,
      bestTier: bestTierKo,
      bestRankPoint: bestRp,
      rankedMode: formatPubgGameMode(bestModeKey, "competitive", false),
      rankedRounds: rounds,
    };
  } catch (e) {
    logger.warn(`경쟁전 티어 조회 실패 (${shard}, ${accountId}):`, e.message);
    return null;
  }
}

function toEpochMs(val) {
  if (!val) return null;
  if (typeof val.toMillis === "function") return val.toMillis();
  if (typeof val === "number") return val;
  if (typeof val === "string") {
    const parsed = new Date(val).getTime();
    return Number.isNaN(parsed) ? null : parsed;
  }
  if (val._seconds) return val._seconds * 1000;
  return null;
}

function getUserJoinedAtMs(userData) {
  // 가입 또는 PUBG 연동 시각을 기준으로 보상 지급 대상(가입 이후 매치) 판정
  const linkedMs = toEpochMs(userData?.pubgLinkedAt);
  const createdMs = toEpochMs(userData?.createdAt);
  if (linkedMs && createdMs) return Math.min(linkedMs, createdMs);
  return linkedMs || createdMs || Date.now();
}

function parseMatchDetailForPlayer(matchDetail, playerId, pubgName, shard) {
  const matchId = matchDetail?.data?.id || "";
  const attrs = matchDetail?.data?.attributes || {};
  const rawMapName = attrs.mapName || "Baltic_Main";
  const mapName = formatPubgMapName(rawMapName);
  const gameMode = String(attrs.gameMode || "squad").toLowerCase();
  const matchType = String(attrs.matchType || "official").toLowerCase();
  const isCustomMatch = Boolean(attrs.isCustomMatch);
  const isCasual = gameMode.includes("casual") || matchType.includes("airoyale");
  const isArcadeOrEvent =
    !isCasual && isExcludedArcadeOrEventMatch(gameMode, matchType, isCustomMatch);
  const modeLabel = formatPubgGameMode(gameMode, matchType, isCasual);
  const createdAtIso = attrs.createdAt || new Date().toISOString();
  const playedAtMs = new Date(createdAtIso).getTime() || Date.now();

  const included = matchDetail?.included || [];
  const rostersCount = included.filter((i) => i.type === "roster").length || 25;

  const participantMap = new Map();
  for (const item of included) {
    if (item.type === "participant" && item.id) {
      participantMap.set(item.id, item);
    }
  }

  const participant = included.find(
    (item) =>
      item.type === "participant" &&
      (item.attributes?.stats?.playerId === playerId ||
        String(item.attributes?.stats?.name || "").toLowerCase() ===
          String(pubgName || "").toLowerCase())
  );

  // 같은 팀(roster)에 속한 팀원 목록 및 개인 전투 기록 추출
  const teammates = [];
  if (participant?.id) {
    const myRoster = included.find(
      (item) =>
        item.type === "roster" &&
        Array.isArray(item.relationships?.participants?.data) &&
        item.relationships.participants.data.some((rp) => rp.id === participant.id)
    );
    const rosterRefs = myRoster?.relationships?.participants?.data || [];
    for (const rp of rosterRefs) {
      if (!rp?.id || rp.id === participant.id) continue;
      const mate = participantMap.get(rp.id);
      const tStats = mate?.attributes?.stats;
      if (!tStats) continue;
      const tSec = Math.round(tStats.timeSurvived || 0);
      teammates.push({
        name: String(tStats.name || "알 수 없음"),
        playerId: String(tStats.playerId || ""),
        kills: Number(tStats.kills || 0),
        assists: Number(tStats.assists || 0),
        dbnos: Number(tStats.DBNOs || 0),
        headshotKills: Number(tStats.headshotKills || 0),
        damage: Math.round(tStats.damageDealt || 0),
        timeSurvivedSec: tSec,
        timeSurvivedMin: Math.floor(tSec / 60),
      });
    }
    teammates.sort((a, b) => b.damage - a.damage || b.kills - a.kills);
  }

  const stats = participant?.attributes?.stats || {};
  const timeSurvivedSec = Math.round(stats.timeSurvived || 0);
  const timeSurvivedMin = Math.floor(timeSurvivedSec / 60);
  const kills = stats.kills || 0;
  const assists = stats.assists || 0;
  const dbnos = stats.DBNOs || 0;
  const headshotKills = stats.headshotKills || 0;
  const longestKill = Math.round(stats.longestKill || 0);
  const damage = Math.round(stats.damageDealt || 0);
  const winPlace = stats.winPlace || rostersCount;
  const walkDistance = Math.round(stats.walkDistance || 0);
  const rideDistance = Math.round(stats.rideDistance || 0);
  const swimDistance = Math.round(stats.swimDistance || 0);
  const totalDistanceM = walkDistance + rideDistance + swimDistance;
  const heals = stats.heals || 0;
  const boosts = stats.boosts || 0;
  const deathType = String(stats.deathType || "unknown").toLowerCase();

  return {
    matchId,
    pubgPlatform: shard,
    pubgName,
    pubgPlayerId: String(participant?.attributes?.stats?.playerId || playerId || ""),
    rawMapName,
    mapName,
    gameMode,
    modeLabel,
    matchType,
    isCustomMatch,
    isCasual,
    isArcadeOrEvent,
    createdAtIso,
    playedAtMs,
    totalTeams: rostersCount,
    timeSurvivedSec,
    timeSurvivedMin,
    kills,
    assists,
    dbnos,
    headshotKills,
    longestKill,
    damage,
    winPlace,
    totalDistanceM,
    heals,
    boosts,
    deathType,
    teammates,
  };
}

/**
 * [P2-09] 어뷰징 1차 신호 판정
 * - 자살/낙사 + 무활동(0킬·0딜)
 * - 5분 이상 생존했으나 이동 150m 미만 + 무활동(잠수 파밍 의심)
 * - 1시간 내 4판 이상 연속 무활동 반복 매치
 */
function evaluateMatchAbuseSignals(parsed, existingMatches = []) {
  const flags = [];
  let scoreDelta = 0;

  const isZeroActivity =
    Number(parsed.kills || 0) === 0 && Number(parsed.damage || 0) === 0;

  if (parsed.deathType === "suicide" && isZeroActivity) {
    flags.push("SUICIDE_ZERO_ACTIVITY");
    scoreDelta += 20;
  }

  if (
    Number(parsed.timeSurvivedMin || 0) >= 5 &&
    isZeroActivity &&
    Number(parsed.totalDistanceM || 0) < 150
  ) {
    flags.push("ZERO_ACTIVITY_AFK");
    scoreDelta += 15;
  }

  if (isZeroActivity && Array.isArray(existingMatches) && existingMatches.length > 0) {
    const windowMs = 60 * 60 * 1000;
    const recentZeroCount = existingMatches.filter((m) => {
      if (!m || m.matchId === parsed.matchId) return false;
      const mMs = toEpochMs(m.playedAt) || toEpochMs(m.matchCreatedAt) || 0;
      const withinWindow =
        mMs > 0 && Math.abs((parsed.playedAtMs || Date.now()) - mMs) <= windowMs;
      return withinWindow && Number(m.kills || 0) === 0 && Number(m.damage || 0) === 0;
    }).length;
    if (recentZeroCount >= 3) {
      flags.push("RAPID_REPEAT_MATCHES");
      scoreDelta += 25;
    }
  }

  return {
    flags,
    scoreDelta,
    blockReward: flags.length > 0,
  };
}

/**
 * 유저 1명의 최근 매치 동기화 + 가입 전/후 구분 판정 + 보상/미션 지급 코어 함수
 */
async function syncUserMatchesCore({
  uid,
  userData,
  pubgPlayer,
  shard,
  pubgKeys,
  maxMatches = 12,
}) {
  const matchIds = (pubgPlayer?.relationships?.matches?.data || [])
    .map((m) => m.id)
    .filter(Boolean)
    .slice(0, maxMatches);

  if (matchIds.length === 0) {
    return {
      syncedCount: 0,
      newlyRewardedBoxes: 0,
      verifiedPromoted: false,
      matches: [],
    };
  }

  const joinedAtMs = getUserJoinedAtMs(userData);
  const userRef = db.collection("users").doc(uid);
  const matchRefs = matchIds.map((mId) => userRef.collection("matches").doc(mId));
  const existingSnaps = await db.getAll(...matchRefs);

  const existingById = new Map();
  const missingIds = [];
  const enrichIds = [];

  existingSnaps.forEach((snap, idx) => {
    const mId = matchIds[idx];
    if (snap.exists) {
      const sData = snap.data() || {};
      const fixedMap = formatPubgMapName(sData.rawMapName || sData.mapName);
      if (sData.mapName !== fixedMap) {
        sData.mapName = fixedMap;
        snap.ref.update({ mapName: fixedMap }).catch(() => {});
      }
      const curId = String(pubgPlayer?.id || "");
      const curName = String(pubgPlayer?.attributes?.name || userData.pubgName || "").toLowerCase();
      const docName = String(sData.pubgName || "").toLowerCase();
      const perspectiveMismatch = sData.pubgPlayerId
        ? sData.pubgPlayerId !== curId
        : Boolean(docName && docName !== curName);
      if (
        (perspectiveMismatch || !sData.rawMapName || !Array.isArray(sData.teammates)) &&
        /^[0-9a-f-]{36}$/i.test(mId)
      ) {
        enrichIds.push(mId);
      }
      existingById.set(mId, sData);
    } else {
      missingIds.push(mId);
    }
  });

  // 구버전 워커가 저장해 맵/세부스탯이 누락된 기존 매치가 있다면 메타데이터만 보강 (중복 보상 없음)
  if (enrichIds.length > 0) {
    await Promise.all(
      enrichIds.map(async (mId) => {
        try {
          const detailKey = getNextPubgKey(pubgKeys);
          const detail = await fetchJson(`${getPubgBaseUrl(shard)}/matches/${mId}`, {
            headers: {
              Authorization: `Bearer ${detailKey}`,
              Accept: "application/vnd.api+json",
            },
          });
          const enriched = parseMatchDetailForPlayer(
            detail,
            pubgPlayer.id,
            pubgPlayer.attributes?.name || userData.pubgName,
            shard
          );
          const prev = existingById.get(mId) || {};
          // 구버전 메타데이터 보강 또는 닉네임 변경 시 시점 재파싱 (보상 필드는 유지하여 중복 적립 방지)
          const merged = {
            ...prev,
            pubgName: enriched.pubgName,
            pubgPlayerId: enriched.pubgPlayerId,
            rawMapName: enriched.rawMapName,
            mapName: enriched.mapName,
            gameMode: enriched.gameMode,
            modeLabel: enriched.modeLabel,
            matchType: enriched.matchType,
            isCustomMatch: enriched.isCustomMatch,
            isCasual: enriched.isCasual,
            isArcadeOrEvent: enriched.isArcadeOrEvent,
            totalTeams: enriched.totalTeams,
            timeSurvivedSec: enriched.timeSurvivedSec,
            timeSurvivedMin: enriched.timeSurvivedMin,
            kills: enriched.kills,
            damage: enriched.damage,
            winPlace: enriched.winPlace,
            assists: enriched.assists,
            dbnos: enriched.dbnos,
            headshotKills: enriched.headshotKills,
            longestKill: enriched.longestKill,
            totalDistanceM: enriched.totalDistanceM,
            heals: enriched.heals,
            boosts: enriched.boosts,
            teammates: enriched.teammates,
            matchCreatedAt: enriched.createdAtIso,
            playedAt: admin.firestore.Timestamp.fromMillis(enriched.playedAtMs),
          };
          await userRef.collection("matches").doc(mId).set(merged, { merge: true });
          existingById.set(mId, { ...merged, playedAt: enriched.createdAtIso });
        } catch (e) {
          logger.warn(`기존 매치 메타데이터 보강 실패 (${mId}):`, e.message);
        }
      })
    );
  }

  // 아직 저장되지 않은 매치들을 PUBG /matches/{id} 엔드포인트에서 병렬 조회
  const fetchedDetails = await Promise.all(
    missingIds.map(async (mId) => {
      try {
        const detailKey = getNextPubgKey(pubgKeys);
        const matchDetailUrl = `${getPubgBaseUrl(shard)}/matches/${mId}`;
        const detail = await fetchJson(matchDetailUrl, {
          headers: {
            Authorization: `Bearer ${detailKey}`,
            Accept: "application/vnd.api+json",
          },
        });
        return parseMatchDetailForPlayer(
          detail,
          pubgPlayer.id,
          pubgPlayer.attributes?.name || userData.pubgName,
          shard
        );
      } catch (e) {
        logger.warn(`매치 상세 조회 실패 (${mId}):`, e.message);
        return null;
      }
    })
  );

  // 시간순(오래된 매치 -> 최신 매치)으로 정렬하여 일일 상자 한도 및 미션을 순서대로 정확히 판정
  const newParsedList = fetchedDetails
    .filter(Boolean)
    .sort((a, b) => a.playedAtMs - b.playedAtMs);

  let totalNewlyAddedPlayMinutes = 0;
  let anyVerifiedPromoted = false;

  for (const parsed of newParsedList) {
    const matchDocRef = userRef.collection("matches").doc(parsed.matchId);
    const matchEndMs = parsed.playedAtMs + parsed.timeSurvivedSec * 1000;
    const isPreSignup = matchEndMs < joinedAtMs;

    if (isPreSignup) {
      // 가입 이전 매치: OP.GG/DAK.GG 전적 조회용으로만 기록하고 보상/미션 지급 제외
      const preDoc = {
        uid,
        matchId: parsed.matchId,
        pubgPlatform: parsed.pubgPlatform,
        pubgName: parsed.pubgName,
        pubgPlayerId: parsed.pubgPlayerId,
        rawMapName: parsed.rawMapName,
        mapName: parsed.mapName,
        gameMode: parsed.gameMode,
        modeLabel: parsed.modeLabel,
        matchType: parsed.matchType,
        isCustomMatch: parsed.isCustomMatch,
        isCasual: parsed.isCasual,
        isArcadeOrEvent: parsed.isArcadeOrEvent,
        totalTeams: parsed.totalTeams,
        timeSurvivedSec: parsed.timeSurvivedSec,
        timeSurvivedMin: parsed.timeSurvivedMin,
        kills: parsed.kills,
        assists: parsed.assists,
        dbnos: parsed.dbnos,
        headshotKills: parsed.headshotKills,
        longestKill: parsed.longestKill,
        damage: parsed.damage,
        winPlace: parsed.winPlace,
        totalDistanceM: parsed.totalDistanceM,
        heals: parsed.heals,
        boosts: parsed.boosts,
        teammates: parsed.teammates,
        isPreSignup: true,
        rewardStatus: "PRE_SIGNUP",
        rejectReason: "가입 전 매치",
        boxesGranted: 0,
        verifiedPromoted: false,
        matchCreatedAt: parsed.createdAtIso,
        playedAt: admin.firestore.Timestamp.fromMillis(parsed.playedAtMs),
        processedAt: admin.firestore.FieldValue.serverTimestamp(),
      };
      await matchDocRef.set(preDoc, { merge: true });
      existingById.set(parsed.matchId, {
        ...preDoc,
        playedAt: parsed.createdAtIso,
      });
      continue;
    }

    // 가입 이후 매치: 본인인증 승격 + 생존 상자 지급 + 미션 진행도 트랜잭션 판정
    // 매치 종료 시각 기준으로 일일/주간 미션 사이클을 계산해 과거 매치가 오늘(06:00 KST 초기화 이후) 미션을 채우지 않도록 함
    const matchEndDate = new Date(matchEndMs);
    const dailyKey = getDailyPeriodKey(matchEndDate);
    const weeklyKey = getWeeklyPeriodKey(matchEndDate);
    const currentDailyKey = getDailyPeriodKey(new Date());
    const dailyRef = userRef.collection("daily_missions").doc(dailyKey);
    const weeklyRef = userRef.collection("weekly_missions").doc(weeklyKey);

    const txResult = await db.runTransaction(async (t) => {
      const [userSnap, dailySnap, weeklySnap, mSnap] = await Promise.all([
        t.get(userRef),
        t.get(dailyRef),
        t.get(weeklyRef),
        t.get(matchDocRef),
      ]);
      if (mSnap.exists) return null; // 이미 처리됨
      const uData = userSnap.exists ? userSnap.data() : userData || {};

      let verifiedPromoted = false;
      let playMinutesToAdd = 0;

      // 1. 캐주얼 모드 5분 인증 확인
      if (!uData.ownershipVerified && uData.casualVerificationStartedAt) {
        const startMs = toEpochMs(uData.casualVerificationStartedAt) || Date.now();
        const elapsed = Date.now() - startMs;
        if (elapsed <= 30 * 60 * 1000 && parsed.isCasual && parsed.timeSurvivedMin >= 5) {
          verifiedPromoted = true;
        }
      }

      // 2. 일일 누적 플레이시간 판정 (정상 매치 생존 시간 누적, 홈 게이지에서 5분 단위 즉시 포인트 수령)
      const isVerified = Boolean(uData.ownershipVerified) || verifiedPromoted;
      let rewardStatus = "TIME_RECORDED";
      let rejectReason = null;

      const abuse = evaluateMatchAbuseSignals(parsed, Array.from(existingById.values()));

      if (uData.isBanned === true) {
        verifiedPromoted = false;
        playMinutesToAdd = 0;
        rewardStatus = "BANNED";
        rejectReason = "제재된 계정";
      } else if (abuse.blockReward) {
        verifiedPromoted = false;
        playMinutesToAdd = 0;
        rewardStatus = "ABUSE_FLAGGED";
        rejectReason = "비정상 플레이 감지 (보상 보류)";
      } else if (!isVerified) {
        playMinutesToAdd = 0;
        rewardStatus = "UNVERIFIED";
        rejectReason = "본인 인증 전";
      } else if (parsed.isArcadeOrEvent) {
        playMinutesToAdd = 0;
        rewardStatus = "EXCLUDED_MODE";
        rejectReason = "아케이드·이벤트 매치 보상 제외";
      } else if (parsed.isCasual) {
        playMinutesToAdd = 0;
        rewardStatus = verifiedPromoted ? "VERIFIED_ONLY" : "EXCLUDED_MODE";
        rejectReason = verifiedPromoted
          ? "본인 인증 완료 (캐주얼 보상 제외)"
          : "캐주얼 모드 보상 제외";
      } else if (parsed.timeSurvivedMin < 1) {
        playMinutesToAdd = 0;
        rewardStatus = "UNDER_1MIN";
        rejectReason = "1분 미만 생존";
      } else {
        playMinutesToAdd = parsed.timeSurvivedMin;
        rewardStatus = "TIME_RECORDED";
        rejectReason = null;
      }

      const userUpdates = {
        updatedAt: admin.firestore.FieldValue.serverTimestamp(),
      };
      if (abuse.flags.length > 0) {
        userUpdates.isFlaggedAbuse = true;
        userUpdates.abuseScore = admin.firestore.FieldValue.increment(abuse.scoreDelta);
        userUpdates.abuseFlags = admin.firestore.FieldValue.arrayUnion(...abuse.flags);
        userUpdates.lastAbuseFlagAt = admin.firestore.FieldValue.serverTimestamp();
      }
      if (verifiedPromoted) {
        userUpdates.ownershipVerified = true;
        userUpdates.verifiedAt = admin.firestore.FieldValue.serverTimestamp();
        userUpdates.currentPoints = admin.firestore.FieldValue.increment(30);
      }
      const isTodayMatch = dailyKey === currentDailyKey;
      const playMinutesForToday = isTodayMatch ? playMinutesToAdd : 0;
      if (playMinutesForToday > 0) {
        const sameCycle = uData.todayPlayCycleKey === currentDailyKey;
        const prevMinutes = sameCycle ? Number(uData.todayPlayMinutes || 0) : 0;
        userUpdates.todayPlayCycleKey = currentDailyKey;
        userUpdates.todayPlayMinutes = prevMinutes + playMinutesForToday;
        if (!sameCycle) {
          userUpdates.claimedPlaySteps = [];
        }
      }
      t.set(userRef, userUpdates, { merge: true });

      if (verifiedPromoted) {
        const ledgerRef = userRef.collection("ledger").doc();
        t.set(ledgerRef, {
          id: ledgerRef.id,
          uid,
          type: "SIGNUP_BONUS",
          amount: 30,
          balanceAfter: (uData.currentPoints || 0) + 30,
          description: "배그 계정 본인인증 완료 축하 보너스 (+30P)",
          createdAt: admin.firestore.FieldValue.serverTimestamp(),
        });
      }

      // 3. P1-08: 일일 / 주간 미션 진행도 계산 (가입 이후 1분 이상 생존 + 아케이드·이벤트·캐주얼 제외)
      if (
        !uData.isBanned &&
        !abuse.blockReward &&
        !parsed.isArcadeOrEvent &&
        !parsed.isCasual &&
        parsed.timeSurvivedMin >= 1
      ) {
        let dailyData = dailySnap.exists
          ? dailySnap.data()
          : { cycleKey: dailyKey, missions: initDailyMissionsData(), allCleared: false };
        let weeklyData = weeklySnap.exists
          ? weeklySnap.data()
          : {
              cycleKey: weeklyKey,
              missions: initWeeklyMissionsData(),
              playedDates: [],
              dailyClearDates: [],
            };

        const dm = dailyData.missions || initDailyMissionsData();
        function addDaily(id, amt) {
          if (!dm[id]) return;
          dm[id].progress = Math.min(dm[id].target, (dm[id].progress || 0) + amt);
          if (dm[id].progress >= dm[id].target) {
            dm[id].completed = true;
          }
        }

        addDaily("first_match", 1);
        addDaily("survive_60m", parsed.timeSurvivedMin);
        addDaily("survive_120m", parsed.timeSurvivedMin);
        addDaily("kills_5", parsed.kills);
        addDaily("kills_12", parsed.kills);
        addDaily("damage_1500", parsed.damage);
        if (parsed.winPlace <= 10) addDaily("top10_3", 1);
        if (parsed.winPlace === 1) addDaily("win_1", 1);

        const allClearedNow = Object.keys(DAILY_MISSION_CONFIG).every(
          (id) => dm[id] && dm[id].completed
        );
        if (allClearedNow) {
          dailyData.allCleared = true;
        }
        dailyData.missions = dm;

        const wm = weeklyData.missions || initWeeklyMissionsData();
        function addWeekly(id, amt) {
          if (!wm[id]) return;
          wm[id].progress = Math.min(wm[id].target, (wm[id].progress || 0) + amt);
          if (wm[id].progress >= wm[id].target) {
            wm[id].completed = true;
          }
        }

        const playedDates = Array.isArray(weeklyData.playedDates)
          ? [...weeklyData.playedDates]
          : [];
        if (!playedDates.includes(dailyKey)) {
          playedDates.push(dailyKey);
          weeklyData.playedDates = playedDates;
          addWeekly("w_play_days_5", 1);
        }

        const dailyClearDates = Array.isArray(weeklyData.dailyClearDates)
          ? [...weeklyData.dailyClearDates]
          : [];
        if (allClearedNow && !dailyClearDates.includes(dailyKey)) {
          dailyClearDates.push(dailyKey);
          weeklyData.dailyClearDates = dailyClearDates;
          addWeekly("w_daily_clear_3", 1);
        }

        addWeekly("w_survive_600m", parsed.timeSurvivedMin);
        addWeekly("w_kills_50", parsed.kills);
        addWeekly("w_damage_10000", parsed.damage);
        if (parsed.winPlace <= 10) addWeekly("w_top10_15", 1);
        if (parsed.winPlace === 1) addWeekly("w_win_3", 1);

        weeklyData.missions = wm;
        dailyData.updatedAt = admin.firestore.FieldValue.serverTimestamp();
        weeklyData.updatedAt = admin.firestore.FieldValue.serverTimestamp();

        t.set(dailyRef, dailyData, { merge: true });
        t.set(weeklyRef, weeklyData, { merge: true });
      }

      const matchDocData = {
        uid,
        matchId: parsed.matchId,
        pubgPlatform: parsed.pubgPlatform,
        pubgName: parsed.pubgName,
        pubgPlayerId: parsed.pubgPlayerId,
        rawMapName: parsed.rawMapName,
        mapName: parsed.mapName,
        gameMode: parsed.gameMode,
        modeLabel: parsed.modeLabel,
        matchType: parsed.matchType,
        isCustomMatch: parsed.isCustomMatch,
        isCasual: parsed.isCasual,
        isArcadeOrEvent: parsed.isArcadeOrEvent,
        totalTeams: parsed.totalTeams,
        timeSurvivedSec: parsed.timeSurvivedSec,
        timeSurvivedMin: parsed.timeSurvivedMin,
        kills: parsed.kills,
        assists: parsed.assists,
        dbnos: parsed.dbnos,
        headshotKills: parsed.headshotKills,
        longestKill: parsed.longestKill,
        damage: parsed.damage,
        winPlace: parsed.winPlace,
        totalDistanceM: parsed.totalDistanceM,
        heals: parsed.heals,
        boosts: parsed.boosts,
        teammates: parsed.teammates,
        deathType: parsed.deathType || "unknown",
        abuseFlags: abuse.flags,
        isPreSignup: false,
        rewardStatus,
        rejectReason,
        boxesGranted: 0,
        claimableBoxes: 0,
        playMinutesGranted: playMinutesToAdd,
        verifiedPromoted,
        matchCreatedAt: parsed.createdAtIso,
        playedAt: admin.firestore.Timestamp.fromMillis(parsed.playedAtMs),
        processedAt: admin.firestore.FieldValue.serverTimestamp(),
      };
      t.set(matchDocRef, matchDocData);

      return {
        verifiedPromoted,
        playMinutesAdded: playMinutesForToday,
        fcmToken: uData.fcmToken || null,
        matchDocData: {
          ...matchDocData,
          playedAt: parsed.createdAtIso,
        },
      };
    });

    if (txResult) {
      totalNewlyAddedPlayMinutes += txResult.playMinutesAdded || 0;
      if (txResult.verifiedPromoted) anyVerifiedPromoted = true;
      existingById.set(parsed.matchId, txResult.matchDocData);

      if (txResult.verifiedPromoted) {
        recordDailyEconomyMetric({
          uid,
          pointsAwarded: 30,
        }).catch(() => {});
      }

      if (txResult.fcmToken) {
        if (txResult.verifiedPromoted) {
          await sendPushSafe(userRef, txResult.fcmToken, {
            title: "본인 계정 인증 완료!",
            body: "캐주얼 5분 인증이 완료되어 가입 축하 +30P가 지급되었습니다.",
            data: { type: "VERIFIED_PROMOTED", matchId: parsed.matchId },
          });
        }
        if (txResult.playMinutesAdded > 0) {
          await sendPushSafe(userRef, txResult.fcmToken, {
            title: `플레이시간 +${txResult.playMinutesAdded}분 적립!`,
            body: "홈 화면 게이지에서 5분 단위 포인트를 바로 받으세요.",
            data: {
              type: "MATCH_PLAYTIME_ADDED",
              matchId: parsed.matchId,
              minutes: String(txResult.playMinutesAdded),
            },
          });
        }
      }
    }
  }

  // 전체 매치 목록 정렬 (최신순)
  const allMatches = matchIds
    .map((mId) => {
      const m = existingById.get(mId);
      if (!m) return null;
      const playedMs =
        toEpochMs(m.playedAt) ||
        toEpochMs(m.matchCreatedAt) ||
        toEpochMs(m.processedAt) ||
        Date.now();
      return {
        ...m,
        playedAtIso: new Date(playedMs).toISOString(),
        playedAtMs: playedMs,
      };
    })
    .filter(Boolean)
    .sort((a, b) => b.playedAtMs - a.playedAtMs);

  return {
    syncedCount: newParsedList.length,
    newlyRewardedBoxes: 0,
    newlyAddedPlayMinutes: totalNewlyAddedPlayMinutes,
    verifiedPromoted: anyVerifiedPromoted,
    matches: allMatches,
  };
}

/**
 * 5분 주기 Cloud Scheduler 워커
 */
exports.syncPubgMatchesWorker = onSchedule(
  {
    schedule: "every 5 minutes",
    timeZone: "Asia/Seoul",
    memory: "256MiB",
    minInstances: 0,
    maxInstances: 1,
    timeoutSeconds: 120,
    retryCount: 0,
  },
  async (event) => {
    logger.info("=== [PlayCash 5분 주기 매치 동기화 워커 시작] ===");
    const { steamKey, pubgKeys } = getApiKeys();
    await migrateLegacyRootMatchesOnce();

    try {
      // 1. 등록된 유저 목록 가져오기 (배그 닉네임이 등록된 유저)
      const usersSnap = await db.collection("users")
        .where("pubgName", "!=", null)
        .limit(100)
        .get();

      if (usersSnap.empty) {
        logger.info("등록된 배그 유저가 없습니다.");
        return;
      }

      const users = [];
      usersSnap.forEach((doc) => {
        users.push({ uid: doc.id, ...doc.data() });
      });

      logger.info(`감시 대상 유저: ${users.length}명`);

      // 2. 플랫폼 분리 & Steam 1차 필터링: Steam 유저만 배그 실행 여부 확인 (Tier 1)
      const steamUsers = users.filter((u) => (u.pubgPlatform || "steam") !== "kakao");
      const kakaoUsers = users.filter((u) => u.pubgPlatform === "kakao");

      const steamIds = steamUsers.map((u) => u.steamId64 || u.steamId).filter(Boolean);
      let activeSteamIds = new Set(steamIds); // 스팀 프로필이 비공개인 경우 기본 감시

      if (steamKey && steamIds.length > 0) {
        try {
          const steamUrl = `${STEAM_BASE_URL}/ISteamUser/GetPlayerSummaries/v0002/?key=${steamKey}&steamids=${steamIds.join(",")}`;
          const steamData = await fetchJson(steamUrl);
          const steamPlayers = steamData?.response?.players || [];
          
          const playingSet = new Set();
          for (const p of steamPlayers) {
            if (p.gameid === String(PUBG_APP_ID) || p.communityvisibilitystate !== 3) {
              playingSet.add(p.steamid);
            }
          }
          activeSteamIds = playingSet;
        } catch (e) {
          logger.warn("Steam API 호출 실패 (PUBG 전체 확인으로 폴백):", e.message);
        }
      }

      const activeSteamUsers = steamUsers.filter((u) => {
        const sid = u.steamId64 || u.steamId;
        return !sid || activeSteamIds.has(sid);
      });
      const activeUsers = [...activeSteamUsers, ...kakaoUsers];

      logger.info(`활성 플레이어: ${activeUsers.length}명 (Steam ${activeSteamUsers.length}명, Kakao ${kakaoUsers.length}명)`);
      if (activeUsers.length === 0) return;

      // 3. PUBG API 샤드별 묶음 조회 (최대 10명씩: steam / kakao)
      const shardGroups = [
        { shard: "steam", list: activeSteamUsers },
        { shard: "kakao", list: kakaoUsers },
      ];
      const players = [];
      for (const group of shardGroups) {
        if (group.list.length === 0) continue;
        const baseUrl = getPubgBaseUrl(group.shard);
        for (let i = 0; i < group.list.length; i += 10) {
          const chunk = group.list.slice(i, i + 10);
          const pubgNames = chunk.map((u) => u.pubgName);
          const pubgKey = getNextPubgKey(pubgKeys);
          const pubgUrl = `${baseUrl}/players?filter[playerNames]=${encodeURIComponent(pubgNames.join(","))}`;
          try {
            const pubgData = await fetchJson(pubgUrl, {
              headers: {
                Authorization: `Bearer ${pubgKey}`,
                Accept: "application/vnd.api+json",
              },
            });
            for (const p of pubgData?.data || []) {
              players.push({ ...p, _shard: group.shard });
            }
          } catch (e) {
            logger.warn(`PUBG API 조회 실패 (${group.shard}):`, e.message);
          }
        }
      }

      // 4. 각 플레이어별 최근 매치 동기화 (가입 전/후 구분 판정 포함)
      for (const p of players) {
        const user = activeUsers.find(
          (u) =>
            (u.pubgPlatform || "steam") === p._shard &&
            u.pubgName.toLowerCase() === p.attributes.name.toLowerCase()
        );
        if (!user) continue;

        await syncUserMatchesCore({
          uid: user.uid,
          userData: user,
          pubgPlayer: p,
          shard: p._shard,
          pubgKeys,
          maxMatches: 5,
        });
      }
    } catch (err) {
      logger.error("동기화 워커 에러:", err.message, err.stack);
    }
  }
);

/**
 * 가입 직후 또는 매치 기록 탭 [전적 갱신] 클릭 시 실제 PUBG API에서 최근 매치 전적을 즉시 조회·동기화하는 Callable Function
 * - 가입(연동) 이전 매치: OP.GG/DAK.GG 전적 조회용으로만 저장 (보상 0상자, rewardStatus: PRE_SIGNUP)
 * - 가입(연동) 이후 매치: 생존 시간/캐주얼 인증 판정하여 보상 상자 및 미션 자동 적립
 */
exports.syncPlayerMatches = onCall(
  {
    cors: true,
    region: "us-central1",
    memory: "256MiB",
    timeoutSeconds: 60,
  },
  async (request) => {
    const uid = request.auth?.uid;
    if (!uid) {
      throw new HttpsError("unauthenticated", "로그인이 필요합니다.");
    }

    await migrateLegacyRootMatchesOnce();
    const { pubgKeys } = getApiKeys();
    const userRef = db.collection("users").doc(uid);
    const userSnap = await userRef.get();
    let userData = userSnap.exists ? userSnap.data() : {};

    const reqName = String(request.data?.pubgName || userData.pubgName || "").trim();
    const reqPlatform = String(
      request.data?.pubgPlatform || userData.pubgPlatform || "steam"
    ).toLowerCase();
    const isInitialLink = Boolean(request.data?.isInitialLink);
    const maxMatches = Math.min(15, Math.max(1, Number(request.data?.limit) || 12));

    if (!reqName) {
      throw new HttpsError("invalid-argument", "PUBG 닉네임이 필요합니다.");
    }

    // 닉네임 최초 연동 또는 변경 시 pubgLinkedAt 기록 (이 시점 이후 매치부터 보상 지급 판정)
    const isNameChanged = userData.pubgName !== reqName;
    const nowTs = admin.firestore.FieldValue.serverTimestamp();
    const initUpdates = {
      uid,
      pubgName: reqName,
      pubgPlatform: reqPlatform === "kakao" ? "kakao" : "steam",
      updatedAt: nowTs,
    };
    if (!userData.createdAt) {
      initUpdates.createdAt = nowTs;
    }
    if (!userData.pubgLinkedAt || isInitialLink || isNameChanged) {
      initUpdates.pubgLinkedAt = nowTs;
      userData = {
        ...userData,
        pubgName: reqName,
        pubgPlatform: initUpdates.pubgPlatform,
        pubgLinkedAt: { toMillis: () => Date.now() },
      };
    }
    await userRef.set(initUpdates, { merge: true });

    // PUBG 공식 API에서 플레이어 조회 (주 플랫폼 조회 후 404면 반대 샤드 폴백 시도)
    const primaryShard = reqPlatform === "kakao" ? "kakao" : "steam";
    const fallbackShard = primaryShard === "kakao" ? "steam" : "kakao";
    let pubgPlayer = null;
    let resolvedShard = primaryShard;

    for (const shard of [primaryShard, fallbackShard]) {
      try {
        const pubgKey = getNextPubgKey(pubgKeys);
        const url = `${getPubgBaseUrl(shard)}/players?filter[playerNames]=${encodeURIComponent(reqName)}`;
        const pubgData = await fetchJson(url, {
          headers: {
            Authorization: `Bearer ${pubgKey}`,
            Accept: "application/vnd.api+json",
          },
        });
        if (pubgData?.data && pubgData.data.length > 0) {
          pubgPlayer = pubgData.data[0];
          resolvedShard = shard;
          break;
        }
      } catch (e) {
        logger.info(`PUBG 플레이어 조회 (${shard}, ${reqName}): ${e.message}`);
      }
    }

    if (!pubgPlayer) {
      return {
        success: true,
        playerFound: false,
        pubgName: reqName,
        pubgPlatform: primaryShard,
        syncedCount: 0,
        newlyRewardedBoxes: 0,
        matches: [],
        message:
          "PUBG 공식 서버에서 해당 닉네임을 찾을 수 없습니다. (영어 대·소문자를 정확히 구분합니다)",
      };
    }

    // 샤드가 반대 플랫폼에서 발견된 경우 플랫폼 정보도 보정
    if (resolvedShard !== primaryShard) {
      await userRef.set({ pubgPlatform: resolvedShard }, { merge: true });
    }

    const [syncRes, rankedInfo] = await Promise.all([
      syncUserMatchesCore({
        uid,
        userData,
        pubgPlayer,
        shard: resolvedShard,
        pubgKeys,
        maxMatches,
      }),
      fetchPlayerRankedInfo(resolvedShard, pubgPlayer.id, pubgKeys),
    ]);

    // 최근 매치 기반 OP.GG / DAK.GG 요약 통계 계산
    const mList = syncRes.matches || [];
    const totalMatches = mList.length;
    let totalKills = 0;
    let totalAssists = 0;
    let totalDamage = 0;
    let totalRank = 0;
    let winCount = 0;
    let top10Count = 0;
    let totalSurvivedSec = 0;

    for (const m of mList) {
      totalKills += Number(m.kills || 0);
      totalAssists += Number(m.assists || 0);
      totalDamage += Number(m.damage || 0);
      const r = Number(m.winPlace || 99);
      totalRank += r;
      if (r === 1) winCount++;
      if (r <= 10) top10Count++;
      totalSurvivedSec += Number(m.timeSurvivedSec || 0);
    }

    const deaths = Math.max(1, totalMatches - winCount);
    const kda = totalMatches > 0 ? Number(((totalKills + totalAssists) / deaths).toFixed(2)) : 0;
    const avgDamage = totalMatches > 0 ? Math.round(totalDamage / totalMatches) : 0;
    const avgRank = totalMatches > 0 ? Number((totalRank / totalMatches).toFixed(1)) : 0;
    const top10Rate = totalMatches > 0 ? Number(((top10Count / totalMatches) * 100).toFixed(1)) : 0;
    const avgSurvivedMin =
      totalMatches > 0 ? Math.round(totalSurvivedSec / totalMatches / 60) : 0;

    const prevStats = userData.pubgStats || {};
    const resolvedTier = rankedInfo?.tier || prevStats.tier || "언랭크";
    const resolvedRawTier = rankedInfo?.rawTier || prevStats.rawTier || "Unranked";
    const resolvedRp =
      rankedInfo != null ? Number(rankedInfo.rankPoint || 0) : Number(prevStats.rankPoint || 0);
    const resolvedBestTier = rankedInfo?.bestTier || prevStats.bestTier || resolvedTier;
    const resolvedBestRp =
      rankedInfo != null
        ? Number(rankedInfo.bestRankPoint || 0)
        : Number(prevStats.bestRankPoint || 0);
    const resolvedRankedMode =
      rankedInfo != null ? rankedInfo.rankedMode : prevStats.rankedMode || null;
    const resolvedRankedRounds =
      rankedInfo != null
        ? Number(rankedInfo.rankedRounds || 0)
        : Number(prevStats.rankedRounds || 0);

    const summaryStats = {
      nickname: pubgPlayer.attributes?.name || reqName,
      pubgAccountId: pubgPlayer.id,
      platform: resolvedShard,
      tier: resolvedTier,
      rawTier: resolvedRawTier,
      rankPoint: resolvedRp,
      bestTier: resolvedBestTier,
      bestRankPoint: resolvedBestRp,
      rankedMode: resolvedRankedMode,
      rankedRounds: resolvedRankedRounds,
      seasonId: rankedInfo?.seasonId || prevStats.seasonId || null,
      totalMatches,
      winCount,
      top10Count,
      top10Rate,
      kda,
      avgDamage,
      avgRank,
      avgSurvivedMin,
      syncedAt: new Date().toISOString(),
    };

    await userRef.set(
      {
        pubgAccountId: pubgPlayer.id,
        pubgStats: summaryStats,
        lastMatchSyncAt: admin.firestore.FieldValue.serverTimestamp(),
      },
      { merge: true }
    );

    return {
      success: true,
      playerFound: true,
      pubgName: pubgPlayer.attributes?.name || reqName,
      pubgPlatform: resolvedShard,
      syncedCount: syncRes.syncedCount,
      newlyRewardedBoxes: syncRes.newlyRewardedBoxes || 0,
      newlyAddedPlayMinutes: syncRes.newlyAddedPlayMinutes || 0,
      verifiedPromoted: syncRes.verifiedPromoted,
      stats: summaryStats,
      matches: mList.map((m) => ({
        matchId: m.matchId,
        pubgName: m.pubgName,
        rawMapName: m.rawMapName,
        mapName: m.mapName,
        modeLabel: m.modeLabel,
        gameMode: m.gameMode,
        matchType: m.matchType,
        isCasual: m.isCasual,
        isArcadeOrEvent: Boolean(m.isArcadeOrEvent),
        winPlace: m.winPlace,
        totalTeams: m.totalTeams,
        kills: m.kills,
        assists: m.assists,
        dbnos: m.dbnos,
        headshotKills: m.headshotKills,
        longestKill: m.longestKill,
        damage: m.damage,
        timeSurvivedSec: m.timeSurvivedSec,
        timeSurvivedMin: m.timeSurvivedMin,
        totalDistanceM: m.totalDistanceM,
        heals: m.heals,
        boosts: m.boosts,
        teammates: Array.isArray(m.teammates) ? m.teammates : [],
        isPreSignup: m.isPreSignup,
        rewardStatus: m.rewardStatus,
        rejectReason: m.rejectReason,
        boxesGranted: m.boxesGranted || 0,
        playMinutesGranted: m.playMinutesGranted || 0,
        verifiedPromoted: m.verifiedPromoted,
        playedAt: m.playedAtIso,
        pubgPlatform: m.pubgPlatform,
      })),
    };
  }
);

// ══════════════════════════════════════════════════════════════════
// P1-09: 상자 개봉 & 포인트 원장(Ledger) 서버 Callable Functions
// ══════════════════════════════════════════════════════════════════

const SERVER_POPUP_AD_COOLDOWN_MS = 42 * 1000; // 클라이언트 45초 대비 네트워크 RTT 3초 여유
const SERVER_FREE_CLAIMS_PER_CYCLE = 3;

/**
 * AdMob 전면 광고 45초 쿨다운 서버 시계 기준 강제 검증
 * - 기기 시계 조작 / API 직접 연타 어뷰징을 서버 트랜잭션 단계에서 원천 차단
 */
function enforceServerFreeClaimCooldown(userData, requestedPopupAd, nowMs = Date.now()) {
  const prevPopupMs = Number(userData.lastPopupAdAtMs || 0);
  const prevClaims = Number(userData.claimsSinceLastPopupAd || 0);
  const inCooldown =
    prevPopupMs > 0 && nowMs - prevPopupMs < SERVER_POPUP_AD_COOLDOWN_MS;

  if (inCooldown && prevClaims >= SERVER_FREE_CLAIMS_PER_CYCLE) {
    const remainSec = Math.max(
      1,
      Math.ceil((SERVER_POPUP_AD_COOLDOWN_MS - (nowMs - prevPopupMs)) / 1000)
    );
    throw new HttpsError(
      "resource-exhausted",
      `연속 수령 보호 중입니다. 약 ${remainSec}초 후 다시 시도하거나 일괄 수령을 이용해 주세요.`
    );
  }

  const nextClaims = prevClaims + 1;
  const popupAd =
    !inCooldown &&
    (Boolean(requestedPopupAd) || nextClaims >= SERVER_FREE_CLAIMS_PER_CYCLE);
  if (popupAd) {
    return {
      popupAd: true,
      cooldownUpdates: {
        lastPopupAdAtMs: nowMs,
        claimsSinceLastPopupAd: 0,
      },
    };
  }
  return {
    popupAd: false,
    cooldownUpdates: {
      lastPopupAdAtMs: prevPopupMs,
      claimsSinceLastPopupAd: nextClaims,
    },
  };
}

/**
 * 일반 상자 1개 개봉 (서버 난수 추첨 및 원장 기록)
 */
exports.openBox = onCall(
  {
    cors: true,
    region: "us-central1",
    memory: "256MiB",
    timeoutSeconds: 30,
  },
  async (request) => {
    const uid = request.auth?.uid;
    if (!uid) {
      throw new HttpsError("unauthenticated", "로그인이 필요합니다.");
    }

    const userRef = db.collection("users").doc(uid);

    const result = await db.runTransaction(async (t) => {
      const userSnap = await t.get(userRef);
      let data = userSnap.exists ? userSnap.data() : null;
      if (!data) {
        data = {
          uid,
          currentPoints: 0,
          currentBoxes: 0,
          currentGoldenBoxes: 0,
          ownershipVerified: false,
          createdAt: admin.firestore.FieldValue.serverTimestamp(),
          updatedAt: admin.firestore.FieldValue.serverTimestamp(),
          dailyStats: { boxesFromSurvival: 0, boxesFromMissions: 0 },
        };
        t.set(userRef, data);
      }

      assertNotBanned(data);

      const currentBoxes = data.currentBoxes || 0;
      if (currentBoxes <= 0) {
        throw new HttpsError("failed-precondition", "개봉 가능한 상자가 없습니다.");
      }

      // 서버 측 이코노미 확률 추첨
      // 1. 포인트: 1 ~ 3 P (균등 분포, 평균 2.0 P)
      const points = Math.floor(Math.random() * 3) + 1;

      // 2. 황금상자 추가 드롭: 10% 확률
      const goldenDropped = Math.random() < 0.10;

      const nowMs = Date.now();
      // 3. 팝업(전면) 광고 노출 및 서버 시계 기준 45초 쿨다운 강제 검증
      const { popupAd, cooldownUpdates } = enforceServerFreeClaimCooldown(
        data,
        Math.random() < 0.35,
        nowMs
      );

      // 4. 선택형 보너스 광고 제안: 팝업 광고가 없는 회차에 한해 20/65 확률
      const adOffered = !popupAd && Math.random() < (0.20 / 0.65);

      const newBoxes = currentBoxes - 1;
      const newPoints = (data.currentPoints || 0) + points;
      const newGoldenBoxes = (data.currentGoldenBoxes || 0) + (goldenDropped ? 1 : 0);
      const nextNormalExpiries = Array.isArray(data.normalBoxExpiries)
        ? consumeOldestBoxExpiry(data.normalBoxExpiries, newBoxes, nowMs)
        : null;
      const nextGoldenExpiries = goldenDropped
        ? appendBoxExpiries(data.goldenBoxExpiries, 1, nowMs + BOX_LIFETIME_MS, nowMs)
        : null;

      // users 문서 업데이트
      const boxUpdatePayload = {
        currentBoxes: newBoxes,
        currentPoints: newPoints,
        currentGoldenBoxes: newGoldenBoxes,
        ...cooldownUpdates,
        openedCount: admin.firestore.FieldValue.increment(1),
        lastBoxOpenedAt: admin.firestore.FieldValue.serverTimestamp(),
      };
      if (nextNormalExpiries !== null) {
        boxUpdatePayload.normalBoxExpiries = nextNormalExpiries;
      }
      if (nextGoldenExpiries !== null) {
        boxUpdatePayload.goldenBoxExpiries = nextGoldenExpiries;
      }
      t.update(userRef, boxUpdatePayload);

      // 포인트 원장 (users/{uid}/ledger) 불변 기록 추가
      const ledgerRef = userRef.collection("ledger").doc();
      t.set(ledgerRef, {
        id: ledgerRef.id,
        uid: uid,
        type: "BOX_OPEN",
        amount: points,
        balanceAfter: newPoints,
        goldenDropped: goldenDropped,
        description: `보급상자 개봉 (+${points}P${goldenDropped ? ", 비밀의 방 열쇠 획득!" : ""})`,
        createdAt: admin.firestore.FieldValue.serverTimestamp(),
      });

      logger.info(`🎁 [서버 상자 개봉] UID ${uid} → +${points}P (잔액: ${newPoints}P, 황금상자: ${goldenDropped})`);

      return {
        success: true,
        points,
        goldenDropped,
        popupAd,
        adOffered,
        newPoints,
        newBoxes,
        newGoldenBoxes,
      };
    });

    recordDailyEconomyMetric({
      uid,
      boxesOpened: 1,
      pointsAwarded: result.points || 0,
      popupAdsShown: result.popupAd ? 1 : 0,
    }).catch(() => {});

    return result;
  }
);

/**
 * 황금 상자 1개 개봉 (8 ~ 22P, 평균 15.0P)
 */
exports.openGoldenBox = onCall(
  {
    cors: true,
    region: "us-central1",
    memory: "256MiB",
    timeoutSeconds: 30,
  },
  async (request) => {
    const uid = request.auth?.uid;
    if (!uid) {
      throw new HttpsError("unauthenticated", "로그인이 필요합니다.");
    }

    const userRef = db.collection("users").doc(uid);

    const result = await db.runTransaction(async (t) => {
      const userSnap = await t.get(userRef);
      let data = userSnap.exists ? userSnap.data() : null;
      if (!data) {
        data = {
          uid,
          currentPoints: 0,
          currentBoxes: 0,
          currentGoldenBoxes: 0,
          ownershipVerified: false,
          createdAt: admin.firestore.FieldValue.serverTimestamp(),
          updatedAt: admin.firestore.FieldValue.serverTimestamp(),
          dailyStats: { boxesFromSurvival: 0, boxesFromMissions: 0 },
        };
        t.set(userRef, data);
      }

      assertNotBanned(data);

      const currentGoldenBoxes = data.currentGoldenBoxes || 0;
      if (currentGoldenBoxes <= 0) {
        throw new HttpsError("failed-precondition", "보유한 비밀의 방 열쇠가 없습니다.");
      }

      // 포인트 추첨: 8 ~ 22 P (균등 분포, 평균 15.0 P)
      const points = Math.floor(Math.random() * 15) + 8;

      const nowMs = Date.now();
      const newGoldenBoxes = currentGoldenBoxes - 1;
      const newPoints = (data.currentPoints || 0) + points;
      const goldenUpdatePayload = {
        currentGoldenBoxes: newGoldenBoxes,
        currentPoints: newPoints,
        lastGoldenOpenedAt: admin.firestore.FieldValue.serverTimestamp(),
      };
      if (Array.isArray(data.goldenBoxExpiries)) {
        goldenUpdatePayload.goldenBoxExpiries = consumeOldestBoxExpiry(
          data.goldenBoxExpiries,
          newGoldenBoxes,
          nowMs
        );
      }

      t.update(userRef, goldenUpdatePayload);

      const ledgerRef = userRef.collection("ledger").doc();
      t.set(ledgerRef, {
        id: ledgerRef.id,
        uid: uid,
        type: "GOLDEN_BOX_OPEN",
        amount: points,
        balanceAfter: newPoints,
        description: `비밀의 방 오픈 (+${points}P)`,
        createdAt: admin.firestore.FieldValue.serverTimestamp(),
      });

      logger.info(`⭐ [서버 황금상자 개봉] UID ${uid} → +${points}P (잔액: ${newPoints}P)`);

      return {
        success: true,
        points,
        newPoints,
        newGoldenBoxes,
      };
    });

    recordDailyEconomyMetric({
      uid,
      goldenBoxesOpened: 1,
      pointsAwarded: result.points || 0,
      rewardedAdsCompleted: 1,
    }).catch(() => {});

    return result;
  }
);

/**
 * 선택형 보너스 광고 시청 완료 보상 (+8P)
 */
exports.claimAdBonus = onCall(
  {
    cors: true,
    region: "us-central1",
    memory: "256MiB",
    timeoutSeconds: 30,
  },
  async (request) => {
    const uid = request.auth?.uid;
    if (!uid) {
      throw new HttpsError("unauthenticated", "로그인이 필요합니다.");
    }

    const userRef = db.collection("users").doc(uid);
    const bonusAmount = 8;

    const result = await db.runTransaction(async (t) => {
      const userSnap = await t.get(userRef);
      let data = userSnap.exists ? userSnap.data() : null;
      if (!data) {
        data = {
          uid,
          currentPoints: 0,
          currentBoxes: 0,
          currentGoldenBoxes: 0,
          ownershipVerified: false,
          createdAt: admin.firestore.FieldValue.serverTimestamp(),
          updatedAt: admin.firestore.FieldValue.serverTimestamp(),
          dailyStats: { boxesFromSurvival: 0, boxesFromMissions: 0 },
        };
        t.set(userRef, data);
      }

      assertNotBanned(data);

      const newPoints = (data.currentPoints || 0) + bonusAmount;

      t.update(userRef, {
        currentPoints: newPoints,
      });

      const ledgerRef = userRef.collection("ledger").doc();
      t.set(ledgerRef, {
        id: ledgerRef.id,
        uid: uid,
        type: "AD_BONUS",
        amount: bonusAmount,
        balanceAfter: newPoints,
        description: "보너스 광고 시청 보상 (+8P)",
        createdAt: admin.firestore.FieldValue.serverTimestamp(),
      });

      logger.info(`📺 [보너스 광고 적립] UID ${uid} → +${bonusAmount}P (잔액: ${newPoints}P)`);

      return {
        success: true,
        pointsAdded: bonusAmount,
        newPoints,
      };
    });

    recordDailyEconomyMetric({
      uid,
      pointsAwarded: bonusAmount,
      rewardedAdsCompleted: 1,
    }).catch(() => {});
    recordAnalyticsEvent(uid, "rewarded_ad_completed", {
      placement: "ad_offer_bonus",
      rewardPoints: bonusAmount,
    }).catch(() => {});

    return result;
  }
);

// ══════════════════════════════════════════════════════════════════
// P1-08: 미션 보상 수령 및 원장(Ledger) 기록 서버 Callable Functions
// ══════════════════════════════════════════════════════════════════

/**
 * 단건 미션 달성 보상 수령 (일일 8종 / 주간 7종)
 */
exports.claimMissionReward = onCall(
  {
    cors: true,
    region: "us-central1",
    memory: "256MiB",
    timeoutSeconds: 30,
  },
  async (request) => {
    const uid = request.auth?.uid;
    if (!uid) {
      throw new HttpsError("unauthenticated", "로그인이 필요합니다.");
    }
    const { missionId, period } = request.data || {};
    if (!missionId || !period || !["daily", "weekly"].includes(period)) {
      throw new HttpsError("invalid-argument", "유효하지 않은 요청 인자입니다.");
    }

    const now = new Date();
    const cycleKey = period === "daily" ? getDailyPeriodKey(now) : getWeeklyPeriodKey(now);
    const subCol = period === "daily" ? "daily_missions" : "weekly_missions";
    const missionRef = db.collection("users").doc(uid).collection(subCol).doc(cycleKey);
    const userRef = db.collection("users").doc(uid);

    const txResult = await db.runTransaction(async (t) => {
      const [mSnap, uSnap] = await Promise.all([t.get(missionRef), t.get(userRef)]);
      let uData = uSnap.exists ? uSnap.data() : null;
      if (!uData) {
        uData = {
          uid,
          currentPoints: 0,
          currentBoxes: 0,
          currentGoldenBoxes: 0,
          ownershipVerified: false,
          createdAt: admin.firestore.FieldValue.serverTimestamp(),
          updatedAt: admin.firestore.FieldValue.serverTimestamp(),
          dailyStats: {
            boxesFromSurvival: 0,
            boxesFromMissions: 0,
          },
        };
        t.set(userRef, uData);
      }
      assertNotBanned(uData);
      if (!mSnap.exists) {
        throw new HttpsError("not-found", "미션 데이터를 찾을 수 없습니다.");
      }

      const mData = mSnap.data();
      const mission = mData.missions?.[missionId];
      if (!mission) {
        throw new HttpsError("not-found", "해당 미션을 찾을 수 없습니다.");
      }
      if (!mission.completed) {
        throw new HttpsError("failed-precondition", "아직 달성되지 않은 미션입니다.");
      }
      if (mission.claimed) {
        throw new HttpsError("already-exists", "이미 보상을 수령한 미션입니다.");
      }

      const rewardBoxes = mission.rewardBoxes || 1;
      const currentBoxes = (uData.currentBoxes || 0) + rewardBoxes;

      // 미션 상태 업데이트
      t.update(missionRef, {
        [`missions.${missionId}.claimed`]: true,
        updatedAt: admin.firestore.FieldValue.serverTimestamp(),
      });

      // 유저 상자 추가
      const nowMs = Date.now();
      t.update(userRef, {
        currentBoxes: admin.firestore.FieldValue.increment(rewardBoxes),
        "dailyStats.boxesFromMissions": admin.firestore.FieldValue.increment(rewardBoxes),
        normalBoxExpiries: appendBoxExpiries(
          uData.normalBoxExpiries,
          rewardBoxes,
          nowMs + BOX_LIFETIME_MS,
          nowMs
        ),
      });

      // 원장(users/{uid}/ledger) 기록
      const ledgerRef = userRef.collection("ledger").doc();
      t.set(ledgerRef, {
        id: ledgerRef.id,
        uid: uid,
        type: "MISSION_REWARD",
        period,
        missionId,
        rewardBoxes,
        description: `[${period === "daily" ? "일일" : "주간"} 미션 달성] ${mission.name || missionId} (+${rewardBoxes}상자)`,
        createdAt: admin.firestore.FieldValue.serverTimestamp(),
      });

      logger.info(`🎯 [미션 보상 수령] UID ${uid} → ${missionId} (+${rewardBoxes}상자, 총 상자: ${currentBoxes})`);

      return {
        success: true,
        missionId,
        period,
        rewardBoxes,
        newBoxes: currentBoxes,
      };
    });

    if (txResult?.rewardBoxes > 0) {
      recordDailyEconomyMetric({
        uid,
        boxesEarned: txResult.rewardBoxes,
      }).catch(() => {});
      recordAnalyticsEvent(uid, "box_earned", {
        count: txResult.rewardBoxes,
        source: `mission_${period}`,
        missionId,
      }).catch(() => {});
    }

    return txResult;
  }
);

/**
 * 완료된 모든 미션 일괄 수령
 */
exports.claimAllMissions = onCall(
  {
    cors: true,
    region: "us-central1",
    memory: "256MiB",
    timeoutSeconds: 30,
  },
  async (request) => {
    const uid = request.auth?.uid;
    if (!uid) {
      throw new HttpsError("unauthenticated", "로그인이 필요합니다.");
    }
    const { period } = request.data || {};
    const periodsToProcess = period ? [period] : ["daily", "weekly"];

    const now = new Date();
    const userRef = db.collection("users").doc(uid);

    const txResult = await db.runTransaction(async (t) => {
      // 모든 Read를 먼저 실행한 뒤 Write 수행 (Firestore 트랜잭션 규칙 준수)
      const missionRefs = periodsToProcess.map((p) => {
        const cycleKey = p === "daily" ? getDailyPeriodKey(now) : getWeeklyPeriodKey(now);
        const subCol = p === "daily" ? "daily_missions" : "weekly_missions";
        return { p, ref: userRef.collection(subCol).doc(cycleKey) };
      });
      const [uSnap, ...mSnaps] = await Promise.all([
        t.get(userRef),
        ...missionRefs.map((item) => t.get(item.ref)),
      ]);

      let uData = uSnap.exists ? uSnap.data() : null;
      if (!uData) {
        uData = {
          uid,
          currentPoints: 0,
          currentBoxes: 0,
          currentGoldenBoxes: 0,
          ownershipVerified: false,
          createdAt: admin.firestore.FieldValue.serverTimestamp(),
          updatedAt: admin.firestore.FieldValue.serverTimestamp(),
          dailyStats: {
            boxesFromSurvival: 0,
            boxesFromMissions: 0,
          },
        };
        t.set(userRef, uData);
      }
      assertNotBanned(uData);

      let totalBoxes = 0;
      const claimedList = [];
      const updates = [];

      for (let i = 0; i < missionRefs.length; i++) {
        const { p, ref: mRef } = missionRefs[i];
        const mSnap = mSnaps[i];

        if (mSnap.exists) {
          const mData = mSnap.data();
          const missions = mData.missions || {};
          const fieldUpdates = {};

          for (const [mId, mInfo] of Object.entries(missions)) {
            if (mInfo.completed && !mInfo.claimed) {
              const boxes = mInfo.rewardBoxes || 1;
              totalBoxes += boxes;
              claimedList.push({ missionId: mId, period: p, rewardBoxes: boxes });
              fieldUpdates[`missions.${mId}.claimed`] = true;
            }
          }

          if (Object.keys(fieldUpdates).length > 0) {
            fieldUpdates.updatedAt = admin.firestore.FieldValue.serverTimestamp();
            updates.push({ ref: mRef, data: fieldUpdates });
          }
        }
      }

      if (totalBoxes === 0) {
        return {
          success: true,
          claimedCount: 0,
          totalBoxes: 0,
          claimedMissions: [],
        };
      }

      for (const u of updates) {
        t.update(u.ref, u.data);
      }

      const newBoxes = (uData.currentBoxes || 0) + totalBoxes;

      const nowMs = Date.now();
      t.update(userRef, {
        currentBoxes: admin.firestore.FieldValue.increment(totalBoxes),
        "dailyStats.boxesFromMissions": admin.firestore.FieldValue.increment(totalBoxes),
        normalBoxExpiries: appendBoxExpiries(
          uData.normalBoxExpiries,
          totalBoxes,
          nowMs + BOX_LIFETIME_MS,
          nowMs
        ),
      });

      const ledgerRef = userRef.collection("ledger").doc();
      t.set(ledgerRef, {
        id: ledgerRef.id,
        uid: uid,
        type: "MISSION_ALL_REWARD",
        totalBoxes,
        claimedCount: claimedList.length,
        description: `[미션 일괄 수령] ${claimedList.length}개 미션 완료 (+${totalBoxes}상자)`,
        createdAt: admin.firestore.FieldValue.serverTimestamp(),
      });

      logger.info(`🎯 [미션 일괄 수령] UID ${uid} → ${claimedList.length}개 완료 (+${totalBoxes}상자, 총 상자: ${newBoxes})`);

      return {
        success: true,
        claimedCount: claimedList.length,
        totalBoxes,
        newBoxes,
        claimedMissions: claimedList,
      };
    });

    if (txResult?.totalBoxes > 0) {
      recordDailyEconomyMetric({
        uid,
        boxesEarned: txResult.totalBoxes,
      }).catch(() => {});
      recordAnalyticsEvent(uid, "box_earned", {
        count: txResult.totalBoxes,
        source: "mission_claim_all",
        claimedCount: txResult.claimedCount || 0,
      }).catch(() => {});
    }

    return txResult;
  }
);

/**
 * 현재 주기 미션 상태 조회
 */
exports.getUserMissions = onCall(
  {
    cors: true,
    region: "us-central1",
    memory: "256MiB",
    timeoutSeconds: 30,
  },
  async (request) => {
    const uid = request.auth?.uid;
    if (!uid) {
      throw new HttpsError("unauthenticated", "로그인이 필요합니다.");
    }

    const now = new Date();
    const dailyKey = getDailyPeriodKey(now);
    const weeklyKey = getWeeklyPeriodKey(now);

    const dailyRef = db.collection("users").doc(uid).collection("daily_missions").doc(dailyKey);
    const weeklyRef = db.collection("users").doc(uid).collection("weekly_missions").doc(weeklyKey);

    const [dailySnap, weeklySnap] = await Promise.all([dailyRef.get(), weeklyRef.get()]);

    const dailyMissions = dailySnap.exists ? dailySnap.data().missions : initDailyMissionsData();
    const weeklyMissions = weeklySnap.exists ? weeklySnap.data().missions : initWeeklyMissionsData();

    return {
      dailyKey,
      weeklyKey,
      dailyMissions,
      weeklyMissions,
    };
  }
);

/**
 * 프로토타입 데모 도구 / 로컬 데모 매치 상태 <-> 서버 Firestore 동기화
 * (상용 전환 시 P1-12 단계에서 비활성화 또는 제거 예정)
 */
exports.syncDemoState = onCall(
  {
    cors: true,
    region: "us-central1",
    memory: "256MiB",
    timeoutSeconds: 30,
  },
  async (request) => {
    const uid = request.auth?.uid;
    if (!uid) {
      throw new HttpsError("unauthenticated", "로그인이 필요합니다.");
    }

    const {
      action,
      count,
      amount,
      points,
      goldenDropped,
      period,
      minBoxes,
      minGoldenBoxes,
      description,
      normalBoxExpiries,
      goldenBoxExpiries,
      todayBoxesEarned,
      dailyProgress,
      weeklyProgress,
      match,
      streak,
      lastAttendanceIso,
      rouletteTickets,
      isSpecial,
    } = request.data || {};
    if (!action) {
      throw new HttpsError("invalid-argument", "action이 필요합니다.");
    }

    const userRef = db.collection("users").doc(uid);
    const now = new Date();
    const dailyKey = getDailyPeriodKey(now);
    const weeklyKey = getWeeklyPeriodKey(now);
    const dailyRef = userRef.collection("daily_missions").doc(dailyKey);
    const weeklyRef = userRef.collection("weekly_missions").doc(weeklyKey);

    const needsDaily =
      action === "complete_missions" && period !== "weekly" ||
      action === "sync_match_settlement" ||
      action === "claim_demo_mission_boxes";
    const needsWeekly =
      action === "complete_missions" && period === "weekly" ||
      action === "sync_match_settlement" ||
      action === "claim_demo_mission_boxes";

    const txResult = await db.runTransaction(async (t) => {
      // 모든 Read를 Write 전에 먼저 실행 (Firestore 트랜잭션 규칙 준수)
      const [uSnap, dSnap, wSnap] = await Promise.all([
        t.get(userRef),
        needsDaily ? t.get(dailyRef) : Promise.resolve(null),
        needsWeekly ? t.get(weeklyRef) : Promise.resolve(null),
      ]);

      let uData = uSnap.exists ? uSnap.data() : null;
      if (!uData) {
        uData = {
          uid,
          currentPoints: 0,
          currentBoxes: 0,
          currentGoldenBoxes: 0,
          ownershipVerified: false,
          createdAt: admin.firestore.FieldValue.serverTimestamp(),
          updatedAt: admin.firestore.FieldValue.serverTimestamp(),
          dailyStats: { boxesFromSurvival: 0, boxesFromMissions: 0 },
        };
        t.set(userRef, uData);
      }

      // 선택적 인벤토리 메타데이터(만료 시각 등) 병합 헬퍼
      function buildInventoryMetaUpdates() {
        const extra = {};
        if (Array.isArray(normalBoxExpiries)) {
          extra.normalBoxExpiries = normalBoxExpiries.slice(0, 100);
        }
        if (Array.isArray(goldenBoxExpiries)) {
          extra.goldenBoxExpiries = goldenBoxExpiries.slice(0, 50);
        }
        if (typeof todayBoxesEarned === "number") {
          extra.todayBoxesEarned = todayBoxesEarned;
        }
        return extra;
      }

      // 클라이언트 미션 진행도를 서버 daily/weekly 문서에 반영하는 헬퍼
      function applyMissionSyncWrites() {
        if (dailyProgress && typeof dailyProgress === "object") {
          const baseDaily = (dSnap && dSnap.exists ? dSnap.data()?.missions : null) || initDailyMissionsData();
          for (const [mId, info] of Object.entries(dailyProgress)) {
            if (!baseDaily[mId] || typeof info !== "object") continue;
            const pVal = Number(info.progress) || 0;
            baseDaily[mId].progress = Math.max(baseDaily[mId].progress || 0, Math.min(baseDaily[mId].target, pVal));
            baseDaily[mId].completed = baseDaily[mId].progress >= baseDaily[mId].target;
            if (info.claimed === true) {
              baseDaily[mId].claimed = true;
            }
          }
          const allCleared = Object.keys(DAILY_MISSION_CONFIG).every((id) => baseDaily[id]?.completed);
          t.set(
            dailyRef,
            {
              cycleKey: dailyKey,
              missions: baseDaily,
              allCleared,
              updatedAt: admin.firestore.FieldValue.serverTimestamp(),
            },
            { merge: true }
          );
        }

        if (weeklyProgress && typeof weeklyProgress === "object") {
          const baseWeekly = (wSnap && wSnap.exists ? wSnap.data()?.missions : null) || initWeeklyMissionsData();
          for (const [mId, info] of Object.entries(weeklyProgress)) {
            if (!baseWeekly[mId] || typeof info !== "object") continue;
            const pVal = Number(info.progress) || 0;
            baseWeekly[mId].progress = Math.max(baseWeekly[mId].progress || 0, Math.min(baseWeekly[mId].target, pVal));
            baseWeekly[mId].completed = baseWeekly[mId].progress >= baseWeekly[mId].target;
            if (info.claimed === true) {
              baseWeekly[mId].claimed = true;
            }
          }
          t.set(
            weeklyRef,
            {
              cycleKey: weeklyKey,
              missions: baseWeekly,
              updatedAt: admin.firestore.FieldValue.serverTimestamp(),
            },
            { merge: true }
          );
        }
      }

      if (action === "add_boxes") {
        const n = Math.max(1, Math.min(50, Number(count) || 1));
        const newBoxes = (uData.currentBoxes || 0) + n;
        t.update(userRef, {
          currentBoxes: newBoxes,
          ...buildInventoryMetaUpdates(),
          updatedAt: admin.firestore.FieldValue.serverTimestamp(),
        });
        logger.info(`🧪 [데모 상자 추가] UID ${uid} +${n} (잔여: ${newBoxes})`);
        return { success: true, currentBoxes: newBoxes };
      }

      if (action === "claim_demo_mission_boxes") {
        const n = Math.max(1, Math.min(50, Number(count) || 1));
        const newBoxes = (uData.currentBoxes || 0) + n;
        t.update(userRef, {
          currentBoxes: newBoxes,
          ...buildInventoryMetaUpdates(),
          "dailyStats.boxesFromMissions": admin.firestore.FieldValue.increment(n),
          updatedAt: admin.firestore.FieldValue.serverTimestamp(),
        });
        applyMissionSyncWrites();
        const ledgerRef = userRef.collection("ledger").doc();
        t.set(ledgerRef, {
          id: ledgerRef.id,
          uid,
          type: "MISSION_REWARD",
          rewardBoxes: n,
          description: description || `[데모 미션 보상] 상자 +${n}개 수령`,
          createdAt: admin.firestore.FieldValue.serverTimestamp(),
        });
        logger.info(`🎯 [데모 미션 상자 동기화] UID ${uid} +${n} (잔여: ${newBoxes})`);
        return { success: true, currentBoxes: newBoxes };
      }

      if (action === "sync_match_settlement") {
        const addedPlayMin = Math.max(
          0,
          Math.min(180, Number(request.data?.addedPlayMinutes) || 0)
        );
        const todayKey = getDailyPeriodKey(new Date());
        const sameCycle = uData.todayPlayCycleKey === todayKey;
        const prevPlayMin = sameCycle ? Number(uData.todayPlayMinutes || 0) : 0;
        const nextPlayMin = prevPlayMin + addedPlayMin;
        const userUpdates = {
          todayPlayCycleKey: todayKey,
          todayPlayMinutes: nextPlayMin,
          updatedAt: admin.firestore.FieldValue.serverTimestamp(),
        };
        if (!sameCycle) {
          userUpdates.claimedPlaySteps = [];
        }
        t.update(userRef, userUpdates);
        applyMissionSyncWrites();

        if (match && typeof match === "object" && match.id) {
          const matchRef = userRef.collection("matches").doc(String(match.id));
          t.set(matchRef, {
            uid,
            matchId: String(match.id),
            mapName: formatPubgMapName(match.map || "에란겔"),
            gameMode: String(match.mode || "솔로"),
            winPlace: Number(match.rank) || 1,
            kills: Number(match.kills) || 0,
            damage: Number(match.damage) || 0,
            timeSurvivedMin: Number(match.minutes) || 0,
            timeSurvivedSec: (Number(match.minutes) || 0) * 60,
            boxesGranted: 0,
            claimableBoxes: 0,
            playMinutesGranted: addedPlayMin,
            rewardStatus: addedPlayMin > 0 ? "TIME_RECORDED" : "UNDER_1MIN",
            playedAt: admin.firestore.FieldValue.serverTimestamp(),
            processedAt: admin.firestore.FieldValue.serverTimestamp(),
          });
        }
        logger.info(`🎮 [데모 매치 기록 동기화] UID ${uid} 플레이시간 +${addedPlayMin}분 (오늘 ${nextPlayMin}분)`);
        return {
          success: true,
          addedPlayMinutes: addedPlayMin,
          todayPlayMinutes: nextPlayMin,
        };
      }

      if (action === "sync_playtime_reward") {
        const step = Math.floor(Number(request.data?.step) || 0);
        if (step < 1 || step > 35) {
          throw new HttpsError("invalid-argument", "유효하지 않은 보상 구간입니다.");
        }
        const todayKey = getDailyPeriodKey(new Date());
        const extraPlayMin =
          uData.dailyExtraPlayMinutesCycleKey === todayKey
            ? Number(uData.dailyExtraPlayMinutes || 0)
            : uData.dailyExtraBoxCapCycleKey === todayKey &&
                Number(uData.dailyExtraBoxCap || 0) > 0
              ? 25
              : 0;
        const maxSteps = Math.floor((100 + extraPlayMin) / 5);
        if (step > maxSteps) {
          throw new HttpsError(
            "failed-precondition",
            "오늘 플레이시간 보상 한도를 초과했습니다."
          );
        }

        const sameCycle = uData.todayPlayCycleKey === todayKey;
        const serverPlayMin = sameCycle
          ? Number(uData.todayPlayMinutes || 0)
          : 0;
        const clientPlayMin = Number(request.data?.todayPlayMinutes || 0);
        const resolvedPlayMin = Math.max(serverPlayMin, clientPlayMin);
        const prevClaimed =
          sameCycle && Array.isArray(uData.claimedPlaySteps)
            ? uData.claimedPlaySteps.map(Number).filter((n) => n > 0)
            : [];

        if (prevClaimed.includes(step)) {
          return {
            success: true,
            alreadyClaimed: true,
            points: 0,
            currentPoints: uData.currentPoints || 0,
          };
        }

        const { cooldownUpdates } = enforceServerFreeClaimCooldown(
          uData,
          Boolean(request.data?.popupAdShown),
          Date.now()
        );
        const pts = Math.max(1, Math.min(10, Number(points) || 1));
        const hasGolden = Boolean(goldenDropped);
        const newPoints = (uData.currentPoints || 0) + pts;
        const newGolden = (uData.currentGoldenBoxes || 0) + (hasGolden ? 1 : 0);
        const nextClaimed = Array.from(new Set([...prevClaimed, step])).sort(
          (a, b) => a - b
        );
        const invMeta = buildInventoryMetaUpdates();
        if (hasGolden && !invMeta.goldenBoxExpiries) {
          invMeta.goldenBoxExpiries = appendBoxExpiries(
            uData.goldenBoxExpiries,
            1,
            Date.now() + BOX_LIFETIME_MS,
            Date.now()
          );
        }

        t.update(userRef, {
          currentPoints: newPoints,
          currentGoldenBoxes: newGolden,
          todayPlayCycleKey: todayKey,
          todayPlayMinutes: resolvedPlayMin,
          claimedPlaySteps: nextClaimed,
          ...invMeta,
          ...cooldownUpdates,
          openedCount: admin.firestore.FieldValue.increment(1),
          lastBoxOpenedAt: admin.firestore.FieldValue.serverTimestamp(),
          updatedAt: admin.firestore.FieldValue.serverTimestamp(),
        });

        const ledgerRef = userRef.collection("ledger").doc();
        t.set(ledgerRef, {
          id: ledgerRef.id,
          uid,
          type: "PLAYTIME_REWARD",
          amount: pts,
          balanceAfter: newPoints,
          goldenDropped: hasGolden,
          description: `플레이 ${step * 5}분 보상 (+${pts}P${hasGolden ? ", 비밀의 방 열쇠 획득!" : ""})`,
          createdAt: admin.firestore.FieldValue.serverTimestamp(),
        });

        logger.info(
          `⏱ [플레이시간 보상] UID ${uid} step=${step}(${step * 5}분) → +${pts}P (열쇠=${hasGolden})`
        );
        return {
          success: true,
          alreadyClaimed: false,
          points: pts,
          goldenDropped: hasGolden,
          newPoints,
          newGoldenBoxes: newGolden,
          claimedPlaySteps: nextClaimed,
        };
      }

      if (action === "sync_batch_box_opened") {
        const batchCount = Math.max(1, Math.min(5, Math.floor(Number(count) || 1)));
        const pts = Math.max(batchCount, Math.min(batchCount * 10, Number(points) || batchCount));
        const goldenCnt = Math.max(
          0,
          Math.min(batchCount, Math.floor(Number(request.data?.goldenDroppedCount) || 0))
        );
        const curBoxes = Math.max(0, Number(uData.currentBoxes || 0));
        const invMeta = buildInventoryMetaUpdates();
        const decrementedBoxes = Math.max(0, curBoxes - batchCount);
        const newBoxes = Array.isArray(invMeta.normalBoxExpiries)
          ? invMeta.normalBoxExpiries.length
          : decrementedBoxes;
        const newPoints = (uData.currentPoints || 0) + pts;
        const incrementedGolden = (uData.currentGoldenBoxes || 0) + goldenCnt;
        const newGolden = Array.isArray(invMeta.goldenBoxExpiries)
          ? invMeta.goldenBoxExpiries.length
          : incrementedGolden;
        if (goldenCnt > 0 && !invMeta.goldenBoxExpiries) {
          invMeta.goldenBoxExpiries = appendBoxExpiries(
            uData.goldenBoxExpiries,
            goldenCnt,
            Date.now() + BOX_LIFETIME_MS,
            Date.now()
          );
        }

        t.update(userRef, {
          currentBoxes: newBoxes,
          currentPoints: newPoints,
          currentGoldenBoxes: newGolden,
          ...invMeta,
          openedCount: admin.firestore.FieldValue.increment(batchCount),
          lastBoxOpenedAt: admin.firestore.FieldValue.serverTimestamp(),
          updatedAt: admin.firestore.FieldValue.serverTimestamp(),
        });

        const ledgerRef = userRef.collection("ledger").doc();
        t.set(ledgerRef, {
          id: ledgerRef.id,
          uid,
          type: "BATCH_BOX_OPEN",
          batchCount,
          pointsDelta: pts,
          balanceAfter: newPoints,
          goldenDroppedCount: goldenCnt,
          description: `보급상자 ${batchCount}개 일괄 개봉 (광고, +${pts}P${goldenCnt > 0 ? `, 비밀의 방 열쇠 +${goldenCnt}` : ""})`,
          createdAt: admin.firestore.FieldValue.serverTimestamp(),
        });

        logger.info(
          `📦 [보급상자 일괄 개봉(광고)] UID ${uid} count=${batchCount} → +${pts}P (열쇠=${goldenCnt})`
        );
        return {
          success: true,
          batchCount,
          points: pts,
          goldenDroppedCount: goldenCnt,
          newPoints,
          newBoxes,
          newGoldenBoxes: newGolden,
        };
      }

      if (action === "sync_batch_playtime_reward") {
        const rawSteps = Array.isArray(request.data?.steps)
          ? request.data.steps
              .map((s) => Math.floor(Number(s) || 0))
              .filter((s) => s >= 1 && s <= 35)
          : [];
        const uniqueSteps = Array.from(new Set(rawSteps)).slice(0, 5);
        if (uniqueSteps.length === 0) {
          throw new HttpsError("invalid-argument", "유효한 플레이시간 보상 구간이 없습니다.");
        }

        const todayKey = getDailyPeriodKey(new Date());
        const sameCycle = uData.todayPlayCycleKey === todayKey;
        const serverPlayMin = sameCycle ? Number(uData.todayPlayMinutes || 0) : 0;
        const clientPlayMin = Number(request.data?.todayPlayMinutes || 0);
        const resolvedPlayMin = Math.max(serverPlayMin, clientPlayMin);
        const prevClaimed =
          sameCycle && Array.isArray(uData.claimedPlaySteps)
            ? uData.claimedPlaySteps.map(Number).filter((n) => n > 0)
            : [];

        const freshSteps = uniqueSteps.filter((s) => !prevClaimed.includes(s));
        if (freshSteps.length === 0) {
          return {
            success: true,
            alreadyClaimed: true,
            points: 0,
            currentPoints: uData.currentPoints || 0,
          };
        }

        const batchCount = freshSteps.length;
        const pts = Math.max(
          batchCount,
          Math.min(batchCount * 10, Number(points) || batchCount)
        );
        const goldenCnt = Math.max(
          0,
          Math.min(batchCount, Math.floor(Number(request.data?.goldenDroppedCount) || 0))
        );
        const newPoints = (uData.currentPoints || 0) + pts;
        const newGolden = (uData.currentGoldenBoxes || 0) + goldenCnt;
        const nextClaimed = Array.from(
          new Set([...prevClaimed, ...freshSteps])
        ).sort((a, b) => a - b);
        const invMeta = buildInventoryMetaUpdates();
        if (goldenCnt > 0 && !invMeta.goldenBoxExpiries) {
          invMeta.goldenBoxExpiries = appendBoxExpiries(
            uData.goldenBoxExpiries,
            goldenCnt,
            Date.now() + BOX_LIFETIME_MS,
            Date.now()
          );
        }

        t.update(userRef, {
          currentPoints: newPoints,
          currentGoldenBoxes: newGolden,
          todayPlayCycleKey: todayKey,
          todayPlayMinutes: resolvedPlayMin,
          claimedPlaySteps: nextClaimed,
          ...invMeta,
          openedCount: admin.firestore.FieldValue.increment(batchCount),
          lastBoxOpenedAt: admin.firestore.FieldValue.serverTimestamp(),
          updatedAt: admin.firestore.FieldValue.serverTimestamp(),
        });

        const ledgerRef = userRef.collection("ledger").doc();
        t.set(ledgerRef, {
          id: ledgerRef.id,
          uid,
          type: "BATCH_PLAYTIME_REWARD",
          steps: freshSteps,
          batchCount,
          pointsDelta: pts,
          balanceAfter: newPoints,
          goldenDroppedCount: goldenCnt,
          description: `플레이시간 보상 ${batchCount}개 일괄 수령 (광고, +${pts}P${goldenCnt > 0 ? `, 비밀의 방 열쇠 +${goldenCnt}` : ""})`,
          createdAt: admin.firestore.FieldValue.serverTimestamp(),
        });

        logger.info(
          `⏱ [플레이시간 일괄 수령(광고)] UID ${uid} steps=[${freshSteps.join(",")}] → +${pts}P (열쇠=${goldenCnt})`
        );
        return {
          success: true,
          alreadyClaimed: false,
          batchCount,
          points: pts,
          goldenDroppedCount: goldenCnt,
          newPoints,
          newGoldenBoxes: newGolden,
          claimedPlaySteps: nextClaimed,
        };
      }

      if (action === "add_play_minutes") {
        const mins = Math.max(1, Math.min(300, Number(request.data?.minutes) || 15));
        const todayKey = getDailyPeriodKey(new Date());
        const sameCycle = uData.todayPlayCycleKey === todayKey;
        const prevPlayMin = sameCycle ? Number(uData.todayPlayMinutes || 0) : 0;
        const nextPlayMin = prevPlayMin + mins;
        const userUpdates = {
          todayPlayCycleKey: todayKey,
          todayPlayMinutes: nextPlayMin,
          updatedAt: admin.firestore.FieldValue.serverTimestamp(),
        };
        if (!sameCycle) {
          userUpdates.claimedPlaySteps = [];
        }
        t.update(userRef, userUpdates);
        logger.info(`🧪 [데모 플레이시간 추가] UID ${uid} +${mins}분 (오늘 ${nextPlayMin}분)`);
        return { success: true, todayPlayMinutes: nextPlayMin };
      }

      if (
        action === "expand_daily_playtime_cap" ||
        action === "expand_daily_box_cap"
      ) {
        const todayKey = getDailyPeriodKey(new Date());
        const MAX_EXTRA_MINUTES = 75; // 25분 × 최대 3회
        const STEP_EXTRA_MINUTES = 25;
        const currentExtra =
          uData.dailyExtraPlayMinutesCycleKey === todayKey
            ? Number(uData.dailyExtraPlayMinutes || 0)
            : 0;
        if (currentExtra >= MAX_EXTRA_MINUTES) {
          return {
            success: true,
            alreadyExpanded: true,
            dailyExtraPlayMinutes: currentExtra,
            cycleKey: todayKey,
          };
        }
        const nextExtra = Math.min(
          MAX_EXTRA_MINUTES,
          currentExtra + STEP_EXTRA_MINUTES
        );
        t.update(userRef, {
          dailyExtraPlayMinutes: nextExtra,
          dailyExtraPlayMinutesCycleKey: todayKey,
          updatedAt: admin.firestore.FieldValue.serverTimestamp(),
        });
        logger.info(`📺 [일일 플레이시간 한도 확장] UID ${uid} → +${nextExtra}분 (주기: ${todayKey})`);
        return {
          success: true,
          alreadyExpanded: false,
          dailyExtraPlayMinutes: nextExtra,
          cycleKey: todayKey,
        };
      }

      if (action === "sync_quiz_reward") {
        const todayKey = getDailyPeriodKey(new Date());
        const sameCycle = uData.dailyQuizCycleKey === todayKey;
        const prevPlayed = sameCycle ? Number(uData.dailyQuizPlayed || 0) : 0;
        const prevAdUnlocked = sameCycle
          ? Number(uData.dailyQuizAdUnlocked || 0)
          : 0;
        const clientAdUnlocked = Math.min(
          1,
          Math.max(0, Number(request.data?.dailyQuizAdUnlocked) || 0)
        );
        const resolvedAdUnlocked = Math.max(prevAdUnlocked, clientAdUnlocked);
        const maxAllowed = 1 + resolvedAdUnlocked; // 기본 1회 + 광고 추가 최대 1회

        if (prevPlayed >= maxAllowed) {
          return {
            success: true,
            alreadyClaimed: true,
            points: 0,
            currentPoints: uData.currentPoints || 0,
          };
        }

        const isCorrect = Boolean(request.data?.isCorrect);
        const pts = isCorrect
          ? Math.max(1, Math.min(10, Number(points) || 1))
          : 1;
        const hasGolden = isCorrect && Boolean(goldenDropped);
        const newPoints = (uData.currentPoints || 0) + pts;
        const newGolden = (uData.currentGoldenBoxes || 0) + (hasGolden ? 1 : 0);
        const nextPlayed = prevPlayed + 1;
        const invMeta = buildInventoryMetaUpdates();
        if (hasGolden && !invMeta.goldenBoxExpiries) {
          invMeta.goldenBoxExpiries = appendBoxExpiries(
            uData.goldenBoxExpiries,
            1,
            Date.now() + BOX_LIFETIME_MS,
            Date.now()
          );
        }

        const updates = {
          currentPoints: newPoints,
          currentGoldenBoxes: newGolden,
          dailyQuizCycleKey: todayKey,
          dailyQuizPlayed: nextPlayed,
          dailyQuizAdUnlocked: resolvedAdUnlocked,
          ...invMeta,
          updatedAt: admin.firestore.FieldValue.serverTimestamp(),
        };
        if (isCorrect) {
          updates.openedCount = admin.firestore.FieldValue.increment(1);
          updates.lastBoxOpenedAt = admin.firestore.FieldValue.serverTimestamp();
        }
        t.update(userRef, updates);

        const ledgerRef = userRef.collection("ledger").doc();
        t.set(ledgerRef, {
          id: ledgerRef.id,
          uid,
          type: "QUIZ_REWARD",
          quizId: String(request.data?.quizId || ""),
          isCorrect,
          pointsDelta: pts,
          balanceAfter: newPoints,
          goldenDropped: hasGolden,
          description: isCorrect
            ? `배그 OX 퀴즈 정답 (+${pts}P${hasGolden ? ", 비밀의 방 열쇠 획득!" : ""})`
            : `배그 OX 퀴즈 참여 보상 (+${pts}P)`,
          createdAt: admin.firestore.FieldValue.serverTimestamp(),
        });

        logger.info(
          `❓ [배그 OX 퀴즈] UID ${uid} (${nextPlayed}/${maxAllowed}) 정답=${isCorrect} → +${pts}P (열쇠=${hasGolden})`
        );
        return {
          success: true,
          alreadyClaimed: false,
          points: pts,
          goldenDropped: hasGolden,
          newPoints,
          newGoldenBoxes: newGolden,
          dailyQuizPlayed: nextPlayed,
        };
      }

      if (action === "unlock_extra_quiz") {
        const todayKey = getDailyPeriodKey(new Date());
        const sameCycle = uData.dailyQuizCycleKey === todayKey;
        const currentUnlocked = sameCycle
          ? Number(uData.dailyQuizAdUnlocked || 0)
          : 0;
        if (currentUnlocked >= 1) {
          return {
            success: true,
            alreadyUnlocked: true,
            dailyQuizAdUnlocked: currentUnlocked,
            cycleKey: todayKey,
          };
        }
        t.update(userRef, {
          dailyQuizCycleKey: todayKey,
          dailyQuizAdUnlocked: 1,
          updatedAt: admin.firestore.FieldValue.serverTimestamp(),
        });
        logger.info(`📺 [배그 OX 퀴즈 추가 해금] UID ${uid} → +1문제 (주기: ${todayKey})`);
        return {
          success: true,
          alreadyUnlocked: false,
          dailyQuizAdUnlocked: 1,
          cycleKey: todayKey,
        };
      }

      if (action === "claim_match_golden_ad") {
        const nowMs = Date.now();
        const newGolden = (uData.currentGoldenBoxes || 0) + 1;
        const nextGoldenExpiries = appendBoxExpiries(
          uData.goldenBoxExpiries,
          1,
          nowMs + BOX_LIFETIME_MS,
          nowMs
        );
        const pendingOffers = Math.max(0, Number(uData.pendingMatchGoldenOffers || 0) - 1);
        t.update(userRef, {
          currentGoldenBoxes: newGolden,
          goldenBoxExpiries: nextGoldenExpiries,
          pendingMatchGoldenOffers: pendingOffers,
          updatedAt: admin.firestore.FieldValue.serverTimestamp(),
        });
        const ledgerRef = userRef.collection("ledger").doc();
        t.set(ledgerRef, {
          id: ledgerRef.id,
          uid,
          type: "MATCH_CLAIM_GOLDEN_AD",
          rewardGoldenBoxes: 1,
          description: "매치 보급상자 수령 5% 행운 찬스 광고 시청 (비밀의 방 열쇠 +1개)",
          createdAt: admin.firestore.FieldValue.serverTimestamp(),
        });
        logger.info(`🌟 [매치 수령 5% 황금상자 광고 보상] UID ${uid} 황금상자 +1 (총: ${newGolden})`);
        return { success: true, currentGoldenBoxes: newGolden };
      }

      if (action === "add_golden_boxes") {
        const n = Math.max(1, Math.min(20, Number(count) || 1));
        const newGolden = (uData.currentGoldenBoxes || 0) + n;
        t.update(userRef, {
          currentGoldenBoxes: newGolden,
          ...buildInventoryMetaUpdates(),
          updatedAt: admin.firestore.FieldValue.serverTimestamp(),
        });
        logger.info(`🧪 [데모 황금상자 추가] UID ${uid} +${n} (잔여: ${newGolden})`);
        return { success: true, currentGoldenBoxes: newGolden };
      }

      if (action === "sync_box_opened") {
        const { cooldownUpdates } = enforceServerFreeClaimCooldown(
          uData,
          Boolean(request.data?.popupAdShown),
          Date.now()
        );
        const pts = Math.max(1, Math.min(10, Number(points) || 1));
        const hasGolden = Boolean(goldenDropped);
        const invMeta = buildInventoryMetaUpdates();
        const decrementedBoxes = Math.max(0, (uData.currentBoxes || 0) - 1);
        const newBoxes = Array.isArray(invMeta.normalBoxExpiries)
          ? invMeta.normalBoxExpiries.length
          : decrementedBoxes;
        const newPoints = (uData.currentPoints || 0) + pts;
        const incrementedGolden =
          (uData.currentGoldenBoxes || 0) + (hasGolden ? 1 : 0);
        const newGolden = Array.isArray(invMeta.goldenBoxExpiries)
          ? invMeta.goldenBoxExpiries.length
          : incrementedGolden;

        t.update(userRef, {
          currentBoxes: newBoxes,
          currentPoints: newPoints,
          currentGoldenBoxes: newGolden,
          ...invMeta,
          ...cooldownUpdates,
          openedCount: admin.firestore.FieldValue.increment(1),
          lastBoxOpenedAt: admin.firestore.FieldValue.serverTimestamp(),
          updatedAt: admin.firestore.FieldValue.serverTimestamp(),
        });

        const ledgerRef = userRef.collection("ledger").doc();
        t.set(ledgerRef, {
          id: ledgerRef.id,
          uid,
          type: "BOX_OPEN",
          amount: pts,
          balanceAfter: newPoints,
          goldenDropped: hasGolden,
          description: `보급상자 개봉 (+${pts}P${hasGolden ? ", 비밀의 방 열쇠 획득!" : ""})`,
          createdAt: admin.firestore.FieldValue.serverTimestamp(),
        });

        logger.info(`🎁 [서버 상자 개봉 동기화] UID ${uid} → +${pts}P (잔여 상자: ${newBoxes}, 황금상자: ${newGolden})`);
        return {
          success: true,
          points: pts,
          goldenDropped: hasGolden,
          newPoints,
          newBoxes,
          newGoldenBoxes: newGolden,
        };
      }

      if (action === "sync_golden_box_opened") {
        const pts = Math.max(1, Math.min(100, Number(points) || 10));
        const invMeta = buildInventoryMetaUpdates();
        const decrementedGolden = Math.max(0, (uData.currentGoldenBoxes || 0) - 1);
        const newGolden = Array.isArray(invMeta.goldenBoxExpiries)
          ? invMeta.goldenBoxExpiries.length
          : decrementedGolden;
        const newPoints = (uData.currentPoints || 0) + pts;

        t.update(userRef, {
          currentGoldenBoxes: newGolden,
          currentPoints: newPoints,
          ...invMeta,
          lastBoxOpenedAt: admin.firestore.FieldValue.serverTimestamp(),
          updatedAt: admin.firestore.FieldValue.serverTimestamp(),
        });

        const ledgerRef = userRef.collection("ledger").doc();
        t.set(ledgerRef, {
          id: ledgerRef.id,
          uid,
          type: "GOLDEN_BOX_OPEN",
          amount: pts,
          balanceAfter: newPoints,
          description: `비밀의 방 오픈 (+${pts}P)`,
          createdAt: admin.firestore.FieldValue.serverTimestamp(),
        });

        logger.info(`⭐ [서버 황금상자 개봉 동기화] UID ${uid} → +${pts}P (잔여 황금상자: ${newGolden})`);
        return {
          success: true,
          points: pts,
          newPoints,
          newGoldenBoxes: newGolden,
        };
      }

      if (action === "sync_roulette_reward") {
        const pts = Math.max(0, Math.min(1000, Number(points) || 0));
        const isAdSpinFlag = Boolean(request.data?.isAdSpin);
        const watchedAdFlag = Boolean(request.data?.watchedAd);
        const todayKey = getDailyPeriodKey(new Date());
        const currentAdUsed =
          uData.dailyAdRouletteCycleKey === todayKey
            ? Number(uData.dailyAdRouletteUsed || 0)
            : 0;

        if (isAdSpinFlag && currentAdUsed >= 2) {
          throw new HttpsError(
            "failed-precondition",
            "오늘 영상 광고 추가 룰렛 횟수(2회)를 모두 사용했습니다."
          );
        }

        const newPoints = (uData.currentPoints || 0) + pts;
        const updates = {
          currentPoints: newPoints,
          updatedAt: admin.firestore.FieldValue.serverTimestamp(),
        };
        if (typeof streak === "number") updates.attendanceStreak = streak;
        if (typeof lastAttendanceIso === "string") updates.lastAttendanceIso = lastAttendanceIso;
        if (typeof rouletteTickets === "number") updates.rouletteTickets = rouletteTickets;
        if (isAdSpinFlag) {
          updates.dailyAdRouletteUsed = currentAdUsed + 1;
          updates.dailyAdRouletteCycleKey = todayKey;
        }

        t.update(userRef, updates);

        const ledgerType = isSpecial
          ? "SPECIAL_ROULETTE"
          : isAdSpinFlag
            ? "AD_ROULETTE"
            : "DAILY_ATTENDANCE";
        const defaultDesc = isSpecial
          ? `특별 룰렛 당첨 (+${pts}P)`
          : isAdSpinFlag
            ? `광고 추가 룰렛 당첨 (+${pts}P)`
            : `일일 출석 룰렛 (+${pts}P)`;

        const ledgerRef = userRef.collection("ledger").doc();
        t.set(ledgerRef, {
          id: ledgerRef.id,
          uid,
          type: ledgerType,
          amount: pts,
          balanceAfter: newPoints,
          description: description || defaultDesc,
          createdAt: admin.firestore.FieldValue.serverTimestamp(),
        });
        logger.info(`🎡 [룰렛 동기화] UID ${uid} (${ledgerType}) → +${pts}P (총: ${newPoints}P)`);
        return {
          success: true,
          currentPoints: newPoints,
          isAdSpin: isAdSpinFlag,
          watchedAd: watchedAdFlag,
          pointsAwarded: pts,
        };
      }

      if (action === "sync_ad_bonus") {
        const pts = Math.max(1, Math.min(50, Number(points) || 8));
        const newPoints = (uData.currentPoints || 0) + pts;
        t.update(userRef, {
          currentPoints: newPoints,
          updatedAt: admin.firestore.FieldValue.serverTimestamp(),
        });
        const ledgerRef = userRef.collection("ledger").doc();
        t.set(ledgerRef, {
          id: ledgerRef.id,
          uid,
          type: "AD_BONUS",
          amount: pts,
          balanceAfter: newPoints,
          description: description || `선택형 보너스 광고 (+${pts}P)`,
          createdAt: admin.firestore.FieldValue.serverTimestamp(),
        });
        return { success: true, currentPoints: newPoints, pointsAdded: pts };
      }

      if (action === "sync_exchange") {
        const cost = Math.max(1, Math.min(500000, Number(amount) || 0));
        const newPoints = Math.max(0, (uData.currentPoints || 0) - cost);
        t.update(userRef, {
          currentPoints: newPoints,
          updatedAt: admin.firestore.FieldValue.serverTimestamp(),
        });
        const ledgerRef = userRef.collection("ledger").doc();
        t.set(ledgerRef, {
          id: ledgerRef.id,
          uid,
          type: "EXCHANGE",
          amount: -cost,
          balanceAfter: newPoints,
          description: description || `상품권 교환 (-${cost}P)`,
          createdAt: admin.firestore.FieldValue.serverTimestamp(),
        });
        return { success: true, currentPoints: newPoints, pointsAdded: pts };
      }

      if (action === "add_points") {
        const pts = Math.max(1, Math.min(100000, Number(amount) || 0));
        const newPoints = (uData.currentPoints || 0) + pts;
        t.update(userRef, {
          currentPoints: newPoints,
          updatedAt: admin.firestore.FieldValue.serverTimestamp(),
        });
        const ledgerRef = userRef.collection("ledger").doc();
        t.set(ledgerRef, {
          id: ledgerRef.id,
          uid,
          type: "DEMO_POINTS",
          amount: pts,
          balanceAfter: newPoints,
          description: `[데모] 포인트 지급 (+${pts}P)`,
          createdAt: admin.firestore.FieldValue.serverTimestamp(),
        });
        return { success: true, currentPoints: newPoints, pointsAdded: pts };
      }

      if (action === "complete_missions") {
        const targetPeriod = period === "weekly" ? "weekly" : "daily";
        const cycleKey = targetPeriod === "daily" ? dailyKey : weeklyKey;
        const mRef = targetPeriod === "daily" ? dailyRef : weeklyRef;
        const mSnap = targetPeriod === "daily" ? dSnap : wSnap;
        const mData = mSnap && mSnap.exists
          ? mSnap.data()
          : {
              cycleKey,
              missions: targetPeriod === "daily" ? initDailyMissionsData() : initWeeklyMissionsData(),
            };
        const missions = mData.missions || (targetPeriod === "daily" ? initDailyMissionsData() : initWeeklyMissionsData());

        for (const key of Object.keys(missions)) {
          missions[key].progress = missions[key].target;
          missions[key].completed = true;
          missions[key].claimed = false; // 데모 재테스트 시에도 수령 가능하도록 초기화
        }

        t.set(
          mRef,
          {
            cycleKey,
            missions,
            ...(targetPeriod === "daily" ? { allCleared: true } : {}),
            updatedAt: admin.firestore.FieldValue.serverTimestamp(),
          },
          { merge: true }
        );
        logger.info(`🧪 [데모 미션 전체 완료] UID ${uid} (${targetPeriod})`);
        return { success: true, period: targetPeriod };
      }

      if (action === "complete_casual_verification") {
        if (uData.ownershipVerified) {
          return { success: true, currentPoints: uData.currentPoints || 0 };
        }
        const newPoints = (uData.currentPoints || 0) + 30;
        t.update(userRef, {
          ownershipVerified: true,
          verifiedAt: admin.firestore.FieldValue.serverTimestamp(),
          currentPoints: newPoints,
          updatedAt: admin.firestore.FieldValue.serverTimestamp(),
        });
        const ledgerRef = userRef.collection("ledger").doc();
        t.set(ledgerRef, {
          id: ledgerRef.id,
          uid,
          type: "SIGNUP_BONUS",
          amount: 30,
          balanceAfter: newPoints,
          description: "본인 계정 인증 완료 (가입 축하 +30P)",
          createdAt: admin.firestore.FieldValue.serverTimestamp(),
        });
        return { success: true, currentPoints: newPoints, pointsAdded: pts };
      }

      if (action === "sync_inventory_purge") {
        const invMeta = buildInventoryMetaUpdates();
        const nextBoxes = Array.isArray(invMeta.normalBoxExpiries)
          ? invMeta.normalBoxExpiries.length
          : Math.max(0, Math.min(100, Number(request.data?.currentBoxes) || 0));
        const nextGolden = Array.isArray(invMeta.goldenBoxExpiries)
          ? invMeta.goldenBoxExpiries.length
          : Math.max(0, Math.min(30, Number(request.data?.currentGoldenBoxes) || 0));

        t.update(userRef, {
          currentBoxes: nextBoxes,
          currentGoldenBoxes: nextGolden,
          normalBoxExpiries: Array.isArray(invMeta.normalBoxExpiries)
            ? invMeta.normalBoxExpiries
            : [],
          goldenBoxExpiries: Array.isArray(invMeta.goldenBoxExpiries)
            ? invMeta.goldenBoxExpiries
            : [],
          updatedAt: admin.firestore.FieldValue.serverTimestamp(),
        });
        logger.info(
          `🧹 [상자 소멸 서버 동기화] UID ${uid} → 보급상자 ${nextBoxes}개, 열쇠 ${nextGolden}개`
        );
        return {
          success: true,
          currentBoxes: nextBoxes,
          currentGoldenBoxes: nextGolden,
        };
      }

      if (action === "ensure_min_inventory") {
        const targetBoxes = Math.max(uData.currentBoxes || 0, Math.min(100, Number(minBoxes) || 0));
        const targetGolden = Math.max(uData.currentGoldenBoxes || 0, Math.min(30, Number(minGoldenBoxes) || 0));
        const invUpdates = buildInventoryMetaUpdates();
        if (
          targetBoxes !== (uData.currentBoxes || 0) ||
          targetGolden !== (uData.currentGoldenBoxes || 0) ||
          Object.keys(invUpdates).length > 0
        ) {
          t.update(userRef, {
            currentBoxes: targetBoxes,
            currentGoldenBoxes: targetGolden,
            ...invUpdates,
            updatedAt: admin.firestore.FieldValue.serverTimestamp(),
          });
        }
        return {
          success: true,
          currentBoxes: targetBoxes,
          currentGoldenBoxes: targetGolden,
        };
      }

      if (action === "reset_all_progress") {
        const todayKey = getDailyPeriodKey(now);
        const resetUserFields = {
          todayPlayCycleKey: todayKey,
          todayPlayMinutes: 0,
          claimedPlaySteps: [],
          dailyExtraPlayMinutes: 0,
          dailyExtraPlayMinutesCycleKey: todayKey,
          dailyExtraBoxCap: 0,
          dailyExtraBoxCapCycleKey: todayKey,
          todayBoxesEarned: 0,
          dailyAdRouletteUsed: 0,
          dailyAdRouletteCycleKey: todayKey,
          dailyQuizPlayed: 0,
          dailyQuizAdUnlocked: 0,
          dailyQuizCycleKey: todayKey,
          attendanceStreak: 0,
          updatedAt: admin.firestore.FieldValue.serverTimestamp(),
        };
        if (uSnap.exists) {
          t.update(userRef, {
            ...resetUserFields,
            "dailyStats.boxesFromSurvival": 0,
            "dailyStats.boxesFromMissions": 0,
            lastAttendanceIso: admin.firestore.FieldValue.delete(),
          });
        } else {
          t.set(
            userRef,
            {
              ...uData,
              ...resetUserFields,
              dailyStats: { boxesFromSurvival: 0, boxesFromMissions: 0 },
            },
            { merge: true }
          );
        }
        t.set(dailyRef, {
          cycleKey: dailyKey,
          missions: initDailyMissionsData(),
          allCleared: false,
          updatedAt: admin.firestore.FieldValue.serverTimestamp(),
        });
        t.set(weeklyRef, {
          cycleKey: weeklyKey,
          missions: initWeeklyMissionsData(),
          playedDates: [],
          dailyClearDates: [],
          updatedAt: admin.firestore.FieldValue.serverTimestamp(),
        });
        logger.info(
          `🔄 [데모 전체 진행도 초기화] UID ${uid} (미션·시간구간·룰렛·퀴즈 리셋, 포인트·상자 유지)`
        );
        return {
          success: true,
          dailyKey,
          weeklyKey,
          currentPoints: uData.currentPoints || 0,
          currentBoxes: uData.currentBoxes || 0,
          currentGoldenBoxes: uData.currentGoldenBoxes || 0,
        };
      }

      throw new HttpsError("invalid-argument", `알 수 없는 action: ${action}`);
    });

    if (action === "sync_box_opened") {
      recordDailyEconomyMetric({
        uid,
        boxesOpened: 1,
        pointsAwarded: txResult?.points || 0,
      }).catch(() => {});
    } else if (action === "sync_playtime_reward" && !txResult?.alreadyClaimed) {
      recordDailyEconomyMetric({
        uid,
        boxesOpened: 1,
        pointsAwarded: txResult?.points || 0,
      }).catch(() => {});
    } else if (action === "sync_golden_box_opened") {
      recordDailyEconomyMetric({
        uid,
        goldenBoxesOpened: 1,
        pointsAwarded: txResult?.points || 0,
        rewardedAdsCompleted: 1,
      }).catch(() => {});
    } else if (action === "sync_roulette_reward") {
      recordDailyEconomyMetric({
        uid,
        pointsAwarded: txResult?.pointsAwarded || 0,
        rewardedAdsCompleted:
            txResult?.isAdSpin || txResult?.watchedAd ? 1 : 0,
      }).catch(() => {});
    } else if (
      (action === "expand_daily_playtime_cap" ||
        action === "expand_daily_box_cap") &&
      !txResult?.alreadyExpanded
    ) {
      recordDailyEconomyMetric({
        uid,
        rewardedAdsCompleted: 1,
      }).catch(() => {});
    } else if (action === "claim_match_golden_ad") {
      recordDailyEconomyMetric({
        uid,
        rewardedAdsCompleted: 1,
      }).catch(() => {});
    } else if (
      action === "sync_batch_box_opened" ||
      action === "sync_batch_playtime_reward"
    ) {
      recordDailyEconomyMetric({
        uid,
        pointsAwarded: txResult?.points || 0,
        rewardedAdsCompleted: txResult?.alreadyClaimed ? 0 : 1,
      }).catch(() => {});
    } else if (action === "sync_quiz_reward" && !txResult?.alreadyClaimed) {
      recordDailyEconomyMetric({
        uid,
        pointsAwarded: txResult?.points || 0,
      }).catch(() => {});
    } else if (action === "unlock_extra_quiz" && !txResult?.alreadyUnlocked) {
      recordDailyEconomyMetric({
        uid,
        rewardedAdsCompleted: 1,
      }).catch(() => {});
    } else if (action === "sync_ad_bonus") {
      recordDailyEconomyMetric({
        uid,
        pointsAwarded: txResult?.pointsAdded || 8,
        rewardedAdsCompleted: 1,
      }).catch(() => {});
    }

    return txResult;
  }
);

/**
 * [매치 기록 수동 상자 수령]
 * - 매치 기록 화면에서 +n 배지를 클릭할 때 상자를 지급하고 24시간 유효기간을 부여
 * - 일일 상자 한도(기본 20개 + 광고 확장 시 +5개 = 25개, 매일 06:00 KST 초기화) 검증
 * - 수령 시 5% 확률로 '영상 광고 보고 황금상자 받기' 찬스(goldenAdOffered) 발생
 */
exports.claimMatchReward = onCall(
  {
    cors: true,
    region: "us-central1",
    memory: "256MiB",
    timeoutSeconds: 30,
  },
  async () => {
    return {
      success: false,
      code: "DEPRECATED_USE_PLAYTIME_GAUGE",
      message: "매치 보상 방식이 홈 화면 누적 플레이시간 게이지로 개편되었습니다.",
    };
  }
);

/**
 * P2-12: 회원 탈퇴 (스토어 필수 정책) Callable Cloud Function
 * - 유저 Firestore 문서 및 서브컬렉션(ledger, daily_missions) 영구 삭제
 * - user_missions/{uid} 삭제
 * - Firebase Auth 계정 삭제
 */
exports.deleteAccount = onCall(
  {
    region: "us-central1",
    cors: true,
  },
  async (request) => {
    const uid = request.auth?.uid;
    if (!uid) {
      throw new HttpsError("unauthenticated", "인증되지 않은 유저입니다.");
    }
    logger.info(`[deleteAccount] 유저 탈퇴 처리 시작: ${uid}`);

    try {
      // 1. 유저 서브컬렉션(ledger, daily_missions, weekly_missions, matches) 문서 삭제
      const subcollections = ["ledger", "daily_missions", "weekly_missions", "matches"];
      for (const sub of subcollections) {
        const snap = await db.collection("users").doc(uid).collection(sub).get();
        if (!snap.empty) {
          const batch = db.batch();
          snap.docs.forEach((doc) => batch.delete(doc.ref));
          await batch.commit();
        }
      }

      // 2. user_missions/{uid} 컬렉션 삭제
      const dailySnap = await db.collection("user_missions").doc(uid).collection("daily").get();
      const weeklySnap = await db.collection("user_missions").doc(uid).collection("weekly").get();
      if (!dailySnap.empty || !weeklySnap.empty) {
        const batchMissions = db.batch();
        dailySnap.docs.forEach((doc) => batchMissions.delete(doc.ref));
        weeklySnap.docs.forEach((doc) => batchMissions.delete(doc.ref));
        batchMissions.delete(db.collection("user_missions").doc(uid));
        await batchMissions.commit();
      }

      // 3. users/{uid} 메인 문서 삭제
      await db.collection("users").doc(uid).delete();

      // 4. Firebase Auth 유저 삭제
      try {
        await admin.auth().deleteUser(uid);
      } catch (authErr) {
        logger.warn(`[deleteAccount] Auth 유저 삭제 경고 (${uid}):`, authErr.message);
      }

      logger.info(`[deleteAccount] 유저 탈퇴 처리 완료: ${uid}`);
      return { success: true, message: "회원 탈퇴 및 모든 데이터가 안전하게 삭제되었습니다." };
    } catch (err) {
      logger.error(`[deleteAccount] 탈퇴 처리 실패 (${uid}):`, err);
      throw new HttpsError("internal", "회원 탈퇴 처리 중 오류가 발생했습니다: " + err.message);
    }
  }
);

/**
 * 전화번호 기반 계정(아이디) 찾기
 */
exports.findUsernameByPhone = onCall(
  {
    region: "us-central1",
    cors: true,
  },
  async (request) => {
    const { phoneNumber } = request.data || {};
    if (!phoneNumber) {
      throw new HttpsError("invalid-argument", "전화번호를 입력해주세요.");
    }
    const cleanPhone = String(phoneNumber).replace(/[^0-9]/g, "");
    const snapshot = await db.collection("users").where("phoneClean", "==", cleanPhone).limit(1).get();
    if (snapshot.empty) {
      // 010 번호 포맷 등 변형 시도
      const snapshot2 = await db.collection("users").where("phone", "==", phoneNumber).limit(1).get();
      if (snapshot2.empty) {
        throw new HttpsError("not-found", "해당 전화번호로 가입된 계정을 찾을 수 없습니다.");
      }
      const data = snapshot2.docs[0].data();
      return { username: data.username || data.name || "등록된 아이디 없음" };
    }
    const data = snapshot.docs[0].data();
    return { username: data.username || data.name || "등록된 아이디 없음" };
  }
);

/**
 * 전화번호 인증 후 비밀번호 재설정
 */
exports.resetPasswordByPhone = onCall(
  {
    region: "us-central1",
    cors: true,
  },
  async (request) => {
    const { username, phoneNumber, newPassword } = request.data || {};
    if (!username || !phoneNumber || !newPassword) {
      throw new HttpsError("invalid-argument", "아이디, 전화번호, 새 비밀번호를 모두 입력해주세요.");
    }
    if (String(newPassword).length < 6) {
      throw new HttpsError("invalid-argument", "비밀번호는 최소 6자 이상이어야 합니다.");
    }

    const cleanPhone = String(phoneNumber).replace(/[^0-9]/g, "");
    const cleanUser = String(username).trim().toLowerCase();

    // 사용자 조회
    const usersSnap = await db.collection("users")
      .where("usernameLower", "==", cleanUser)
      .limit(1)
      .get();

    if (usersSnap.empty) {
      throw new HttpsError("not-found", "해당 아이디의 사용자를 찾을 수 없습니다.");
    }

    const userDoc = usersSnap.docs[0];
    const userData = userDoc.data();
    const storedPhone = String(userData.phoneClean || userData.phone || "").replace(/[^0-9]/g, "");

    if (storedPhone !== cleanPhone) {
      throw new HttpsError("permission-denied", "등록된 전화번호와 일치하지 않습니다.");
    }

    // Firebase Auth 비밀번호 갱신
    try {
      await admin.auth().updateUser(userDoc.id, {
        password: String(newPassword),
      });
      await userDoc.ref.update({
        updatedAt: admin.firestore.FieldValue.serverTimestamp(),
      });
      return { success: true, message: "비밀번호가 성공적으로 변경되었습니다." };
    } catch (e) {
      logger.error("[resetPasswordByPhone] 에러:", e);
      throw new HttpsError("internal", "비밀번호 변경에 실패했습니다: " + e.message);
    }
  }
);

// ══════════════════════════════════════════════════════════════════
// P1-13: 운영자 어드민 최소판 (유저 조회, 포인트 수동 조정, 제재)
// ══════════════════════════════════════════════════════════════════

/**
 * 제재된 계정의 보상 수령/개봉 요청 차단 헬퍼
 */
function assertNotBanned(userData) {
  if (userData && userData.isBanned === true) {
    const reason = userData.banReason ? ` (사유: ${userData.banReason})` : "";
    throw new HttpsError(
      "permission-denied",
      `제재된 계정입니다. 보상 수령 및 상자 개봉이 제한됩니다.${reason}`
    );
  }
}

/**
 * 운영자 권한 검증 헬퍼
 * - Firebase Custom Claim `admin === true`
 * - 또는 Firestore `users/{uid}.role === "admin"`
 * - 또는 환경변수 `ADMIN_UIDS` (쉼표 구분 UID 목록)
 */
async function verifyAdmin(request) {
  const uid = request.auth?.uid;
  if (!uid) {
    throw new HttpsError("unauthenticated", "로그인이 필요합니다.");
  }

  if (request.auth?.token?.admin === true) {
    return uid;
  }

  const envUids = String(process.env.ADMIN_UIDS || "")
    .split(",")
    .map((s) => s.trim())
    .filter(Boolean);
  if (envUids.includes(uid)) {
    return uid;
  }

  const callerSnap = await db.collection("users").doc(uid).get();
  if (callerSnap.exists && callerSnap.data()?.role === "admin") {
    return uid;
  }

  throw new HttpsError(
    "permission-denied",
    "운영자 권한이 필요합니다. (Firestore users/{uid}.role = 'admin' 설정 필요)"
  );
}

/**
 * [P1-13] 운영자 유저 조회
 * - UID, PUBG 닉네임, 아이디(usernameLower), 전화번호(phoneClean) 순으로 조회
 * - 유저 요약 정보 + 최근 원장(ledger) 10건 반환
 */
exports.adminLookupUser = onCall(
  {
    cors: true,
    region: "us-central1",
    memory: "256MiB",
    timeoutSeconds: 30,
  },
  async (request) => {
    await verifyAdmin(request);

    const rawQuery = String(request.data?.query || "").trim();
    if (!rawQuery) {
      throw new HttpsError("invalid-argument", "조회할 UID, PUBG 닉네임, 아이디 또는 전화번호를 입력해주세요.");
    }

    let targetDoc = null;

    // 1. UID 직접 조회
    const byId = await db.collection("users").doc(rawQuery).get();
    if (byId.exists) {
      targetDoc = byId;
    }

    // 2. PUBG 닉네임 조회
    if (!targetDoc) {
      const byPubg = await db
        .collection("users")
        .where("pubgName", "==", rawQuery)
        .limit(1)
        .get();
      if (!byPubg.empty) targetDoc = byPubg.docs[0];
    }

    // 3. 아이디(usernameLower) 조회
    if (!targetDoc) {
      const byUser = await db
        .collection("users")
        .where("usernameLower", "==", rawQuery.toLowerCase())
        .limit(1)
        .get();
      if (!byUser.empty) targetDoc = byUser.docs[0];
    }

    // 4. 전화번호(phoneClean) 조회
    if (!targetDoc) {
      const digits = rawQuery.replace(/[^0-9]/g, "");
      if (digits.length >= 8) {
        const byPhone = await db
          .collection("users")
          .where("phoneClean", "==", digits)
          .limit(1)
          .get();
        if (!byPhone.empty) targetDoc = byPhone.docs[0];
      }
    }

    if (!targetDoc) {
      return { success: true, found: false, message: "일치하는 유저를 찾을 수 없습니다." };
    }

    const d = targetDoc.data() || {};
    const targetUid = targetDoc.id;

    // 최근 원장 10건 조회
    let ledger = [];
    try {
      const ledgerSnap = await db
        .collection("users")
        .doc(targetUid)
        .collection("ledger")
        .orderBy("createdAt", "desc")
        .limit(10)
        .get();
      ledger = ledgerSnap.docs.map((doc) => {
        const ld = doc.data() || {};
        const tsMs = toEpochMs(ld.createdAt);
        return {
          id: doc.id,
          type: String(ld.type || "UNKNOWN"),
          amount: Number(ld.amount || 0),
          balanceAfter: Number(ld.balanceAfter || 0),
          description: String(ld.description || ""),
          adminUid: ld.adminUid || null,
          createdAt: tsMs ? new Date(tsMs).toISOString() : null,
        };
      });
    } catch (e) {
      logger.warn(`[adminLookupUser] 원장 조회 경고 (${targetUid}):`, e.message);
    }

    const rs = d.revenueStats && typeof d.revenueStats === "object" ? d.revenueStats : {};
    let popupAdsShown = Number(rs.popupAdsShown || 0);
    let rewardedAdsCompleted = Number(rs.rewardedAdsCompleted || 0);
    let bannerAdsShown = Number(rs.bannerAdsShown || 0);
    let totalPointsAwarded = Number(rs.totalPointsAwarded || 0);
    let estimatedAdRevenueKrw = Number(rs.estimatedAdRevenueKrw || 0);

    // 기존 유저(누적 revenueStats 도입 이전 활동분) 보완 집계
    if (estimatedAdRevenueKrw === 0 && totalPointsAwarded === 0) {
      try {
        const evSnap = await db
          .collection("analytics_events")
          .where("uid", "==", targetUid)
          .limit(300)
          .get();
        for (const evDoc of evSnap.docs) {
          const ev = evDoc.data() || {};
          const name = String(ev.eventName || "");
          const p = ev.params && typeof ev.params === "object" ? ev.params : {};
          if (name === "popup_ad_shown") {
            popupAdsShown++;
          } else if (name === "rewarded_ad_completed") {
            rewardedAdsCompleted++;
            totalPointsAwarded += Number(p.reward_points || 0);
          } else if (name === "banner_ad_shown") {
            bannerAdsShown++;
          } else if (name === "box_opened" || name === "golden_box_opened") {
            totalPointsAwarded += Number(p.points || 0);
          }
        }
        estimatedAdRevenueKrw =
          popupAdsShown * EST_POPUP_AD_REVENUE_KRW +
          rewardedAdsCompleted * EST_REWARDED_AD_REVENUE_KRW +
          bannerAdsShown * EST_BANNER_AD_REVENUE_KRW;
      } catch (e) {
        logger.warn(`[adminLookupUser] 수익 보완 집계 경고 (${targetUid}):`, e.message);
      }
      if (totalPointsAwarded < Number(d.currentPoints || 0)) {
        totalPointsAwarded = Number(d.currentPoints || 0);
      }
    }

    const roundedRevKrw = Math.round(estimatedAdRevenueKrw);
    const roundedPts = Math.round(totalPointsAwarded);
    const netMarginKrw = roundedRevKrw - roundedPts;

    const bannedAtMs = toEpochMs(d.bannedAt);
    return {
      success: true,
      found: true,
      user: {
        uid: targetUid,
        username: d.username || null,
        pubgName: d.pubgName || null,
        pubgPlatform: d.pubgPlatform || "steam",
        phone: d.phone || null,
        role: d.role || "user",
        currentPoints: Number(d.currentPoints || 0),
        currentBoxes: Number(d.currentBoxes || 0),
        currentGoldenBoxes: Number(d.currentGoldenBoxes || 0),
        ownershipVerified: Boolean(d.ownershipVerified),
        isBanned: Boolean(d.isBanned),
        banReason: d.banReason || null,
        bannedAt: bannedAtMs ? new Date(bannedAtMs).toISOString() : null,
        isFlaggedAbuse: Boolean(d.isFlaggedAbuse),
        abuseScore: Number(d.abuseScore || 0),
        abuseFlags: Array.isArray(d.abuseFlags) ? d.abuseFlags : [],
        estimatedAdRevenueKrw: roundedRevKrw,
        totalPointsAwarded: roundedPts,
        netMarginKrw,
        popupAdsShown,
        rewardedAdsCompleted,
        bannerAdsShown,
      },
      ledger,
    };
  }
);

/**
 * [P1-13] 운영자 포인트 수동 조정 (지급 / 차감 + 원장 감사 로그 기록)
 */
exports.adminAdjustPoints = onCall(
  {
    cors: true,
    region: "us-central1",
    memory: "256MiB",
    timeoutSeconds: 30,
  },
  async (request) => {
    const adminUid = await verifyAdmin(request);

    const targetUid = String(request.data?.targetUid || "").trim();
    const delta = Math.trunc(Number(request.data?.delta || 0));
    const reason = String(request.data?.reason || "").trim();

    if (!targetUid) {
      throw new HttpsError("invalid-argument", "대상 유저 UID가 필요합니다.");
    }
    if (!Number.isFinite(delta) || delta === 0 || Math.abs(delta) > 1000000) {
      throw new HttpsError("invalid-argument", "조정 포인트는 0이 아닌 -1,000,000 ~ +1,000,000 범위여야 합니다.");
    }
    if (reason.length < 2 || reason.length > 200) {
      throw new HttpsError("invalid-argument", "조정 사유를 2~200자로 입력해주세요.");
    }

    const targetRef = db.collection("users").doc(targetUid);
    const ledgerRef = targetRef.collection("ledger").doc();

    return await db.runTransaction(async (t) => {
      const snap = await t.get(targetRef);
      if (!snap.exists) {
        throw new HttpsError("not-found", "대상 유저를 찾을 수 없습니다.");
      }

      const d = snap.data() || {};
      const previousPoints = Number(d.currentPoints || 0);
      const newPoints = Math.max(0, previousPoints + delta);
      const actualDelta = newPoints - previousPoints;

      t.update(targetRef, {
        currentPoints: newPoints,
        updatedAt: admin.firestore.FieldValue.serverTimestamp(),
      });

      t.set(ledgerRef, {
        id: ledgerRef.id,
        uid: targetUid,
        type: "ADMIN_ADJUST",
        amount: actualDelta,
        balanceAfter: newPoints,
        description: `[운영자 조정] ${reason}`,
        adminUid,
        createdAt: admin.firestore.FieldValue.serverTimestamp(),
      });

      logger.info(`[adminAdjustPoints] admin=${adminUid} target=${targetUid} delta=${actualDelta} reason=${reason}`);
      return {
        success: true,
        targetUid,
        previousPoints,
        newPoints,
        delta: actualDelta,
      };
    });
  }
);

/**
 * [P1-13] 운영자 유저 제재 / 제재 해제 + 원장 감사 로그 기록
 */
exports.adminSetUserBan = onCall(
  {
    cors: true,
    region: "us-central1",
    memory: "256MiB",
    timeoutSeconds: 30,
  },
  async (request) => {
    const adminUid = await verifyAdmin(request);

    const targetUid = String(request.data?.targetUid || "").trim();
    const isBanned = Boolean(request.data?.isBanned);
    const reason = String(request.data?.reason || "").trim();

    if (!targetUid) {
      throw new HttpsError("invalid-argument", "대상 유저 UID가 필요합니다.");
    }
    if (targetUid === adminUid && isBanned) {
      throw new HttpsError("failed-precondition", "본인 운영자 계정은 제재할 수 없습니다.");
    }
    if (isBanned && (reason.length < 2 || reason.length > 200)) {
      throw new HttpsError("invalid-argument", "제재 사유를 2~200자로 입력해주세요.");
    }

    const targetRef = db.collection("users").doc(targetUid);
    const ledgerRef = targetRef.collection("ledger").doc();

    return await db.runTransaction(async (t) => {
      const snap = await t.get(targetRef);
      if (!snap.exists) {
        throw new HttpsError("not-found", "대상 유저를 찾을 수 없습니다.");
      }

      const d = snap.data() || {};
      const currentPoints = Number(d.currentPoints || 0);
      const resolvedReason = isBanned ? reason : null;

      t.update(targetRef, {
        isBanned,
        banReason: resolvedReason,
        bannedAt: isBanned ? admin.firestore.FieldValue.serverTimestamp() : null,
        bannedBy: isBanned ? adminUid : null,
        updatedAt: admin.firestore.FieldValue.serverTimestamp(),
      });

      t.set(ledgerRef, {
        id: ledgerRef.id,
        uid: targetUid,
        type: isBanned ? "ADMIN_BAN" : "ADMIN_UNBAN",
        amount: 0,
        balanceAfter: currentPoints,
        description: isBanned
          ? `[운영자 제재] ${reason}`
          : `[운영자 제재 해제] ${reason || "해제 처리"}`,
        adminUid,
        createdAt: admin.firestore.FieldValue.serverTimestamp(),
      });

      logger.info(`[adminSetUserBan] admin=${adminUid} target=${targetUid} isBanned=${isBanned}`);
      return {
        success: true,
        targetUid,
        isBanned,
        banReason: resolvedReason,
      };
    });
  }
);

// ══════════════════════════════════════════════════════════════════
// P2-07: 이벤트 로깅 & 일별 이코노미 지표 집계 (지급액 vs 광고수익)
// ══════════════════════════════════════════════════════════════════

const EST_POPUP_AD_REVENUE_KRW = 8; // 전면 팝업 광고 1회 노출 추정 수익 (원)
const EST_REWARDED_AD_REVENUE_KRW = 18; // 보상형 동영상 1회 완료 추정 수익 (원)
const EST_BANNER_AD_REVENUE_KRW = 0.5; // 배너 광고 1회 실제 노출(onAdImpression) 추정 수익 (원, eCPM ₩500 기준)

const ALLOWED_ANALYTICS_EVENTS = new Set([
  "session_start",
  "box_earned",
  "box_opened",
  "golden_box_opened",
  "popup_ad_shown",
  "rewarded_ad_shown",
  "rewarded_ad_completed",
  "banner_ad_impression",
  "retention_ping",
]);

/**
 * KST 기준 YYYY-MM-DD 날짜 키 반환
 */
function getKstDateKey(date = new Date()) {
  const kstMs = date.getTime() + 9 * 60 * 60 * 1000;
  return new Date(kstMs).toISOString().slice(0, 10);
}

/**
 * 일별 이코노미 지표(`analytics_daily/{YYYY-MM-DD}`) 원자적 누적
 */
async function recordDailyEconomyMetric({
  uid = null,
  boxesEarned = 0,
  boxesOpened = 0,
  goldenBoxesOpened = 0,
  pointsAwarded = 0,
  popupAdsShown = 0,
  rewardedAdsCompleted = 0,
  bannerAdsShown = 0,
  sessions = 0,
} = {}) {
  const dateKey = getKstDateKey();
  const docRef = db.collection("analytics_daily").doc(dateKey);
  const estRevDelta =
    popupAdsShown * EST_POPUP_AD_REVENUE_KRW +
    rewardedAdsCompleted * EST_REWARDED_AD_REVENUE_KRW +
    bannerAdsShown * EST_BANNER_AD_REVENUE_KRW;

  const updates = {
    dateKey,
    updatedAt: admin.firestore.FieldValue.serverTimestamp(),
  };
  if (boxesEarned > 0) {
    updates.boxesEarned = admin.firestore.FieldValue.increment(boxesEarned);
  }
  if (boxesOpened > 0) {
    updates.boxesOpened = admin.firestore.FieldValue.increment(boxesOpened);
  }
  if (goldenBoxesOpened > 0) {
    updates.goldenBoxesOpened = admin.firestore.FieldValue.increment(goldenBoxesOpened);
  }
  if (pointsAwarded > 0) {
    updates.pointsAwarded = admin.firestore.FieldValue.increment(pointsAwarded);
  }
  if (popupAdsShown > 0) {
    updates.popupAdsShown = admin.firestore.FieldValue.increment(popupAdsShown);
  }
  if (rewardedAdsCompleted > 0) {
    updates.rewardedAdsCompleted = admin.firestore.FieldValue.increment(rewardedAdsCompleted);
  }
  if (bannerAdsShown > 0) {
    updates.bannerAdsShown = admin.firestore.FieldValue.increment(bannerAdsShown);
  }
  if (estRevDelta > 0) {
    updates.estimatedAdRevenueKrw = admin.firestore.FieldValue.increment(estRevDelta);
  }
  if (sessions > 0) {
    updates.sessions = admin.firestore.FieldValue.increment(sessions);
  }
  if (uid) {
    updates.activeUids = admin.firestore.FieldValue.arrayUnion(uid);
  }

  await docRef.set(updates, { merge: true });

  // 유저별 누적 추정 광고수익·지급액 통계도 users/{uid}.revenueStats에 실시간 누적
  if (
    uid &&
    (pointsAwarded > 0 ||
      popupAdsShown > 0 ||
      rewardedAdsCompleted > 0 ||
      bannerAdsShown > 0 ||
      estRevDelta > 0)
  ) {
    const userRevUpdates = {};
    if (pointsAwarded > 0) {
      userRevUpdates["revenueStats.totalPointsAwarded"] =
        admin.firestore.FieldValue.increment(pointsAwarded);
    }
    if (popupAdsShown > 0) {
      userRevUpdates["revenueStats.popupAdsShown"] =
        admin.firestore.FieldValue.increment(popupAdsShown);
    }
    if (rewardedAdsCompleted > 0) {
      userRevUpdates["revenueStats.rewardedAdsCompleted"] =
        admin.firestore.FieldValue.increment(rewardedAdsCompleted);
    }
    if (bannerAdsShown > 0) {
      userRevUpdates["revenueStats.bannerAdsShown"] =
        admin.firestore.FieldValue.increment(bannerAdsShown);
    }
    if (estRevDelta > 0) {
      userRevUpdates["revenueStats.estimatedAdRevenueKrw"] =
        admin.firestore.FieldValue.increment(estRevDelta);
    }
    await db
      .collection("users")
      .doc(uid)
      .update(userRevUpdates)
      .catch(() => {});
  }
}

/**
 * [P2-07] 서버 내부에서 analytics_events 원본 이벤트 1건 기록 (NaN/Infinity 방어 포함)
 */
async function recordAnalyticsEvent(uid, eventName, rawParams = {}) {
  if (!uid || !ALLOWED_ANALYTICS_EVENTS.has(eventName)) return;
  const safeParams = {};
  if (rawParams && typeof rawParams === "object") {
    for (const [k, v] of Object.entries(rawParams).slice(0, 12)) {
      if (typeof v === "string") {
        safeParams[String(k).slice(0, 40)] = v.slice(0, 120);
      } else if (typeof v === "number" && Number.isFinite(v)) {
        safeParams[String(k).slice(0, 40)] = v;
      } else if (typeof v === "boolean") {
        safeParams[String(k).slice(0, 40)] = v;
      }
    }
  }
  const dateKey = getKstDateKey();
  await db.collection("analytics_events").add({
    uid,
    eventName,
    params: safeParams,
    dateKey,
    createdAt: admin.firestore.FieldValue.serverTimestamp(),
  });
}

/**
 * [P2-07] 클라이언트 이벤트 로깅 (세션/리텐션/광고 노출·완료/상자 이벤트)
 */
exports.logAnalyticsEvent = onCall(
  {
    cors: true,
    region: "us-central1",
    memory: "256MiB",
    timeoutSeconds: 15,
  },
  async (request) => {
    const uid = request.auth?.uid;
    if (!uid) {
      throw new HttpsError("unauthenticated", "로그인이 필요합니다.");
    }

    const eventName = String(request.data?.eventName || "").trim();
    if (!ALLOWED_ANALYTICS_EVENTS.has(eventName)) {
      throw new HttpsError("invalid-argument", "허용되지 않은 이벤트 이름입니다.");
    }

    const rawParams =
      request.data?.params && typeof request.data.params === "object"
        ? request.data.params
        : {};
    await recordAnalyticsEvent(uid, eventName, rawParams);

    // rewarded_ad_completed는 서버 보상 함수(claimAdBonus/openGoldenBox/syncDemoState)에서
    // 1회 정확히 집계하므로 여기서는 중복 증가시키지 않음
    const dateKey = getKstDateKey();
    if (eventName === "session_start" || eventName === "retention_ping") {
      await recordDailyEconomyMetric({ uid, sessions: 1 });
    } else if (eventName === "popup_ad_shown") {
      await recordDailyEconomyMetric({ uid, popupAdsShown: 1 });
    } else if (eventName === "banner_ad_impression") {
      await recordDailyEconomyMetric({ uid, bannerAdsShown: 1 });
    }

    return { success: true, dateKey, eventName };
  }
);

/**
 * [P2-07] 운영자용 최근 N일 이코노미·리텐션 요약 조회
 */
exports.adminGetEconomySummary = onCall(
  {
    cors: true,
    region: "us-central1",
    memory: "256MiB",
    timeoutSeconds: 30,
  },
  async (request) => {
    await verifyAdmin(request);

    const days = Math.min(30, Math.max(1, Number(request.data?.days) || 7));
    const now = new Date();
    const dateKeys = [];
    for (let i = days - 1; i >= 0; i--) {
      dateKeys.push(getKstDateKey(new Date(now.getTime() - i * 86400000)));
    }

    const refs = dateKeys.map((k) => db.collection("analytics_daily").doc(k));
    const snaps = await db.getAll(...refs);

    let totalBoxesEarned = 0;
    let totalBoxesOpened = 0;
    let totalGoldenBoxesOpened = 0;
    let totalPointsAwarded = 0;
    let totalPopupAdsShown = 0;
    let totalRewardedAdsCompleted = 0;
    let totalBannerAdsShown = 0;
    let totalEstimatedAdRevenueKrw = 0;
    const uniqueUids = new Set();

    const daily = snaps.map((snap, idx) => {
      const dateKey = dateKeys[idx];
      const d = snap.exists ? snap.data() || {} : {};
      const boxesEarned = Number(d.boxesEarned || 0);
      const boxesOpened = Number(d.boxesOpened || 0);
      const goldenBoxesOpened = Number(d.goldenBoxesOpened || 0);
      const pointsAwarded = Number(d.pointsAwarded || 0);
      const popupAdsShown = Number(d.popupAdsShown || 0);
      const rewardedAdsCompleted = Number(d.rewardedAdsCompleted || 0);
      const bannerAdsShown = Number(d.bannerAdsShown || 0);
      const estimatedAdRevenueKrw = Number(
        d.estimatedAdRevenueKrw ||
          popupAdsShown * EST_POPUP_AD_REVENUE_KRW +
            rewardedAdsCompleted * EST_REWARDED_AD_REVENUE_KRW +
            bannerAdsShown * EST_BANNER_AD_REVENUE_KRW
      );
      const activeList = Array.isArray(d.activeUids) ? d.activeUids : [];
      activeList.forEach((u) => uniqueUids.add(u));

      totalBoxesEarned += boxesEarned;
      totalBoxesOpened += boxesOpened;
      totalGoldenBoxesOpened += goldenBoxesOpened;
      totalPointsAwarded += pointsAwarded;
      totalPopupAdsShown += popupAdsShown;
      totalRewardedAdsCompleted += rewardedAdsCompleted;
      totalBannerAdsShown += bannerAdsShown;
      totalEstimatedAdRevenueKrw += estimatedAdRevenueKrw;

      return {
        dateKey,
        dau: activeList.length,
        boxesEarned,
        boxesOpened,
        goldenBoxesOpened,
        pointsAwarded,
        popupAdsShown,
        rewardedAdsCompleted,
        bannerAdsShown,
        estimatedAdRevenueKrw: Math.round(estimatedAdRevenueKrw),
      };
    });

    const roundedTotalEstimatedAdRevenueKrw = Math.round(totalEstimatedAdRevenueKrw);
    const activeUsers = uniqueUids.size;
    const payoutPerUser =
      activeUsers > 0 ? Number((totalPointsAwarded / activeUsers).toFixed(1)) : 0;
    const adRevenuePerUser =
      activeUsers > 0
        ? Number((roundedTotalEstimatedAdRevenueKrw / activeUsers).toFixed(1))
        : 0;
    const payoutRatioPct =
      roundedTotalEstimatedAdRevenueKrw > 0
        ? Number(((totalPointsAwarded / roundedTotalEstimatedAdRevenueKrw) * 100).toFixed(1))
        : 0;

    return {
      success: true,
      days,
      totals: {
        activeUsers,
        boxesEarned: totalBoxesEarned,
        boxesOpened: totalBoxesOpened,
        goldenBoxesOpened: totalGoldenBoxesOpened,
        pointsAwarded: totalPointsAwarded,
        popupAdsShown: totalPopupAdsShown,
        rewardedAdsCompleted: totalRewardedAdsCompleted,
        bannerAdsShown: totalBannerAdsShown,
        estimatedAdRevenueKrw: roundedTotalEstimatedAdRevenueKrw,
        payoutPerUser,
        adRevenuePerUser,
        payoutRatioPct,
      },
      daily,
    };
  }
);

/**
 * [P2-09] 운영자용 어뷰징 의심 계정 목록 조회
 */
exports.adminListFlaggedUsers = onCall(
  {
    cors: true,
    region: "us-central1",
    memory: "256MiB",
    timeoutSeconds: 30,
  },
  async (request) => {
    await verifyAdmin(request);

    const limit = Math.min(30, Math.max(1, Number(request.data?.limit) || 15));
    const snap = await db
      .collection("users")
      .where("isFlaggedAbuse", "==", true)
      .limit(limit)
      .get();

    const users = snap.docs
      .map((doc) => {
        const d = doc.data() || {};
        return {
          uid: doc.id,
          username: d.username || null,
          pubgName: d.pubgName || null,
          pubgPlatform: d.pubgPlatform || "steam",
          currentPoints: Number(d.currentPoints || 0),
          currentBoxes: Number(d.currentBoxes || 0),
          currentGoldenBoxes: Number(d.currentGoldenBoxes || 0),
          ownershipVerified: Boolean(d.ownershipVerified),
          isBanned: Boolean(d.isBanned),
          banReason: d.banReason || null,
          isFlaggedAbuse: true,
          abuseScore: Number(d.abuseScore || 0),
          abuseFlags: Array.isArray(d.abuseFlags) ? d.abuseFlags : [],
        };
      })
      .sort((a, b) => b.abuseScore - a.abuseScore);

    return { success: true, users };
  }
);

// ══════════════════════════════════════════════════════════════════
// P2-08: 클라이언트 오류/크래시 수집 & 운영자 FCM 오류 알림
// ══════════════════════════════════════════════════════════════════

/**
 * [P2-08] 클라이언트 치명/비치명 오류 보고 저장 + 치명 오류 시 운영자 FCM 알림
 */
exports.reportClientError = onCall(
  {
    cors: true,
    region: "us-central1",
    memory: "256MiB",
    timeoutSeconds: 20,
  },
  async (request) => {
    const uid = request.auth?.uid;
    if (!uid) {
      throw new HttpsError("unauthenticated", "로그인이 필요합니다.");
    }

    const message = String(request.data?.message || "").trim().slice(0, 500);
    if (!message) {
      throw new HttpsError("invalid-argument", "오류 메시지가 필요합니다.");
    }

    const stackTrace = String(request.data?.stackTrace || "").slice(0, 3000);
    const platform = String(request.data?.platform || "unknown").slice(0, 32);
    const appVersion = String(request.data?.appVersion || "unknown").slice(0, 32);
    const context = String(request.data?.context || "").slice(0, 120);
    const fatal = Boolean(request.data?.fatal);

    const docRef = await db.collection("error_reports").add({
      uid,
      message,
      stackTrace,
      platform,
      appVersion,
      context,
      fatal,
      resolved: false,
      createdAt: admin.firestore.FieldValue.serverTimestamp(),
    });

    logger.error(
      `[P2-08 ClientError] id=${docRef.id} fatal=${fatal} platform=${platform} uid=${uid} msg=${message}`
    );

    // 치명 오류인 경우 운영자 계정(role == "admin")에 FCM 오류 알림 전송
    if (fatal) {
      try {
        const adminsSnap = await db
          .collection("users")
          .where("role", "==", "admin")
          .limit(5)
          .get();
        await Promise.all(
          adminsSnap.docs.map(async (adminDoc) => {
            const token = adminDoc.data()?.fcmToken;
            if (!token) return;
            await sendPushSafe(adminDoc.ref, token, {
              title: "PlayCash 치명 오류 알림",
              body: `[${platform}] ${message.slice(0, 100)}`,
              data: {
                type: "CLIENT_FATAL_ERROR",
                reportId: docRef.id,
                platform,
              },
            });
          })
        );
      } catch (alertErr) {
        logger.warn("[reportClientError] 운영자 알림 전송 경고:", alertErr.message);
      }
    }

    return { success: true, reportId: docRef.id };
  }
);

/**
 * [P2-08] 운영자용 최근 오류/크래시 리포트 조회
 */
exports.adminListErrorReports = onCall(
  {
    cors: true,
    region: "us-central1",
    memory: "256MiB",
    timeoutSeconds: 30,
  },
  async (request) => {
    await verifyAdmin(request);

    const limit = Math.min(30, Math.max(1, Number(request.data?.limit) || 15));
    const orderedSnap = await db
      .collection("error_reports")
      .orderBy("createdAt", "desc")
      .limit(limit)
      .get();

    const docMap = new Map();
    for (const doc of orderedSnap.docs) {
      docMap.set(doc.id, doc);
    }

    // 수동 추가 등 createdAt 필드가 없는 문서도 누락되지 않도록 보완 조회
    if (docMap.size < limit) {
      const fallbackSnap = await db
        .collection("error_reports")
        .limit(limit)
        .get();
      for (const doc of fallbackSnap.docs) {
        if (!docMap.has(doc.id)) {
          docMap.set(doc.id, doc);
        }
      }
    }

    const reports = Array.from(docMap.values())
      .map((doc) => {
        const d = doc.data() || {};
        const tsMs = toEpochMs(d.createdAt) || doc.createTime?.toMillis() || 0;
        return {
          id: doc.id,
          uid: d.uid || "",
          message: String(d.message || "(메시지 없음)"),
          platform: String(d.platform || "unknown"),
          appVersion: String(d.appVersion || ""),
          context: String(d.context || ""),
          fatal: Boolean(d.fatal),
          resolved: Boolean(d.resolved),
          createdAt: tsMs ? new Date(tsMs).toISOString() : null,
          _tsMs: tsMs,
        };
      })
      .sort((a, b) => b._tsMs - a._tsMs)
      .slice(0, limit)
      .map(({ _tsMs, ...rest }) => rest);

    return { success: true, reports };
  }
);

// ═══════════════════════════════════════════════════════════════════════
// PUBG 공식 패치노트 자동 수집 (6시간 주기) + 캐시 조회 API
// - 1순위: pubg.com/ko/news?category=patch_notes (공식 한국어)
// - 2순위: Steam ISteamNews API (appid=578080) 자동 폴백
// ═══════════════════════════════════════════════════════════════════════
const PATCH_NOTES_CACHE_DOC = "app_cache/pubg_patch_notes";
const PATCH_NOTES_TTL_MS = 6 * 60 * 60 * 1000; // 6시간

function parsePubgDateToIso(raw) {
  if (!raw) return new Date().toISOString();
  const s = String(raw).trim();
  // "2026-11-30 11:24:48" (UTC) → ISO
  if (/^\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}$/.test(s)) {
    const d = new Date(s.replace(" ", "T") + "Z");
    if (!Number.isNaN(d.getTime())) return d.toISOString();
  }
  const d = new Date(s);
  return Number.isNaN(d.getTime()) ? new Date().toISOString() : d.toISOString();
}

async function fetchPubgPatchNotesFromOfficial() {
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), 12000);
  try {
    const res = await fetch("https://pubg.com/ko/news?category=patch_notes", {
      headers: {
        "User-Agent":
          "Mozilla/5.0 (compatible; PlayCashBot/1.0; +https://playcash-app.web.app)",
        "Accept-Language": "ko-KR,ko;q=0.9",
      },
      signal: controller.signal,
    });
    if (!res.ok) {
      throw new Error(`pubg.com HTTP ${res.status}`);
    }
    const html = await res.text();
    const m = html.match(/<script>window\.__NUXT__=([\s\S]*?)<\/script>/);
    if (!m) {
      throw new Error("window.__NUXT__ payload not found");
    }
    const expr = `(${m[1].replace(/;\s*$/, "")})`;
    const nuxt = vm.runInNewContext(expr, Object.create(null), {
      timeout: 1200,
    });
    const fetchObj = nuxt && typeof nuxt.fetch === "object" ? nuxt.fetch : {};
    const newsKey = Object.keys(fetchObj).find(
      (k) => fetchObj[k] && fetchObj[k].news && Array.isArray(fetchObj[k].news.posts)
    );
    const posts = newsKey ? fetchObj[newsKey].news.posts : [];
    const items = posts
      .filter((p) => p && p.postId && p.title)
      .slice(0, 12)
      .map((p) => {
        const imgObj =
          Array.isArray(p.images) && p.images.length > 0 ? p.images[0] : null;
        const thumb = imgObj?.thumbUrl || imgObj?.imageUrl || "";
        return {
          id: `pubg_${p.postId}`,
          postId: Number(p.postId),
          title: String(p.title).trim(),
          summary: String(p.summary || "").trim(),
          url: `https://pubg.com/ko/news/${p.postId}`,
          thumbnailUrl: String(thumb),
          publishedAt: parsePubgDateToIso(p.displayStartTime || p.createdAt),
          source: "pubg_official_ko",
        };
      });

    if (items.length === 0) {
      throw new Error("pubg.com returned 0 patch notes");
    }
    return { items, source: "pubg_official_ko" };
  } finally {
    clearTimeout(timer);
  }
}

async function fetchPubgPatchNotesFromSteam() {
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), 10000);
  try {
    const url = `${STEAM_BASE_URL}/ISteamNews/GetNewsForApp/v2/?appid=${PUBG_APP_ID}&count=20&maxlength=260&feeds=steam_community_announcements&format=json`;
    const res = await fetch(url, { signal: controller.signal });
    if (!res.ok) {
      throw new Error(`Steam News HTTP ${res.status}`);
    }
    const json = await res.json();
    const rawList = json?.appnews?.newsitems || [];
    const patchFiltered = rawList.filter((it) => {
      const t = String(it.title || "").toLowerCase();
      return (
        t.includes("patch notes") ||
        t.includes("update ") ||
        t.includes("패치") ||
        t.includes("업데이트")
      );
    });
    const chosen = (patchFiltered.length >= 3 ? patchFiltered : rawList).slice(
      0,
      12
    );
    const items = chosen.map((it) => {
      const cleanSummary = String(it.contents || "")
        .replace(/\[[^\]]+\]/g, " ")
        .replace(/<[^>]+>/g, " ")
        .replace(/\s+/g, " ")
        .trim();
      return {
        id: `steam_${it.gid}`,
        postId: 0,
        title: String(it.title || "").trim(),
        summary: cleanSummary.slice(0, 180),
        url: String(it.url || `https://store.steampowered.com/news/app/${PUBG_APP_ID}`),
        thumbnailUrl: "",
        publishedAt: new Date((Number(it.date) || 0) * 1000).toISOString(),
        source: "steam_news",
      };
    });
    return { items, source: "steam_news" };
  } finally {
    clearTimeout(timer);
  }
}

async function syncPubgPatchNotesCore({ force = false } = {}) {
  const cacheRef = db.doc(PATCH_NOTES_CACHE_DOC);
  const snap = await cacheRef.get();
  const cached = snap.exists ? snap.data() || {} : null;
  const cachedItems = Array.isArray(cached?.items) ? cached.items : [];
  const updatedMs = toEpochMs(cached?.updatedAt);
  const isFresh =
    cachedItems.length > 0 && Date.now() - updatedMs < PATCH_NOTES_TTL_MS;

  if (!force && isFresh) {
    return {
      items: cachedItems,
      source: cached.source || "pubg_official_ko",
      updatedAt: new Date(updatedMs).toISOString(),
      fromCache: true,
    };
  }

  let fetched;
  try {
    fetched = await fetchPubgPatchNotesFromOfficial();
  } catch (err) {
    logger.warn(
      `⚠️ [패치노트] pubg.com 한국 공식 파싱 실패 → Steam News 폴백: ${err.message}`
    );
    try {
      fetched = await fetchPubgPatchNotesFromSteam();
    } catch (steamErr) {
      logger.error(`❌ [패치노트] Steam News 폴백도 실패: ${steamErr.message}`);
      if (cachedItems.length > 0) {
        return {
          items: cachedItems,
          source: cached.source || "cache",
          updatedAt: updatedMs ? new Date(updatedMs).toISOString() : null,
          fromCache: true,
        };
      }
      return { items: [], source: "none", updatedAt: null, fromCache: false };
    }
  }

  const nowIso = new Date().toISOString();
  await cacheRef.set(
    {
      items: fetched.items,
      source: fetched.source,
      latestId: fetched.items[0]?.id || "",
      updatedAt: admin.firestore.FieldValue.serverTimestamp(),
      updatedAtIso: nowIso,
    },
    { merge: true }
  );

  logger.info(
    `📰 [패치노트 동기화 완료] source=${fetched.source}, count=${fetched.items.length}, latest="${fetched.items[0]?.title || ""}"`
  );
  return {
    items: fetched.items,
    source: fetched.source,
    updatedAt: nowIso,
    fromCache: false,
  };
}

exports.syncPubgPatchNotesWorker = onSchedule(
  {
    schedule: "every 6 hours",
    timeZone: "Asia/Seoul",
    region: "us-central1",
    memory: "256MiB",
    maxInstances: 1,
  },
  async () => {
    await syncPubgPatchNotesCore({ force: true });
  }
);

exports.getPubgPatchNotes = onCall(
  { region: "us-central1", memory: "256MiB", maxInstances: 3 },
  async (request) => {
    const force = Boolean(request.data?.forceRefresh);
    const result = await syncPubgPatchNotesCore({ force });
    return {
      success: true,
      items: result.items,
      source: result.source,
      updatedAt: result.updatedAt,
      fromCache: result.fromCache,
    };
  }
);

// ═══════════════════════════════════════════════════════════════════════
// P3-04 · P3-05: 상품권 교환 (포인트 홀드 · 수동 검수 · PIN 발급 / 반려 환불)
// ═══════════════════════════════════════════════════════════════════════
const GIFT_CARD_CATALOG = {
  "cul-5k": { id: "cul-5k", brand: "문화상품권", faceValue: 5000, pricePoints: 5000 },
  "cul-10k": { id: "cul-10k", brand: "문화상품권", faceValue: 10000, pricePoints: 9900 },
  "cul-50k": { id: "cul-50k", brand: "문화상품권", faceValue: 50000, pricePoints: 49000 },
  "gp-5k": { id: "gp-5k", brand: "구글플레이 기프트코드", faceValue: 5000, pricePoints: 5000 },
  "gp-10k": { id: "gp-10k", brand: "구글플레이 기프트코드", faceValue: 10000, pricePoints: 9900 },
  "cvs-3k": { id: "cvs-3k", brand: "편의점 모바일상품권", faceValue: 3000, pricePoints: 3000 },
};

function generateBetaGiftPin() {
  const chars = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789";
  const seg = () =>
    Array.from({ length: 4 }, () => chars[Math.floor(Math.random() * chars.length)]).join("");
  return `PLAY-${seg()}-${seg()}-${seg()}`;
}

function serializeRedemptionDoc(doc) {
  const d = doc.data() || {};
  const createdMs = toEpochMs(d.createdAt) || doc.createTime?.toMillis() || Date.now();
  const reviewedMs = toEpochMs(d.reviewedAt) || null;
  return {
    id: doc.id,
    uid: String(d.uid || ""),
    cardId: String(d.cardId || ""),
    brand: String(d.brand || "상품권"),
    faceValue: Number(d.faceValue || 0),
    pricePoints: Number(d.pricePoints || 0),
    title: String(d.title || `${d.brand || "상품권"} ${d.faceValue || 0}원`),
    status: String(d.status || "PENDING"), // PENDING | ISSUED | REJECTED
    pin: d.pin ? String(d.pin) : null,
    rejectReason: d.rejectReason ? String(d.rejectReason) : null,
    pubgName: d.pubgName ? String(d.pubgName) : null,
    username: d.username ? String(d.username) : null,
    phone: d.phone ? String(d.phone) : null,
    ownershipVerified: Boolean(d.ownershipVerified),
    isFlaggedAbuse: Boolean(d.isFlaggedAbuse),
    abuseScore: Number(d.abuseScore || 0),
    abuseFlags: Array.isArray(d.abuseFlags) ? d.abuseFlags.map(String) : [],
    reviewedBy: d.reviewedBy ? String(d.reviewedBy) : null,
    createdAt: new Date(createdMs).toISOString(),
    reviewedAt: reviewedMs ? new Date(reviewedMs).toISOString() : null,
    _createdMs: createdMs,
  };
}

/**
 * P3-04: 상품권 교환 신청 (원자적 포인트 홀드 + redemptions/{orderId} 생성)
 */
exports.requestRedemption = onCall(
  { cors: true, region: "us-central1", memory: "256MiB", timeoutSeconds: 30 },
  async (request) => {
    if (!request.auth) {
      throw new HttpsError("unauthenticated", "로그인이 필요합니다.");
    }
    const uid = request.auth.uid;
    const cardId = String(request.data?.cardId || "").trim();
    const card = GIFT_CARD_CATALOG[cardId];
    if (!card) {
      throw new HttpsError("invalid-argument", "유효하지 않은 상품권입니다.");
    }

    const title = `${card.brand} ${card.faceValue.toLocaleString("ko-KR")}원`;
    const userRef = db.collection("users").doc(uid);
    const redemptionRef = db.collection("redemptions").doc();

    const result = await db.runTransaction(async (t) => {
      const uSnap = await t.get(userRef);
      if (!uSnap.exists) {
        throw new HttpsError("not-found", "유저 정보를 찾을 수 없습니다.");
      }
      const uData = uSnap.data() || {};
      assertNotBanned(uData);

      const curPts = Number(uData.currentPoints || 0);
      if (curPts < card.pricePoints) {
        throw new HttpsError(
          "failed-precondition",
          `보유 포인트가 부족합니다. (필요 ${card.pricePoints}P / 보유 ${curPts}P)`
        );
      }

      const newPoints = curPts - card.pricePoints;
      const nowIso = new Date().toISOString();
      const orderPayload = {
        id: redemptionRef.id,
        uid,
        cardId: card.id,
        brand: card.brand,
        faceValue: card.faceValue,
        pricePoints: card.pricePoints,
        title,
        status: "PENDING",
        pin: null,
        rejectReason: null,
        pubgName: uData.pubgName || null,
        username: uData.username || null,
        phone: uData.phone || uData.phoneNumber || null,
        ownershipVerified: Boolean(uData.ownershipVerified),
        isFlaggedAbuse: Boolean(uData.isFlaggedAbuse),
        abuseScore: Number(uData.abuseScore || 0),
        abuseFlags: Array.isArray(uData.abuseFlags) ? uData.abuseFlags : [],
        reviewedBy: null,
        reviewedAt: null,
        createdAt: admin.firestore.FieldValue.serverTimestamp(),
        updatedAt: admin.firestore.FieldValue.serverTimestamp(),
      };

      t.update(userRef, {
        currentPoints: newPoints,
        updatedAt: admin.firestore.FieldValue.serverTimestamp(),
      });
      t.set(redemptionRef, orderPayload);

      const ledgerRef = userRef.collection("ledger").doc();
      t.set(ledgerRef, {
        id: ledgerRef.id,
        uid,
        type: "EXCHANGE_HOLD",
        orderId: redemptionRef.id,
        amount: -card.pricePoints,
        balanceAfter: newPoints,
        description: `${title} 교환 신청 (포인트 홀드 -${card.pricePoints}P)`,
        createdAt: admin.firestore.FieldValue.serverTimestamp(),
      });

      return {
        newPoints,
        order: {
          ...orderPayload,
          createdAt: nowIso,
          reviewedAt: null,
        },
      };
    });

    logger.info(
      `🎁 [상품권 교환 신청] UID ${uid} orderId=${redemptionRef.id} ${title} (-${card.pricePoints}P, 잔액 ${result.newPoints}P)`
    );
    return {
      success: true,
      order: result.order,
      newPoints: result.newPoints,
    };
  }
);

/**
 * P3-04: 내 상품권 교환 내역 조회 (최신순 최대 30건)
 */
exports.getUserRedemptions = onCall(
  { cors: true, region: "us-central1", memory: "256MiB", timeoutSeconds: 30 },
  async (request) => {
    if (!request.auth) {
      throw new HttpsError("unauthenticated", "로그인이 필요합니다.");
    }
    const uid = request.auth.uid;
    const snap = await db
      .collection("redemptions")
      .where("uid", "==", uid)
      .limit(40)
      .get();

    const orders = snap.docs
      .map(serializeRedemptionDoc)
      .sort((a, b) => b._createdMs - a._createdMs)
      .slice(0, 30)
      .map(({ _createdMs, ...rest }) => rest);

    return { success: true, orders };
  }
);

/**
 * P3-05: 어드민 상품권 교환 신청 목록 조회 (의심 계정 플래그 포함)
 */
exports.adminListRedemptions = onCall(
  { cors: true, region: "us-central1", memory: "256MiB", timeoutSeconds: 30 },
  async (request) => {
    await verifyAdmin(request);
    const statusFilter = String(request.data?.status || "PENDING").toUpperCase();
    const limit = Math.max(1, Math.min(100, Number(request.data?.limit) || 50));

    let snap;
    if (
      statusFilter === "PENDING" ||
      statusFilter === "ISSUED" ||
      statusFilter === "REJECTED"
    ) {
      snap = await db
        .collection("redemptions")
        .where("status", "==", statusFilter)
        .limit(limit)
        .get();
    } else {
      snap = await db.collection("redemptions").limit(limit).get();
    }

    const items = snap.docs
      .map(serializeRedemptionDoc)
      .sort((a, b) => b._createdMs - a._createdMs)
      .map(({ _createdMs, ...rest }) => rest);

    const pendingSnap =
      statusFilter === "PENDING"
        ? snap
        : await db
            .collection("redemptions")
            .where("status", "==", "PENDING")
            .limit(100)
            .get();

    return {
      success: true,
      redemptions: items,
      pendingCount: pendingSnap.size,
    };
  }
);

/**
 * P3-05: 어드민 상품권 교환 단건 승인(PIN 발급) / 반려(포인트 환불) / 일괄 승인
 */
exports.adminReviewRedemption = onCall(
  { cors: true, region: "us-central1", memory: "256MiB", timeoutSeconds: 30 },
  async (request) => {
    const adminUid = await verifyAdmin(request);
    const decision = String(request.data?.decision || "").toUpperCase();
    if (decision !== "APPROVE" && decision !== "REJECT") {
      throw new HttpsError("invalid-argument", "decision은 APPROVE 또는 REJECT여야 합니다.");
    }

    const rawIds = Array.isArray(request.data?.orderIds)
      ? request.data.orderIds.map((x) => String(x || "").trim()).filter(Boolean)
      : [];
    const singleId = String(request.data?.orderId || "").trim();
    const targetIds = rawIds.length > 0 ? rawIds.slice(0, 30) : singleId ? [singleId] : [];
    if (targetIds.length === 0) {
      throw new HttpsError("invalid-argument", "처리할 orderId가 필요합니다.");
    }
    if (decision === "REJECT" && targetIds.length > 1) {
      throw new HttpsError("invalid-argument", "반려는 단건으로만 처리할 수 있습니다.");
    }

    const customPin = String(request.data?.pin || "").trim();
    const rejectReason =
      String(request.data?.reason || "").trim() || "운영 검수 기준 미충족";

    const processed = [];
    const skipped = [];

    for (const orderId of targetIds) {
      const orderRef = db.collection("redemptions").doc(orderId);
      let pushPayload = null;

      try {
        const txOut = await db.runTransaction(async (t) => {
          const oSnap = await t.get(orderRef);
          if (!oSnap.exists) {
            return { skippedReason: "not-found" };
          }
          const oData = oSnap.data() || {};
          if (oData.status !== "PENDING") {
            return { skippedReason: `already-${oData.status}` };
          }

          const userRef = db.collection("users").doc(String(oData.uid || ""));
          const uSnap = await t.get(userRef);
          const uData = uSnap.exists ? uSnap.data() || {} : {};

          if (decision === "APPROVE") {
            const issuedPin =
              targetIds.length === 1 && customPin.length >= 4
                ? customPin
                : generateBetaGiftPin();
            t.update(orderRef, {
              status: "ISSUED",
              pin: issuedPin,
              reviewedBy: adminUid,
              reviewedAt: admin.firestore.FieldValue.serverTimestamp(),
              updatedAt: admin.firestore.FieldValue.serverTimestamp(),
            });
            return {
              orderId,
              status: "ISSUED",
              pin: issuedPin,
              uid: oData.uid,
              fcmToken: uData.fcmToken || null,
              title: oData.title || "상품권",
            };
          } else {
            const refundPts = Math.max(0, Number(oData.pricePoints || 0));
            const newPoints = Number(uData.currentPoints || 0) + refundPts;
            if (uSnap.exists && refundPts > 0) {
              t.update(userRef, {
                currentPoints: newPoints,
                updatedAt: admin.firestore.FieldValue.serverTimestamp(),
              });
              const ledgerRef = userRef.collection("ledger").doc();
              t.set(ledgerRef, {
                id: ledgerRef.id,
                uid: oData.uid,
                type: "EXCHANGE_REFUND",
                orderId,
                amount: refundPts,
                balanceAfter: newPoints,
                adminUid,
                description: `${oData.title || "상품권"} 교환 반려 환불 (${rejectReason})`,
                createdAt: admin.firestore.FieldValue.serverTimestamp(),
              });
            }
            t.update(orderRef, {
              status: "REJECTED",
              rejectReason,
              reviewedBy: adminUid,
              reviewedAt: admin.firestore.FieldValue.serverTimestamp(),
              updatedAt: admin.firestore.FieldValue.serverTimestamp(),
            });
            return {
              orderId,
              status: "REJECTED",
              refundedPoints: refundPts,
              newPoints,
              uid: oData.uid,
              fcmToken: uData.fcmToken || null,
              title: oData.title || "상품권",
            };
          }
        });

        if (txOut.skippedReason) {
          skipped.push({ orderId, reason: txOut.skippedReason });
        } else {
          processed.push({
            orderId: txOut.orderId,
            status: txOut.status,
            pin: txOut.pin || null,
            refundedPoints: txOut.refundedPoints || 0,
          });
          if (txOut.fcmToken) {
            pushPayload = {
              userRef: db.collection("users").doc(String(txOut.uid)),
              token: txOut.fcmToken,
              title:
                txOut.status === "ISSUED"
                  ? "상품권 PIN이 발급되었어요!"
                  : "상품권 교환 반려 및 포인트 환불",
              body:
                txOut.status === "ISSUED"
                  ? `${txOut.title} 발급 완료! 스토어 > 교환 내역에서 PIN을 확인하세요.`
                  : `${txOut.title} 교환이 반려되어 ${txOut.refundedPoints}P가 환불되었습니다. (${rejectReason})`,
            };
          }
        }
      } catch (err) {
        skipped.push({ orderId, reason: err.message || "error" });
      }

      if (pushPayload) {
        await sendPushSafe(pushPayload.userRef, pushPayload.token, {
          title: pushPayload.title,
          body: pushPayload.body,
          data: { type: "redemption_review", orderId },
        });
      }
    }

    logger.info(
      `🛡️ [어드민 교환 검수] admin=${adminUid} decision=${decision} processed=${processed.length} skipped=${skipped.length}`
    );
    return {
      success: true,
      decision,
      processed,
      skipped,
    };
  }
);
