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

admin.initializeApp();
const db = admin.firestore();

const STEAM_BASE_URL = "https://api.steampowered.com";
const PUBG_APP_ID = 578080;

function getPubgBaseUrl(platform) {
  const shard = platform === "kakao" ? "kakao" : "steam";
  return `https://api.pubg.com/shards/${shard}`;
}

/**
 * P1-11: 안전한 FCM 푸시 발송 (유효하지 않은 토큰이면 user 문서에서 정리)
 */
async function sendPushSafe(userRef, token, { title, body, data = {} }) {
  if (!token) return;
  try {
    await admin.messaging().send({
      token,
      notification: { title, body },
      data,
      android: {
        priority: "high",
        notification: { channelId: "playcash_rewards" },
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

      // 4. 각 플레이어별 신규 매치 확인
      for (const p of players) {
        const user = activeUsers.find(
          (u) =>
            (u.pubgPlatform || "steam") === p._shard &&
            u.pubgName.toLowerCase() === p.attributes.name.toLowerCase()
        );
        if (!user) continue;

        const matchIds = (p.relationships?.matches?.data || []).map((m) => m.id);
        const latestMatchId = matchIds[0];
        if (!latestMatchId) continue;

        // 중복 처리 방지: matches 컬렉션에 이미 존재하는지 확인 (멱등성 보장)
        const matchDocRef = db.collection("matches").doc(`${user.uid}_${latestMatchId}`);
        const matchDoc = await matchDocRef.get();
        if (matchDoc.exists) {
          continue; // 이미 처리된 매치
        }

        // 5. 신규 매치 상세 조회
        logger.info(`신규 매치 감지 [${p._shard}]: ${user.pubgName} (${latestMatchId})`);
        const detailKey = getNextPubgKey(pubgKeys);
        const matchDetailUrl = `${getPubgBaseUrl(p._shard)}/matches/${latestMatchId}`;
        const matchDetail = await fetchJson(matchDetailUrl, {
          headers: {
            Authorization: `Bearer ${detailKey}`,
            Accept: "application/vnd.api+json",
          },
        });

        const attrs = matchDetail?.data?.attributes || {};
        const gameMode = (attrs.gameMode || "normal").toLowerCase();
        const matchType = (attrs.matchType || "").toLowerCase();
        const isCasual = gameMode.includes("casual") || matchType.includes("airoyale");

        const participant = (matchDetail?.included || []).find(
          (item) =>
            item.type === "participant" && item.attributes?.stats?.playerId === p.id
        );

        const stats = participant?.attributes?.stats || {};
        const timeSurvivedSec = stats.timeSurvived || 0;
        const timeSurvivedMin = Math.floor(timeSurvivedSec / 60);

        logger.info(`전적 파싱: ${user.pubgName} - 생존 ${timeSurvivedMin}분 (${timeSurvivedSec}초), 모드: ${gameMode}`);

        // 6. DB 트랜잭션: 본인 인증 승격, 상자 지급 및 P1-08 미션 자동 판정
        const now = new Date();
        const dailyKey = getDailyPeriodKey(now);
        const weeklyKey = getWeeklyPeriodKey(now);

        const userRef = db.collection("users").doc(user.uid);
        const dailyRef = userRef.collection("daily_missions").doc(dailyKey);
        const weeklyRef = userRef.collection("weekly_missions").doc(weeklyKey);

        const txResult = await db.runTransaction(async (t) => {
          const [userSnap, dailySnap, weeklySnap] = await Promise.all([
            t.get(userRef),
            t.get(dailyRef),
            t.get(weeklyRef),
          ]);
          if (!userSnap.exists) return null;

          const userData = userSnap.data();
          let verifiedPromoted = false;
          let boxesToGrant = 0;

          // 캐주얼 모드 5분 인증 확인
          if (!userData.ownershipVerified && userData.casualVerificationStartedAt) {
            const startMs = userData.casualVerificationStartedAt.toMillis ? userData.casualVerificationStartedAt.toMillis() : new Date(userData.casualVerificationStartedAt).getTime();
            const elapsed = Date.now() - startMs;
            if (elapsed <= 30 * 60 * 1000 && isCasual && timeSurvivedMin >= 5) {
              verifiedPromoted = true;
              t.update(userRef, {
                ownershipVerified: true,
                verifiedAt: admin.firestore.FieldValue.serverTimestamp(),
                currentPoints: admin.firestore.FieldValue.increment(30),
              });
              logger.info(`🎉 [본인인증 완료] ${user.pubgName} 계정 승격 완료 (+30P)`);
            }
          }

          // 일반 상자 계산 (생존 5분당 1개, 일일 20개 한도 내)
          const isVerified = userData.ownershipVerified || verifiedPromoted;
          if (isVerified && timeSurvivedMin >= 5) {
            const currentToday = userData.dailyStats?.boxesFromSurvival || 0;
            const remainingCap = Math.max(0, 20 - currentToday);
            boxesToGrant = Math.min(Math.floor(timeSurvivedMin / 5), remainingCap);

            if (boxesToGrant > 0) {
              t.update(userRef, {
                currentBoxes: admin.firestore.FieldValue.increment(boxesToGrant),
                "dailyStats.boxesFromSurvival": admin.firestore.FieldValue.increment(boxesToGrant),
              });
              logger.info(`🎁 [상자 지급] ${user.pubgName} 상자 +${boxesToGrant}개 지급 완료`);
            }
          }

          // P1-08: 일일 / 주간 미션 진행도 계산
          const kills = stats.kills || 0;
          const damage = Math.round(stats.damageDealt || 0);
          const winPlace = stats.winPlace || 99;

          let dailyData = dailySnap.exists ? dailySnap.data() : { cycleKey: dailyKey, missions: initDailyMissionsData(), allCleared: false };
          let weeklyData = weeklySnap.exists ? weeklySnap.data() : { cycleKey: weeklyKey, missions: initWeeklyMissionsData(), playedDates: [], dailyClearDates: [] };

          const dm = dailyData.missions || initDailyMissionsData();
          function addDaily(id, amt) {
            if (!dm[id]) return;
            dm[id].progress = Math.min(dm[id].target, (dm[id].progress || 0) + amt);
            if (dm[id].progress >= dm[id].target) {
              dm[id].completed = true;
            }
          }

          addDaily("first_match", 1);
          addDaily("survive_60m", timeSurvivedMin);
          addDaily("survive_120m", timeSurvivedMin);
          addDaily("kills_5", kills);
          addDaily("kills_12", kills);
          addDaily("damage_1500", damage);
          if (winPlace <= 10) addDaily("top10_3", 1);
          if (winPlace === 1) addDaily("win_1", 1);

          const allClearedNow = Object.keys(DAILY_MISSION_CONFIG).every((id) => dm[id] && dm[id].completed);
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

          const playedDates = Array.isArray(weeklyData.playedDates) ? [...weeklyData.playedDates] : [];
          if (!playedDates.includes(dailyKey)) {
            playedDates.push(dailyKey);
            weeklyData.playedDates = playedDates;
            addWeekly("w_play_days_5", 1);
          }

          const dailyClearDates = Array.isArray(weeklyData.dailyClearDates) ? [...weeklyData.dailyClearDates] : [];
          if (allClearedNow && !dailyClearDates.includes(dailyKey)) {
            dailyClearDates.push(dailyKey);
            weeklyData.dailyClearDates = dailyClearDates;
            addWeekly("w_daily_clear_3", 1);
          }

          addWeekly("w_survive_600m", timeSurvivedMin);
          addWeekly("w_kills_50", kills);
          addWeekly("w_damage_10000", damage);
          if (winPlace <= 10) addWeekly("w_top10_15", 1);
          if (winPlace === 1) addWeekly("w_win_3", 1);

          weeklyData.missions = wm;
          dailyData.updatedAt = admin.firestore.FieldValue.serverTimestamp();
          weeklyData.updatedAt = admin.firestore.FieldValue.serverTimestamp();

          // 매치 기록 저장 (멱등성 보장)
          t.set(matchDocRef, {
            uid: user.uid,
            matchId: latestMatchId,
            pubgPlatform: p._shard,
            pubgName: user.pubgName,
            gameMode,
            timeSurvivedSec,
            timeSurvivedMin,
            kills,
            damage,
            winPlace,
            boxesGranted: boxesToGrant,
            verifiedPromoted,
            processedAt: admin.firestore.FieldValue.serverTimestamp(),
          });

          // 미션 문서 저장
          t.set(dailyRef, dailyData, { merge: true });
          t.set(weeklyRef, weeklyData, { merge: true });

          return {
            verifiedPromoted,
            boxesToGrant,
            fcmToken: userData.fcmToken || null,
          };
        });

        // 7. P1-11: FCM 푸시 알림 발송 (트랜잭션 커밋 이후)
        if (txResult && txResult.fcmToken) {
          if (txResult.verifiedPromoted) {
            await sendPushSafe(userRef, txResult.fcmToken, {
              title: "본인 계정 인증 완료!",
              body: "캐주얼 5분 인증이 완료되어 가입 축하 +30P가 지급되었습니다.",
              data: { type: "VERIFIED_PROMOTED", matchId: latestMatchId },
            });
          }
          if (txResult.boxesToGrant > 0) {
            await sendPushSafe(userRef, txResult.fcmToken, {
              title: "생존 보상 상자 도착!",
              body: `${timeSurvivedMin}분 생존 매치로 상자 +${txResult.boxesToGrant}개를 받았어요.`,
              data: {
                type: "MATCH_REWARD",
                matchId: latestMatchId,
                boxes: String(txResult.boxesToGrant),
              },
            });
          }
        }
      }
    } catch (err) {
      logger.error("동기화 워커 에러:", err.message, err.stack);
    }
  }
);

// ══════════════════════════════════════════════════════════════════
// P1-09: 상자 개봉 & 포인트 원장(Ledger) 서버 Callable Functions
// ══════════════════════════════════════════════════════════════════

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

    return await db.runTransaction(async (t) => {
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

      const currentBoxes = data.currentBoxes || 0;
      if (currentBoxes <= 0) {
        throw new HttpsError("failed-precondition", "개봉 가능한 상자가 없습니다.");
      }

      // 서버 측 이코노미 확률 추첨
      // 1. 포인트: 1 ~ 4 P (균등 분포, 평균 2.5 P)
      const points = Math.floor(Math.random() * 4) + 1;

      // 2. 황금상자 추가 드롭: 10% 확률
      const goldenDropped = Math.random() < 0.10;

      // 3. 팝업(전면) 광고 노출: 35% 확률
      const popupAd = Math.random() < 0.35;

      // 4. 선택형 보너스 광고 제안: 팝업 광고가 없는 회차에 한해 20/65 확률
      const adOffered = !popupAd && Math.random() < (0.20 / 0.65);

      const newBoxes = currentBoxes - 1;
      const newPoints = (data.currentPoints || 0) + points;
      const newGoldenBoxes = (data.currentGoldenBoxes || 0) + (goldenDropped ? 1 : 0);

      // users 문서 업데이트
      t.update(userRef, {
        currentBoxes: newBoxes,
        currentPoints: newPoints,
        currentGoldenBoxes: newGoldenBoxes,
        openedCount: admin.firestore.FieldValue.increment(1),
        lastBoxOpenedAt: admin.firestore.FieldValue.serverTimestamp(),
      });

      // 포인트 원장 (users/{uid}/ledger) 불변 기록 추가
      const ledgerRef = userRef.collection("ledger").doc();
      t.set(ledgerRef, {
        id: ledgerRef.id,
        uid: uid,
        type: "BOX_OPEN",
        amount: points,
        balanceAfter: newPoints,
        goldenDropped: goldenDropped,
        description: `일반 상자 개봉 (+${points}P${goldenDropped ? ", 황금상자 드롭!" : ""})`,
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

    return await db.runTransaction(async (t) => {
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

      const currentGoldenBoxes = data.currentGoldenBoxes || 0;
      if (currentGoldenBoxes <= 0) {
        throw new HttpsError("failed-precondition", "개봉 가능한 황금상자가 없습니다.");
      }

      // 포인트 추첨: 8 ~ 22 P (균등 분포, 평균 15.0 P)
      const points = Math.floor(Math.random() * 15) + 8;

      const newGoldenBoxes = currentGoldenBoxes - 1;
      const newPoints = (data.currentPoints || 0) + points;

      t.update(userRef, {
        currentGoldenBoxes: newGoldenBoxes,
        currentPoints: newPoints,
        lastGoldenOpenedAt: admin.firestore.FieldValue.serverTimestamp(),
      });

      const ledgerRef = userRef.collection("ledger").doc();
      t.set(ledgerRef, {
        id: ledgerRef.id,
        uid: uid,
        type: "GOLDEN_BOX_OPEN",
        amount: points,
        balanceAfter: newPoints,
        description: `황금상자 개봉 (+${points}P)`,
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

    return await db.runTransaction(async (t) => {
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

    return await db.runTransaction(async (t) => {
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
      t.update(userRef, {
        currentBoxes: admin.firestore.FieldValue.increment(rewardBoxes),
        "dailyStats.boxesFromMissions": admin.firestore.FieldValue.increment(rewardBoxes),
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

    return await db.runTransaction(async (t) => {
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

      t.update(userRef, {
        currentBoxes: admin.firestore.FieldValue.increment(totalBoxes),
        "dailyStats.boxesFromMissions": admin.firestore.FieldValue.increment(totalBoxes),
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

    return await db.runTransaction(async (t) => {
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
        const addedBoxes = Math.max(0, Math.min(20, Number(count) || 0));
        const newBoxes = (uData.currentBoxes || 0) + addedBoxes;
        t.update(userRef, {
          currentBoxes: newBoxes,
          ...buildInventoryMetaUpdates(),
          "dailyStats.boxesFromSurvival": admin.firestore.FieldValue.increment(addedBoxes),
          updatedAt: admin.firestore.FieldValue.serverTimestamp(),
        });
        applyMissionSyncWrites();

        if (match && typeof match === "object" && match.id) {
          const matchRef = db.collection("matches").doc(`${uid}_${match.id}`);
          t.set(matchRef, {
            uid,
            matchId: String(match.id),
            mapName: String(match.map || "Erangel"),
            gameMode: String(match.mode || "솔로"),
            winPlace: Number(match.rank) || 1,
            kills: Number(match.kills) || 0,
            damage: Number(match.damage) || 0,
            timeSurvivedMin: Number(match.minutes) || 0,
            timeSurvivedSec: (Number(match.minutes) || 0) * 60,
            boxesGranted: Number(match.boxesAwarded) || addedBoxes,
            processedAt: admin.firestore.FieldValue.serverTimestamp(),
          });
        }
        logger.info(`🎮 [매치/미션 정산 동기화] UID ${uid} +${addedBoxes}상자`);
        return { success: true, currentBoxes: newBoxes };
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
        const pts = Math.max(1, Math.min(10, Number(points) || 1));
        const hasGolden = Boolean(goldenDropped);
        const newBoxes = Math.max(0, (uData.currentBoxes || 0) - 1);
        const newPoints = (uData.currentPoints || 0) + pts;
        const newGolden = (uData.currentGoldenBoxes || 0) + (hasGolden ? 1 : 0);

        t.update(userRef, {
          currentBoxes: newBoxes,
          currentPoints: newPoints,
          currentGoldenBoxes: newGolden,
          ...buildInventoryMetaUpdates(),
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
          description: `일반 상자 개봉 (+${pts}P${hasGolden ? ", 황금상자 드롭!" : ""})`,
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
        const newGolden = Math.max(0, (uData.currentGoldenBoxes || 0) - 1);
        const newPoints = (uData.currentPoints || 0) + pts;

        t.update(userRef, {
          currentGoldenBoxes: newGolden,
          currentPoints: newPoints,
          ...buildInventoryMetaUpdates(),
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
          description: `황금상자 개봉 (+${pts}P)`,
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
        const newPoints = (uData.currentPoints || 0) + pts;
        const updates = {
          currentPoints: newPoints,
          updatedAt: admin.firestore.FieldValue.serverTimestamp(),
        };
        if (typeof streak === "number") updates.attendanceStreak = streak;
        if (typeof lastAttendanceIso === "string") updates.lastAttendanceIso = lastAttendanceIso;
        if (typeof rouletteTickets === "number") updates.rouletteTickets = rouletteTickets;

        t.update(userRef, updates);

        const ledgerRef = userRef.collection("ledger").doc();
        t.set(ledgerRef, {
          id: ledgerRef.id,
          uid,
          type: isSpecial ? "SPECIAL_ROULETTE" : "DAILY_ATTENDANCE",
          amount: pts,
          balanceAfter: newPoints,
          description: description || (isSpecial ? `특별 룰렛 당첨 (+${pts}P)` : `일일 출석 룰렛 (+${pts}P)`),
          createdAt: admin.firestore.FieldValue.serverTimestamp(),
        });
        logger.info(`🎡 [룰렛 동기화] UID ${uid} → +${pts}P (총: ${newPoints}P)`);
        return { success: true, currentPoints: newPoints };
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
        return { success: true, currentPoints: newPoints };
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
        return { success: true, currentPoints: newPoints };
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
        return { success: true, currentPoints: newPoints };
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
        return { success: true, currentPoints: newPoints };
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

      throw new HttpsError("invalid-argument", `알 수 없는 action: ${action}`);
    });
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
      // 1. 유저 서브컬렉션(ledger, daily_missions) 문서 삭제
      const subcollections = ["ledger", "daily_missions"];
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
