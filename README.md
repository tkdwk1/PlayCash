<div align="center">

# 🎮 PlayCash (플레이캐시)

### "보상을 위해 게임을 하는 게 아닌, 게임을 즐기다 보니 보상이 얹힌다."

**배틀그라운드(PUBG) 플레이를 공식 API로 자동 감지해 리워드 상자를 지급하는 모바일 보상형 컴패니언 앱**

![Flutter](https://img.shields.io/badge/Flutter-3.27+-02569B?style=for-the-badge&logo=flutter&logoColor=white)
![Dart](https://img.shields.io/badge/Dart-3.6+-0175C2?style=for-the-badge&logo=dart&logoColor=white)
![Firebase](https://img.shields.io/badge/Firebase-Auth_&_Firestore-FFCA28?style=for-the-badge&logo=firebase&logoColor=black)
![Node.js](https://img.shields.io/badge/Node.js-PoC_&_CLI-339933?style=for-the-badge&logo=nodedotjs&logoColor=white)
![PUBG](https://img.shields.io/badge/PUBG_&_Steam-Official_API-F2A900?style=for-the-badge&logo=pubg&logoColor=black)

![Status](https://img.shields.io/badge/현재_단계-P1_백엔드·계정_기반_(9%2F16_완료)-3CC9A5?style=flat-square)
![Progress](https://img.shields.io/badge/전체_로드맵-32%25_(21%2F64)-7A9BFF?style=flat-square)
![Team](https://img.shields.io/badge/개발_팀-2인_공동_개발_(김태환_·_이동혁)-B184F0?style=flat-square)

</div>

---

## 📌 목차
- [서비스 소개](#-서비스-소개)
- [핵심 기능 및 최근 UI/UX 고도화](#-핵심-기능-및-최근-uiux-고도화)
- [핵심 기술 아키텍처](#-핵심-기술-아키텍처)
- [흑자형 이코노미 설계 (마진율 ~15.8%)](#-흑자형-이코노미-설계-마진율-158)
- [법률 · 약관 · 정책 검토 완료](#-법률--약관--정책-검토-완료)
- [기술 스택](#-기술-스택)
- [실행 방법 (Flutter 앱 & API PoC)](#-실행-방법-flutter-앱--api-poc)
- [프로젝트 구조](#-프로젝트-구조)
- [개발 로드맵 현황](#-개발-로드맵-현황)
- [프로젝트 문서](#-프로젝트-문서)

---

## 💡 서비스 소개

**PlayCash(플레이캐시)**는 배틀그라운드(PUBG) 게이머가 평소처럼 게임을 플레이하면, 서버가 **Steam Web API**와 **PUBG 공식 API**를 통해 매치 기록(생존 시간·킬·데미지·순위·파티원 로스터)을 자동 감지하여 **리워드 상자**를 지급하는 모바일 컴패니언 앱입니다.

| 🎯 게이머(유저) 경험 | ⚙️ PlayCash 시스템 동작 |
|---|---|
| 휴대폰 SMS 인증 → Steam 로그인 → PUBG 닉네임 입력 | **Firebase Phone Auth** 및 **2단계 하이브리드 소유 검증**으로 타인 도용 차단 |
| 평소처럼 스팀 배틀그라운드 플레이 | **4계층 폴링 파이프라인**이 매치 종료를 감지하고 상자·미션 자동 정산 |
| 전용 **미션 탭**에서 일일 미션 확인 & **상자 일괄 수령** | 시간 보상(20개)과 별도로 일일 미션 8종(12개) 보상 지급 및 `모두 받기` 지원 |
| 앱에서 상자 연속 개봉 & 출석/특별 룰렛 회전 | 인앱 광고(전면·보상형) 수익의 **약 84.2%를 포인트로 환원** |
| **내 매칭 선호** 저장 후 **매칭률(`%`)** 기반 파티 참가 | 티어·딜량·선호 태그·모드·포지션을 분석해 **`약 N% 정도로 잘 맞는 파티예요`** 안내 및 **x2 부스터** 발동 |
| 모은 포인트로 문화상품권·구글 기프트코드 교환 | 고액권 할인(1~2%) 적용 및 부정 수급 검수 후 PIN 발급 |

---

## ✨ 핵심 기능 및 최근 UI/UX 고도화

<table>
<tr>
<td width="50%" valign="top">

### 📦 1. 매치 자동 감지 & 상자 24시간 개별 유효기간
- **시간 보상**: 매치 생존 **5분당 상자 1개** 지급 (일일 최대 **20개** 한도)
- **상자 24시간 개별 유효기간**: 상자를 며칠/몇 주씩 쌓아두지 못하도록 **획득한 시점으로부터 24시간 뒤 1개씩 개별 소멸** (개봉 시 가장 오래된 상자부터 우선 소모)
- **홈 화면 유효기간 안내**: 가장 먼저 소멸할 상자 개수와 남은 시간(`N개가 X시간 Y분 뒤 소멸`) 실시간 안내
- **최소 생존 기준**: 5분 미만 매치는 어뷰징(고의 자살 반복) 방지를 위해 보상에서 제외
- **연속 개봉 UX**: 상자 개봉 다이얼로그에서 남은 수량을 확인하며 끊김 없이 연속 개봉
- **황금상자 & 보너스 광고**: 개봉 시 **10% 확률**로 황금상자(`8~22P`) 추가 드롭, **20% 확률**로 선택형 보너스 광고(`+8P`) 제안 (팝업 광고와 겹치지 않게 조건부 분리)

</td>
<td width="50%" valign="top">

### 📋 2. 미션 보상 탭 (일일 / 주간 분리) & 일괄 수령
- **[일일 미션 | 주간 미션] 탭 분리**: 미션 화면 내부에서 탭 전환 및 각 탭별 수령 가능 상자 배지(`+N`) 지원
- **일일 미션 8종 (총 12상자)**: 매일 **오전 6시(KST)** 초기화. 첫 매치 완주(`+1`), 60분(`+1`)/120분(`+2`) 생존, 5킬(`+1`)/12킬(`+2`), 1,500딜(`+1`), TOP 10 3회(`+2`), 치킨 1회(`+2`)
- **주간 미션 7종 (총 20상자)**: 매주 **수요일 오전 6시(KST)** 초기화. 5일 플레이(`+3`), 일일 올클리어 3회(`+4`), 누적 600분(`+3`), 50킬(`+3`), 딜량 10,000(`+2`), TOP 10 15회(`+2`), 치킨 3회(`+3`)
- **일괄 상자 수령 & 스마트 정렬**: 상단 **`모두 받기 (상자 +N)`** 버튼으로 달성 미션 보상을 한 번에 수령하며, `수령 가능 → 진행률 높은 순 → 수령 완료` 순으로 자동 정렬

</td>
</tr>
<tr>
<td valign="top">

### 👥 3. 스마트 파티 매칭 & 캐주얼 5분 본인 인증
- **캐주얼 모드 5분 본인 인증 (30분 타임어택)**: 타인 닉네임 도용을 막기 위해 가입 후 30분 이내에 캐주얼 모드 5분 생존 매치를 완료해야 정식 인증 승격. 미인증 시 상자 적립 및 파티 구인/참가 기능 잠금
- **내 매칭 선호 미리 저장**: 선호 게임 모드(`듀오`/`스쿼드`/`상관없음`), 주 포지션(`올라운더`/`오더`/`돌격`/`저격`/`서포트`/`운영`), 선호 해시태그(최대 3개)를 저장하면 파티 모집 시에도 자동 입력
- **매칭률(`0~100%`) 자동 산출 & 정렬**: 내 전적의 **티어(30점)·평균 딜량(25점)**과 내가 저장한 **태그(25점)·모드(10점)·포지션 시너지(10점)**를 파티원 평균과 비교해 매칭률 산출 (`매칭률순` / `최신순` 정렬 지원)
- **참가 요청 상세 궁합 팝업**: 참가 요청 시 **`약 N% 정도로 잘 맞는 파티예요`** 문구와 함께 5개 항목별 세부 궁합 그래프 표시

</td>
<td valign="top">

### 🔐 4. 24시간 실시간 클라우드 워커 & 서버 보상 원장(Ledger)
- **Firebase Functions 7종 전체 클라우드 배포 완료 (`Node.js 22`)**: 5분 주기 매치 동기화 워커(`syncPubgMatchesWorker`), 서버 상자 개봉(`openBox`, `openGoldenBox`), 보너스 광고(`claimAdBonus`), 미션 수령(`claimMissionReward`, `claimAllMissions`), 미션 상태 조회(`getUserMissions`)를 배포하여 클라이언트 치팅 원천 차단
- **Firestore 포인트 원장(`ledger`) 불변 트랜잭션 & 보안 규칙 (`firestore.rules`)**: 모든 포인트/상자 지급 내역을 `ledger` 컬렉션에 불변 기록하고, 클라이언트의 임의 재화 조작을 원천 차단하는 보안 규칙 배포 완료
- **PUBG API 2개 키 로드밸런싱**: 2개의 공식 API 키를 교대로 호출하여 기본 10 RPM 한도를 **20 RPM**으로 확장
- **일일 출석 룰렛 & 특별 룰렛**: 매일 1회 무료 출석 룰렛(`2 ~ 300P`), **3일 이상 연속 출석** 시 매일 **25% 확률**로 특별 룰렛 티켓 드롭(`10 ~ 1,000P`)
- **상품권 스토어**: 문화상품권·구글플레이·편의점 상품권 교환, 고액권 포인트 할인(1만 원권 1%, 5만 원권 2%)

</td>
</tr>
</table>

---

## 🧩 핵심 기술 아키텍처

### 1. 타인 닉네임 도용을 원천 차단하는 「2단계 하이브리드 소유 검증」 (`P0-06` PoC 완료)
Steam OpenID 2.0 로그인은 유저의 고유 `SteamID64`만 반환하고 PUBG 인게임 닉네임을 알려주지 않으며, 반대로 PUBG API는 `SteamID64`를 노출하지 않습니다. PlayCash는 유저에게 번거로운 인증 숙제를 시키지 않고 **두 공식 API의 시간 데이터를 교차 검증**해 스트리머·랭커 닉네임 도용을 차단합니다.

```mermaid
flowchart LR
    A["Steam OpenID 로그인<br/>신뢰된 SteamID64 확보"] --> B["PUBG 닉네임 입력"]
    B --> C{"1단계: 가입 즉시 대조 (1초)<br/>Steam 최근 2주 플레이시간<br/>↔ PUBG 최근 14일 생존시간 합산"}
    C -- "불일치 (도용 의심)" --> X["❌ 즉시 연결 차단"]
    C -- "모순 없음" --> D["🟡 1차 인증 (Provisional)<br/>즉시 앱 진입 · 상자 적립 허용"]
    D --> E{"2단계: 첫 매치 자동 확정<br/>Steam 실시간 실행(578080)/증가분<br/>↔ PUBG 신규 매치 타임스탬프"}
    E -- "교차검증 통과" --> F["🟢 정식 인증 (Verified)<br/>상품권 교환 권한 해금"]
```

### 2. PUBG API 호출 한도(10 RPM)를 90% 절감하는 「4계층 폴링 파이프라인」 (`P0-08` 설계 완료)
PUBG 개발용 API 키의 `10 RPM` 한도(1회 최대 10명 묶음 조회) 병목을 해결하기 위해, **1회 호출로 100명을 동시 조회할 수 있는 Steam `GetPlayerSummaries` API를 1차 필터로 배치**하여 **등록 유저 1,000명 규모를 기본 10 RPM 한도 안에서 2~3분 지연 내로 처리**합니다.

```mermaid
flowchart TD
    subgraph Tier1["[Tier 1] Steam 동접 감지 (매 2분)"]
        A["최근 24시간 활성 유저 추출"] --> B["Steam GetPlayerSummaries<br/>(100명씩 묶음 호출)"]
        B --> C{"현재 gameid == 578080<br/>배그 실행 중인가?"}
    end
    subgraph Tier2["[Tier 2] 활성 플레이어 큐 분류"]
        C -- "실행 중" --> D["Active 큐 삽입"]
        C -- "방금 종료 감지" --> E["Post-Game 큐 삽입<br/>(종료 후 15분간 집중 폴링)"]
        C -- "미실행" --> F["스킵 (PUBG API 호출 0회)"]
    end
    subgraph Tier3["[Tier 3] PUBG API 묶음 조회 (10 RPM 준수)"]
        D & E --> G["10명 단위 청크 분할<br/>GET /players?filter[playerNames]=..."]
        G --> H{"신규 matchId 발견?"}
    end
    subgraph Tier4["[Tier 4] 매치 상세 & 멱등 보상 트랜잭션"]
        H -- "Yes" --> I["GET /matches/{matchId}<br/>(한도 미차감)"]
        I --> J["Firestore 트랜잭션 적립 (matchId_uid 멱등)<br/>+ FCM 푸시 알림 발송"]
    end
```

### 3. Firebase 서버리스 백엔드 & 5대 Repository 계층 분리 (`P0-13`, `P1-01`, `P1-03`, `P1-04` 완료)
클라이언트 UI와 데이터 소스를 분리하기 위해 **`lib/repositories/` 5대 인터페이스(`AuthRepository`, `EconomyRepository`, `MatchRepository`, `PartyRepository`, `StoreRepository`)**를 구축했으며, 모든 보상 계산·확률 추첨·포인트 증감은 **Firestore 5대 컬렉션**으로 관리됩니다.
- `users`: 계정 바인딩(`steamId64`, `pubgAccountId`), 인증 단계(`provisional`/`verified`), 보유 재화, 일일 리셋 카운터(`dailyStats`)
- `matches`: 복합키(`{matchId}_{uid}`) 기반 매치 처리 이력 (중복 보상 원천 차단)
- `ledger`: 모든 포인트 증감 사유와 전후 잔액(`balanceAfter`)을 기록하는 **Append-Only 불변 원장**
- `daily_missions`: 유저별·날짜별(`{uid}_{YYYY-MM-DD}`) 일일 미션 8종 진행도 및 수령 상태
- `redemptions`: 상품권 교환 신청 → 포인트 홀드 → 어드민 검수 → PIN 발급 상태 관리

---

## 💰 흑자형 이코노미 설계 (마진율 ~15.8%)

> 모든 이코노미 파라미터는 [`lib/config/economy.dart`](lib/config/economy.dart) 단일 파일에서 관리되며, 실서비스에서는 **Firebase Remote Config**로 실시간 원격 튜닝됩니다. (`1P = 1원`)

**하루 최대 활동 유저(시간 20 + 미션 12 = 32상자 전량 개봉 + 룰렛) 기준 일일 수지타산**

| 항목 | 일일 발생 빈도 (32상자 기준) | 일 기대 지급 포인트 (비용) | 일 기대 광고 수익 (매출) | 구간 손익 |
|---|---|---:|---:|---:|
| **일반 상자 32개 개봉 + 팝업(전면) 광고** | 상자 32개 (`1~4P`, 평균 2.5P) / 전면 광고 **11.2회** (35%) | **80.00 P** | **78.40 원** (7원 × 11.2회) | -1.60원 |
| **희귀 황금상자 개봉 (보상형 광고)** | **3.2개** 드롭 (10%) · `8~22P` (평균 15.0P) | **48.00 P** | **57.60 원** (18원 × 3.2회) | **+9.60원** |
| **선택형 보너스 광고 (보상형 광고)** | 6.4회 제안(20%) 중 평균 **3.2회** 시청 (`+8P`) | **25.60 P** | **57.60 원** (18원 × 3.2회) | **+32.00원** |
| **일일 출석 룰렛 (최대 300P)** | 1일 1회 회전 (가중평균 `4.46P`) | **4.46 P** | - | 리텐션 비용 |
| **특별 룰렛 티켓 (최대 1,000P)** | 3일+ 연속 시 25% 드롭 = 0.25장/일 (`19.64P` × 0.25) | **4.91 P** | - | 리텐션 비용 |
| **합계 (하루 최대치 풀클리어)** | **총 32상자 개봉 + 룰렛** | **162.97 P (약 163원)** | **193.60 원** | **+30.63원 흑자 (마진율 15.8%)** |

> 💡 **일반 유저(DAU 1,000명 · 하루 평균 12상자 개봉) 기준 월간 손익 시뮬레이션**: 월 광고 매출 약 `217.8만 원`, 미교환 낙전(35%) 및 상품권 도매 할인(4.5%) 반영 시 월 순이익 **약 `+92.8만 원` (순이익률 42.6%)** 달성 ([`docs/PLAN_REVIEW.md`](docs/PLAN_REVIEW.md) 2-3절 참조).

---

## ⚖️ 법률 · 약관 · 정책 검토 완료

상세 내용은 [`docs/LEGAL_AND_POLICY_REVIEW.md`](docs/LEGAL_AND_POLICY_REVIEW.md)에서 확인할 수 있습니다.

- **PUBG 공식 API 약관(`P0-04`)**: API 데이터를 활용한 **광고 기반(Ad-supported) 수익화 명시적 허용** 확인. 인게임 재화/스킨 RMT에 개입하지 않으며, 비공식 독립 서비스 면책 조항(Disclaimer)을 명시합니다.
- **서비스명 상표권(`P0-10`)**: Valve의 'Steam' 상표권 침해 리스크를 원천 배제하기 위해 서비스명 및 패키지명을 **`PlayCash (플레이캐시)`**로 전면 확정·변경했습니다.
- **사행성 및 경품 과세(`P0-11`)**: 유저의 **현금 투입(유료 충전·베팅)이 0원**인 완전 무과금 광고 리워드 앱이므로 사행행위규제법상 사행행위에 해당하지 않으며, 건당 5만 원 이하 모바일 상품권 교환으로 소득세법 제84조(기타소득 과세최저한) 원천징수 면제 기준을 충족합니다.

---

## 🛠 기술 스택

| 구분 | 현재 구현 완료 | 실서비스 확장 (P1 후반 ~ P4) |
|---|---|---|
| **모바일 앱** | **Flutter 3.27+**, Material 3 다크 네이비 테마 (`package:playcash`), 6탭 구조 | Riverpod 고도화 및 딥링크 연동 |
| **인증 / DB** | **Firebase Core · Firebase Phone Auth · Cloud Firestore** 연동 및 5대 Repository 분리 | Cloud Functions 2nd gen, Remote Config, FCM, App Check |
| **API 검증 PoC** | **Node.js 18+ ES Modules** (`tool/poc/pubg_api_poc.mjs`, `verify_hybrid_poc.mjs`) | Cloud Scheduler + Functions 정주기 폴링 워커 |
| **외부 연동** | Steam / PUBG 공식 REST API 연동 스크립트 완료 | Steam OpenID 2.0, AdMob (SSV 검증), PASS/KCB 본인인증, 상품권 발송 API |
| **빌드 / 도구** | PowerShell(`tool/roadmap.ps1`) & Node.js(`tool/roadmap.mjs`) 로드맵 자동화 | GitHub Actions, Crashlytics |

---

## 🚀 실행 방법 (Flutter 앱 & API PoC)

### 1. Flutter 모바일 앱 실행 및 APK 빌드

```bash
# 1) 의존성 설치
flutter pub get

# 2) 에뮬레이터 / 실기기 / 웹 브라우저 실행
flutter run
flutter run -d chrome

# 3) Android 설치용 APK 빌드
flutter build apk --release

# 4) 정적 분석 및 위젯/유닛 테스트 (6개 테스트 통과)
flutter analyze
flutter test
```

### 2. PUBG & Steam 공식 API PoC 스크립트 실행 (`Node.js 18+`)

> API 키는 코드나 Git에 절대 포함하지 않으며, 실행 시 환경 변수 또는 인자로 전달합니다.

```powershell
# ① PUBG API PoC: 닉네임 묶음 조회(최대 10명) → 최근 매치 상세 파싱 → 생존시간 상자 보상 시뮬레이션
$env:PUBG_API_KEY="발급받은_PUBG_API_KEY"
node tool/poc/pubg_api_poc.mjs <배그닉네임1> [배그닉네임2...]

# ② 2단계 하이브리드 소유 검증 PoC: Steam 최근 2주 플레이시간 ↔ PUBG 최근 14일 매치 시간 교차 대조
$env:STEAM_API_KEY="발급받은_STEAM_API_KEY"
$env:PUBG_API_KEY="발급받은_PUBG_API_KEY"
node tool/poc/verify_hybrid_poc.mjs --steam-id 76561198xxxxxxxxx --pubg-name <배그닉네임>
```

### 3. 로드맵 진행률 및 HTML 대시보드 갱신

```powershell
# PowerShell 또는 Node.js 중 편한 도구로 실행 가능
powershell -NoProfile -File tool/roadmap.ps1 -Done P0-12
node tool/roadmap.mjs --done P0-12
```

---

## 📁 프로젝트 구조

```text
PlayCash/
├─ lib/
│  ├─ main.dart                        # 앱 진입점 (Firebase 초기화, PlayCashApp, 온보딩/메인 분기)
│  ├─ firebase_options.dart            # 플랫폼별 Firebase 설정
│  ├─ config/economy.dart              # 흑자형 이코노미·확률·룰렛 가중치 단일 설정 파일
│  ├─ models/models.dart               # 매치, 플레이어 스탯, 파티, 매칭 선호(PartyPreferences), 미션 모델
│  ├─ data/mock_data.dart              # 배그 맵/티어, 일일 미션 8종, 다양한 티어·모드 파티 13종 목업 데이터
│  ├─ repositories/                    # [P1-03] 5대 Repository 인터페이스 및 Firebase/Mock 구현체
│  │  ├─ auth_repository.dart          # [P1-04] Firebase Phone Auth SMS 인증 & Firestore 유저 문서 동기화
│  │  ├─ economy_repository.dart       # 상자 개봉, 미션 수령, 룰렛, 포인트 로그 Repository
│  │  ├─ match_repository.dart         # 매치 내역 및 소유 검증 상태 Repository
│  │  ├─ party_repository.dart         # 실시간 파티 모집·참가 요청·수락 Repository
│  │  └─ store_repository.dart         # 상품권 목록 및 교환 신청 Repository
│  ├─ state/app_state.dart             # 전역 상태 및 상자·미션(일괄 수령)·룰렛·게임세션·파티·교환 로직
│  ├─ theme/app_theme.dart             # 다크 네이비 컬러 팔레트(AppColors) 및 Material 3 테마
│  ├─ utils/
│  │  ├─ format.dart                   # 숫자 콤마, 원화, 날짜/상대시간 포맷터
│  │  └─ party_match.dart              # 티어·딜량·태그·모드·포지션 기반 파티 매칭률(0~100%) 계산기
│  ├─ widgets/
│  │  ├─ common.dart                   # 공통 카드, 칩, 스탯 컬럼, 필수 입력 검증 팝업(showRequiredFieldsDialog)
│  │  └─ reward_dialogs.dart           # 상자 연속 개봉, 팝업/보상형 광고, 2종 룰렛, 정산 바텀시트
│  └─ screens/
│     ├─ onboarding_screen.dart        # 3단계 온보딩 (필수 입력 팝업/에러 검증, 글로우 스텝 인디케이터)
│     ├─ main_shell.dart               # 하단 6탭 네비게이션 (홈, 미션[배지], 매치, 파티, 스토어, 내 정보)
│     ├─ home_screen.dart              # 포인트, 매치 감지 데모, 상자, 미션 탭 바로가기 카드, 룰렛
│     ├─ missions_screen.dart          # 전용 미션 보상 탭 (보상 요약, 상자 일괄 수령 '모두 받기', 미션 8종)
│     ├─ matches_screen.dart           # 내 PUBG 스탯 요약 및 감지된 매치 리스트
│     ├─ party_screen.dart             # 내 매칭 선호 저장, 매칭률(%) 정렬·표시, 참가 요청 궁합 분석 팝업
│     ├─ store_screen.dart             # 고액권 할인 상품권 스토어 및 검수/PIN 발급 내역
│     └─ profile_screen.dart           # 연동 계정 상태(1차/정식 인증), 이코노미 요약표, 데모 도구
├─ tool/
│  ├─ poc/pubg_api_poc.mjs             # [P0-07] PUBG 공식 API 플레이어·매치 파싱 및 보상 시뮬레이터
│  ├─ poc/verify_hybrid_poc.mjs        # [P0-06] Steam ↔ PUBG 2단계 하이브리드 소유 검증 스크립트
│  ├─ roadmap.ps1                      # 로드맵 진행률 및 docs/roadmap.html 자동 생성 (PowerShell)
│  └─ roadmap.mjs                      # 로드맵 진행률 및 docs/roadmap.html 자동 생성 (Node.js)
├─ docs/
│  ├─ PLAN_REVIEW.md                   # 기획 검토 결과, 2단계 소유 검증, 이코노미 및 DAU 1,000명 손익표
│  ├─ BACKEND_ARCHITECTURE.md          # [P0-08/13] 4계층 폴링 파이프라인 및 Firebase 데이터 모델 명세
│  ├─ LEGAL_AND_POLICY_REVIEW.md       # [P0-04/11] PUBG API 약관, 사행성·법률·세무 심층 검토 보고서
│  ├─ EXTERNAL.md                      # 외부 준비물(API 키, 사업자등록, 본인인증·상품권 계약) 목록
│  ├─ WORK_LOG.md                      # 개발 및 기획 고도화 상세 작업 기록 (매 작업 누적)
│  └─ roadmap.html                     # 브라우저에서 여는 다크 테마 로드맵 대시보드
├─ test/widget_test.dart               # 상자 한도, 미션 일괄 수령, 파티 매칭률, 고액권 할인, 온보딩 필수입력 테스트
└─ ROADMAP.md                          # 전체 개발 로드맵 (P0~P4 63개 과제 및 진행 현황)
```

---

## 🗺 개발 로드맵 현황

**전체 진행률: `24% (15 / 63)`** — **P0(검증·준비) 12/14 완료** 및 **P1(백엔드·계정 기반) 3/15 진행 중!**

| 단계 | 핵심 목표 | 기간 | 진행 현황 | 상태 |
|---|---|---|:---:|:---:|
| **P0. 검증·준비** | 프로토타입, 흑자 이코노미, API 키 발급, 소유 검증·매치 파싱 PoC, 백엔드·법무 검토 | 1~6주 | **12 / 14** | 🟡 마무리 (외부 행정) |
| **P1. 백엔드·계정 기반** | Firebase 구축(`P1-01`), Repository 분리(`P1-03`), Phone Auth(`P1-04`), 매치 동기화 워커 | 7~18주 | **3 / 15** | 🟢 진행 중 |
| **P2. 폐쇄 알파** | AdMob 연동, 테스터 100명 모집, 실측 eCPM 기반 밸런스 검증, Play 비공개 테스트 | 19~26주 | 0 / 12 | ⚪ 대기 |
| **P3. 공개 베타** | 본인인증(CI) 연동, 수동 검수 기반 상품권 교환 개시, 스토어 정식 출시 | 27~36주 | 0 / 12 | ⚪ 대기 |
| **P4. 모바일 완성·안정화** | 서버 가중치 룰렛, 오퍼월, 상품권 자동 발급 전환, 실시간 파티 로스터 검증 부스터 | 37~46주 | 0 / 10 | ⚪ 대기 |

> 자세한 체크리스트는 [ROADMAP.md](ROADMAP.md) 및 [docs/roadmap.html](docs/roadmap.html)에서 확인할 수 있습니다.

---

## 📚 프로젝트 문서

| 문서 | 설명 |
|---|---|
| **[ROADMAP.md](ROADMAP.md)** | P0~P4 단계별 63개 체크리스트, 완료 기준, 다음 할 일 |
| **[docs/PLAN_REVIEW.md](docs/PLAN_REVIEW.md)** | 2단계 하이브리드 소유 검증 설계, 목표 마진율(~15.8%) 및 DAU 1,000명 손익표 |
| **[docs/BACKEND_ARCHITECTURE.md](docs/BACKEND_ARCHITECTURE.md)** | 4계층 필터링 폴링 파이프라인 및 Firebase Firestore 5대 컬렉션 스키마 |
| **[docs/LEGAL_AND_POLICY_REVIEW.md](docs/LEGAL_AND_POLICY_REVIEW.md)** | PUBG API 약관, 무과금 광고 리워드 적법성, 경품 세무 검토 및 문의 템플릿 |
| **[docs/EXTERNAL.md](docs/EXTERNAL.md)** | 사업자등록, 본인인증·상품권 B2B 계약, 스토어 계정 등 외부 준비물 리드타임 |
| **[docs/WORK_LOG.md](docs/WORK_LOG.md)** | 초기 프로토타입부터 Firebase 연동·UI 고도화까지의 누적 작업 기록 |

---

## 👥 팀원 (Contributors)

| 개발자 | GitHub | 주요 담당 및 기여 |
|---|---|---|
| **김태환** | [@tkdwk1](https://github.com/tkdwk1) | 초기 기획 및 Flutter 프로토타입 설계, 흑자형 이코노미·룰렛·미션 밸런스 모델링, 미션 보상 전용 탭·파티 매칭률(%)·온보딩 검증 UI/UX 고도화, 사업자·외부 절차 총괄 |
| **이동혁** | [@leedonghyeok](https://github.com/leedonghyeok) | PlayCash 리브랜딩 및 패키지 전환, Firebase 프로젝트·Phone Auth·Firestore 연동 및 5대 Repository 아키텍처 구축, Steam·PUBG 2단계 검증 및 API PoC 스크립트 구현, 법무 검토 |

---

## ⚠️ 면책 조항 (Disclaimer)

- **PlayCash(플레이캐시)**는 KRAFTON, Inc. 또는 Valve Corporation의 공식 제품이나 제휴 서비스가 아니며, 공식 API 약관을 준수하여 독립적으로 개발·운영됩니다.
- PUBG: BATTLEGROUNDS 및 Steam은 각각 KRAFTON, Inc. 및 Valve Corporation의 등록 상표입니다.
