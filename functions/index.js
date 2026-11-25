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
const PUBG_BASE_URL = "https://api.pubg.com/shards/steam";
const PUBG_APP_ID = 578080;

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

      // 2. Steam 1차 필터링: 지금 배그 켜고 있는 유저만 선별 (Tier 1)
      const steamIds = users.map((u) => u.steamId64 || u.steamId).filter(Boolean);
      let activeSteamIds = new Set(steamIds); // 스팀 프로필이 비공개인 경우 기본 감시

      if (steamKey && steamIds.length > 0) {
        try {
          const steamUrl = `${STEAM_BASE_URL}/ISteamUser/GetPlayerSummaries/v0002/?key=${steamKey}&steamids=${steamIds.join(",")}`;
          const steamData = await fetchJson(steamUrl);
          const players = steamData?.response?.players || [];
          
          const playingSet = new Set();
          for (const p of players) {
            if (p.gameid === String(PUBG_APP_ID) || p.communityvisibilitystate !== 3) {
              playingSet.add(p.steamid);
            }
          }
          activeSteamIds = playingSet;
        } catch (e) {
          logger.warn("Steam API 호출 실패 (PUBG 전체 확인으로 폴백):", e.message);
        }
      }

      const activeUsers = users.filter((u) => {
        const sid = u.steamId64 || u.steamId;
        return !sid || activeSteamIds.has(sid);
      });

      logger.info(`활성 플레이어: ${activeUsers.length}명`);
      if (activeUsers.length === 0) return;

      // 3. PUBG API 묶음 조회 (최대 10명씩)
      const pubgNames = activeUsers.map((u) => u.pubgName);
      const pubgKey = getNextPubgKey(pubgKeys);
      const pubgUrl = `${PUBG_BASE_URL}/players?filter[playerNames]=${encodeURIComponent(pubgNames.join(","))}`;

      const pubgData = await fetchJson(pubgUrl, {
        headers: {
          Authorization: `Bearer ${pubgKey}`,
          Accept: "application/vnd.api+json",
        },
      });

      const players = pubgData?.data || [];

      // 4. 각 플레이어별 신규 매치 확인
      for (const p of players) {
        const user = activeUsers.find(
          (u) => u.pubgName.toLowerCase() === p.attributes.name.toLowerCase()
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
        logger.info(`신규 매치 감지: ${user.pubgName} (${latestMatchId})`);
        const detailKey = getNextPubgKey(pubgKeys);
        const matchDetailUrl = `${PUBG_BASE_URL}/matches/${latestMatchId}`;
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

        // 6. DB 트랜잭션: 본인 인증 승격 및 상자 지급
        await db.runTransaction(async (t) => {
          const userRef = db.collection("users").doc(user.uid);
          const userSnap = await t.get(userRef);
          if (!userSnap.exists) return;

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

          // 매치 기록 저장 (멱등성 보장)
          t.set(matchDocRef, {
            uid: user.uid,
            matchId: latestMatchId,
            pubgName: user.pubgName,
            gameMode,
            timeSurvivedSec,
            timeSurvivedMin,
            kills: stats.kills || 0,
            damage: Math.round(stats.damageDealt || 0),
            winPlace: stats.winPlace || 99,
            boxesGranted: boxesToGrant,
            verifiedPromoted,
            processedAt: admin.firestore.FieldValue.serverTimestamp(),
          });
        });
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
      if (!userSnap.exists) {
        throw new HttpsError("not-found", "유저 프로필을 찾을 수 없습니다.");
      }

      const data = userSnap.data();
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

      // 포인트 원장 (ledger) 불변 기록 추가
      const ledgerRef = db.collection("ledger").doc();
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
      if (!userSnap.exists) {
        throw new HttpsError("not-found", "유저 프로필을 찾을 수 없습니다.");
      }

      const data = userSnap.data();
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

      const ledgerRef = db.collection("ledger").doc();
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
      if (!userSnap.exists) {
        throw new HttpsError("not-found", "유저 프로필을 찾을 수 없습니다.");
      }

      const data = userSnap.data();
      const newPoints = (data.currentPoints || 0) + bonusAmount;

      t.update(userRef, {
        currentPoints: newPoints,
      });

      const ledgerRef = db.collection("ledger").doc();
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
