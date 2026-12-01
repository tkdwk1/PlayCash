# 스팀캐시 백엔드 아키텍처 및 데이터 모델 설계 (`docs/BACKEND_ARCHITECTURE.md`)

> **관련 로드맵**: `P0-08` (호출 한도 절감 설계) · `P0-13` (백엔드 스택 확정 및 기본 데이터 모델 설계)  
> **최종 갱신**: 2026-11-09  
> **기반 문서**: [기획서 검토 결과](PLAN_REVIEW.md) · [이코노미 모델](../lib/config/economy.dart)

---

## 1. `P0-08` API 호출 한도 절감 및 폴링 파이프라인 설계

### 1-1. 한도 제약 분석
* **PUBG 공식 API (개발용 기본 키)**:
  * **10 RPM (분당 10회 요청)** 제한.
  * `/players` (플레이어 조회): **한도 소모** (1회 요청당 **최대 10명 묶음** 조회 지원).
  * `/matches/{matchId}` (매치 상세): **한도 미소모** (CORS/CDN 캐싱 지원).
  * ⚠️ *단순 순차 폴링 시 한계*: 유저가 100명만 되어도 10분마다 1번밖에 매치를 감지하지 못함.
* **Steam Web API**:
  * **100,000 calls / day** (초당 수십 회 가능, 사실상 무제한에 가까움).
  * `GetPlayerSummaries`: 1회 요청당 **최대 100개의 SteamID64** 일괄 조회 지원.
  * 반환 데이터: 현재 실행 중인 게임 AppID (`gameid: "578080"` = PUBG).

---

### 1-2. 4계층 필터링 폴링 파이프라인 (Tiered Polling Pipeline)

Steam API의 100인 묶음 조회를 1차 필터로 사용하여 **실제 배그를 플레이 중인 유저만 골라낸 뒤 PUBG API를 호출**함으로써 PUBG API 호출량을 **85~90% 이상 절감**합니다.

```mermaid
flowchart TD
    subgraph Tier1["[Tier 1] Steam 동접 감지 (매 2분)"]
        A["전체 등록 유저 중<br>최근 24시간 활성 유저 추출"] --> B["Steam GetPlayerSummaries<br>(100명씩 묶음 호출)"]
        B --> C{"현재 gameid == 578080<br>배그 실행 중인가?"}
    end

    subgraph Tier2["[Tier 2] 활성 플레이어 큐 삽입"]
        C -- "Yes (실행 중)" --> D["Active 워커 큐 삽입<br>(최근 매치 지속 감시)"]
        C -- "방금 종료 감지" --> E["Post-Game 큐 삽입<br>(종료 후 15분간 집중 폴링)"]
        C -- "No (미실행)" --> F["조회 스킵 (API 호출 0회)"]
    end

    subgraph Tier3["[Tier 3] PUBG API 묶음 조회 (10 RPM 준수)"]
        D & E --> G["10명 단위로 청크 분할<br>GET /players?filter[playerNames]=a,b,c..."]
        G --> H{"신규 matchId가<br>존재하는가?"}
    end

    subgraph Tier4["[Tier 4] 매치 상세 & 보상 트랜잭션"]
        H -- "신규 매치 발견" --> I["GET /matches/{matchId}<br>(매치 상세 조회 - 한도 미차감)"]
        I --> J["생존시간(timeSurvived) 파싱<br>시간당 상자 & 미션 달성 계산"]
        J --> K["Firestore 트랜잭션 저장<br>(matchId_userId 멱등 처리)"]
        K --> L["FCM 푸시 알림 발송<br>('상자 N개가 도착했습니다!')"]
    end
```

### 1-3. 유저 규모별 수용량 계산 (Capacity Planning)
* **등록 유저 1,000명 기준 시뮬레이션**:
  * 평균 동시 접속자(CCU): 약 5% ~ 8% = **50명 ~ 80명** 배그 플레이 중.
  * Steam 100명 묶음 조회: 1,000명 조회에 10회 요청 (10초 이내 완료).
  * PUBG API 조회 대상: 50~80명만 선별됨.
  * PUBG 10명 묶음 조회: 50~80명 ÷ 10명 = **분당 5~8회 요청 발생**.
  * **결과**: 개발용 키의 **10 RPM 한도 내에서 1,000명의 유저를 2~3분 지연 시간으로 완벽 지원 가능**.
  * 유저 2,000명 이상 확장 시 `P3-10`에서 프로덕션 키(한도 상향) 신청.

---

## 2. `P0-13` 백엔드 스택 확정

1인 개발 리소스 최적화, 서버 관리 부담 제로, 완벽한 모바일 SDK 지원을 위해 **Firebase 완전 관리형 서버리스(Serverless)** 스택을 확정합니다.

| 서비스 | 용도 | 선정 이유 |
|---|---|---|
| **Firebase Authentication** | 전화번호 SMS 인증 + Steam OpenID | 1인 1계정(전화번호) 보장 + Steam Custom Token 로그인 연동 |
| **Cloud Firestore** | NoSQL 메인 데이터베이스 | 실시간 동기화, 트랜잭션(ACID) 지원, 강력한 보안 규칙 |
| **Cloud Functions (2nd gen)** | 폴링 워커, 보상 정산, API 프록시 | Node.js 기반, Cloud Scheduler와 결합한 정주기 백그라운드 워커 |
| **Firebase App Check** | 클라이언트 위변조 및 어뷰징 방지 | Play Integrity(Android) / App Attest(iOS)로 비인가 봇 요청 차단 |
| **Firebase Remote Config** | 이코노미 수치 원격 튜닝 | 앱 업데이트 없이 상자 확률, 광고 제안율, 룰렛 가중치 실시간 조정 |
| **Cloud Storage for Firebase** | 공지사항, 배너 이미지, 약관 문서 | 정적 리소스 호스팅 |
| **Firebase Cloud Messaging (FCM)** | 신규 상자 도착 및 이벤트 푸시 | 게임 종료 후 앱 실행 유도 |

---

## 3. Firestore 데이터 모델 (컬렉션 스키마 명세)

### 3-1. `users` (사용자 컬렉션)
* **Document ID**: `uid` (Firebase Auth UID)
```typescript
interface UserDocument {
  uid: string;
  phoneNumber: string;            // 가입 SMS 인증 번호
  steamId64: string;              // Steam OpenID 연동 고유 ID (유니크 색인)
  steamPersonaName: string;       // Steam 프로필 이름
  pubgName: string;               // PUBG 인게임 닉네임
  pubgAccountId: string;          // PUBG 공식 account.xxxx ID
  
  // 인증 상태
  verificationStatus: 'unverified' | 'provisional' | 'verified';
  verifiedAt: Timestamp | null;
  
  // 자산 및 재화
  currentPoints: number;          // 보유 포인트 (1P = 1원)
  currentBoxes: number;           // 보유 미개봉 일반 상자
  currentGoldenBoxes: number;     // 보유 미개봉 황금 상자
  specialRouletteTickets: number; // 특별 룰렛 티켓 수
  
  // 일일 리셋 카운터 (KST 00:00 기준)
  dailyStats: {
    date: string;                 // 'YYYY-MM-DD'
    survivalMinutes: number;      // 오늘 생존 시간 누적
    boxesFromSurvival: number;    // 오늘 시간 보상 수령 상자 (최대 20)
    boxesFromMissions: number;    // 오늘 미션 수령 상자 (최대 12)
    dailyRouletteSpun: boolean;   // 오늘 출석 룰렛 돌렸는지 여부
  };
  
  // 리텐션
  attendanceStreak: number;       // 연속 출석 일수
  lastLoginAt: Timestamp;
  createdAt: Timestamp;
}
```

### 3-2. `users/{uid}/matches` (유저별 매치 전적 & 보상 이력 서브컬렉션 - 멱등성 보장)
* **Path**: `/users/{uid}/matches/{matchId}` (유저 문서 하위에 그룹화하여 유저별 전적 즉시 열람 및 복합 인덱스 없이 `playedAt` 정렬 지원)
* **Document ID**: `{matchId}` (PUBG 공식 matchId 단일 키로 중복 보상 원천 차단)
```typescript
interface MatchDocument {
  matchId: string;                // PUBG 공식 matchId
  uid: string;
  pubgPlatform: 'steam' | 'kakao';
  pubgName: string;
  
  gameMode: string;               // 'solo', 'duo', 'squad', 'squad-fpp' 등
  modeLabel: string;              // '스쿼드 FPP', '경쟁전 스쿼드', '캐주얼 스쿼드' 등
  rawMapName: string;             // 'Baltic_Main', 'Tiger_Main' 등
  mapName: string;                // '에란겔', '태이고', '미라마', '론도' 등 한글 맵 명칭
  playedAt: Timestamp;            // 매치 플레이 시각 (정렬 기준)
  
  // 유저 개인 플레이 성과 (OP.GG / DAK.GG 전투 지표)
  winPlace: number;               // 최종 순위 (1 = 치킨)
  totalTeams: number;
  kills: number;
  assists: number;
  dbnos: number;
  headshotKills: number;
  longestKill: number;
  damage: number;
  timeSurvivedSec: number;        // 생존 시간 (초)
  timeSurvivedMin: number;        // 생존 시간 (분)
  
  // PlayCash 보상 판정
  isPreSignup: boolean;           // 가입 이전 매치 여부 (전적 조회 전용, 보상 제외)
  rewardStatus: 'PRE_SIGNUP' | 'REWARDED' | 'VERIFIED_AND_REWARDED' | 'UNVERIFIED' | 'UNDER_5MIN' | 'DAILY_CAP';
  boxesGranted: number;           // 해당 매치로 지급된 상자 수
  processedAt: Timestamp;
}
```

### 3-3. `ledger` (포인트 원장 - 불변 Append-Only)
* **Document ID**: 자동 생성 (UUID / PushID)
* **원칙**: 유저의 포인트 변경은 반드시 이 컬렉션에 트랜잭션 로그가 남아야 함.
```typescript
interface LedgerEntry {
  id: string;
  uid: string;
  type: 
    | 'BOX_OPEN'             // 일반 상자 개봉 (1~4P)
    | 'GOLDEN_BOX_OPEN'      // 황금 상자 개봉 (8~22P)
    | 'AD_BONUS'             // 선택형 보너스 광고 시청 (+8P)
    | 'DAILY_ROULETTE'       // 일일 출석 룰렛 (2~300P)
    | 'SPECIAL_ROULETTE'     // 특별 룰렛 (10~1,000P)
    | 'REDEMPTION_HOLD'      // 상품권 교환 신청 (포인트 차감/홀드)
    | 'REDEMPTION_REFUND'    // 교환 반려에 따른 환급
    | 'ADMIN_ADJUST';        // 관리자 수동 조정
  
  amount: number;            // 변동 포인트 (+ 또는 -)
  balanceAfter: number;      // 변동 후 잔액
  referenceId?: string;      // boxId, redemptionId 등 관련 ID
  description: string;
  createdAt: Timestamp;
}
```

### 3-4. `daily_missions` (일일 미션 진행도)
* **Document ID**: `{uid}_{YYYYMMDD}`
```typescript
interface DailyMissionProgress {
  uid: string;
  date: string;                  // 'YYYY-MM-DD'
  
  // 8종 미션 진행도 & 수령 여부
  missions: {
    first_match:  { current: number; target: 1;    completed: boolean; claimed: boolean };
    survive_60m:  { current: number; target: 60;   completed: boolean; claimed: boolean };
    survive_120m: { current: number; target: 120;  completed: boolean; claimed: boolean };
    kills_5:      { current: number; target: 5;    completed: boolean; claimed: boolean };
    kills_12:     { current: number; target: 12;   completed: boolean; claimed: boolean };
    damage_1500:  { current: number; target: 1500; completed: boolean; claimed: boolean };
    top10_3:      { current: number; target: 3;    completed: boolean; claimed: boolean };
    win_1:        { current: number; target: 1;    completed: boolean; claimed: boolean };
  };
  updatedAt: Timestamp;
}
```

### 3-5. `redemptions` (상품권 교환 요청)
* **Document ID**: 자동 생성
```typescript
interface RedemptionDocument {
  id: string;
  uid: string;
  itemType: 'CULTURE_LAND' | 'HAPPY_MONEY' | 'GOOGLE_PLAY';
  itemValue: number;             // 3,000 / 5,000 / 10,000 원
  pointsDeducted: number;        // 차감된 포인트
  
  status: 'PENDING' | 'APPROVED' | 'REJECTED' | 'DELIVERED';
  rejectionReason?: string;
  
  pinCodeEncrypted?: string;     // 발급된 상품권 PIN (암호화)
  appliedAt: Timestamp;
  reviewedAt?: Timestamp;
  deliveredAt?: Timestamp;
  
  // 어뷰징 검수 보조 지표
  userSummarySnapshot: {
    totalPlayMinutes: number;
    totalMatches: number;
    isVerified: boolean;
    registeredDays: number;
  };
}
```

---

## 4. 백엔드 보안 규칙 원칙 (`P1-12`)
1. **클라이언트 직권 수정 금지**: `currentPoints`, `currentBoxes`, `verificationStatus`는 클라이언트에서 직접 `update` 불가 (`allow write: if false`). Cloud Functions의 Admin SDK 트랜잭션을 통해서만 변경.
2. **원장 불변성**: `ledger` 컬렉션은 클라이언트에서 `allow read: if request.auth.uid == resource.data.uid; allow write: if false;`.
3. **상자 개봉 처리**: 유저가 앱에서 "개봉" 버튼을 누르면 Cloud Function `openBox()`를 호출하여 서버에서 난수를 추첨하고, 원장 기록 및 잔액 변경을 단일 ACID 트랜잭션으로 커밋.
