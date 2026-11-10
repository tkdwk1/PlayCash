<div align="center">

# 🎮 PlayCash (플레이캐시)

### 게임을 즐기다 보니 보상이 쌓이는 앱

**배틀그라운드(PUBG) 플레이를 자동으로 감지해서 리워드 상자를 지급하는 모바일 보상형 컴패니언 앱**

![Flutter](https://img.shields.io/badge/Flutter-3.27+-02569B?style=for-the-badge&logo=flutter&logoColor=white)
![Dart](https://img.shields.io/badge/Dart-3.6+-0175C2?style=for-the-badge&logo=dart&logoColor=white)
![Android](https://img.shields.io/badge/Android-우선_지원-3DDC84?style=for-the-badge&logo=android&logoColor=white)
![PUBG](https://img.shields.io/badge/PUBG-단일_집중-F2A900?style=for-the-badge&logo=pubg&logoColor=black)

![Status](https://img.shields.io/badge/상태-프로토타입_(P0_검증·준비)-orange?style=flat-square)
![Progress](https://img.shields.io/badge/로드맵_진행률-19%25_(12%2F63)-blue?style=flat-square)
![Dev](https://img.shields.io/badge/개발-1인_개발-purple?style=flat-square)

</div>

---

## 📌 목차
- [어떤 앱인가요?](#-어떤-앱인가요)
- [핵심 기능](#-핵심-기능)
- [이 프로젝트의 기술 과제](#-이-프로젝트의-기술-과제)
- [이코노미 설계](#-이코노미-설계)
- [기술 스택](#-기술-스택)
- [실행 방법](#-실행-방법)
- [데모 시나리오](#-데모-시나리오)
- [프로젝트 구조](#-프로젝트-구조)
- [개발 로드맵](#-개발-로드맵)
- [프로젝트 문서](#-프로젝트-문서)

---

## 💡 어떤 앱인가요?

> **"보상을 위해 게임을 하는 게 아니라, 게임을 즐기다 보니 보상이 얹힌다."**

**PlayCash**는 배틀그라운드 유저가 **평소처럼 게임만 하면** 서버가 공식 API로 매치를 감지해서 **리워드 상자**를 자동으로 지급하는 앱입니다.
상자를 열면 포인트가 나오고, 모은 포인트는 **상품권으로 교환**할 수 있습니다.

| 🎯 유저가 하는 일 | ⚙️ PlayCash가 하는 일 |
|---|---|
| 평소처럼 배그 플레이 | Steam·PUBG 공식 API로 매치 자동 감지 |
| 앱을 열어서 상자 개봉 | 생존 시간·미션 달성에 따라 상자 지급 |
| 출석 룰렛, 파티 매칭 | 광고 수익의 일부를 포인트로 돌려줌 |
| 포인트로 상품권 교환 | 검수 후 상품권 PIN 발급 |

**수익 구조**: 유저는 돈을 내지 않습니다. 앱 안의 **광고(보상형·전면) 수익**이 매출이고, 그중 약 **84%를 포인트로 유저에게 돌려주는** 광고 기반 리워드 모델입니다.

---

## ✨ 핵심 기능

<table>
<tr>
<td width="50%" valign="top">

### 📦 자동 매치 감지 & 리워드 상자
- 매치 **생존 5분당 상자 1개** (하루 최대 20개)
- 5분 미만 매치는 보상에서 제외 (어뷰징 방지)
- 게임이 끝나면 **정산 화면**으로 한 번에 확인

</td>
<td width="50%" valign="top">

### 📋 일일 미션함 (8종)
- 첫 매치 완주, 누적 60/120분, 5/12킬, 딜량 1,500, TOP 10 3회, 치킨
- 미션 보상 **상자 12개**는 시간 보상 한도와 **별도로** 지급
- 하루 최대 **32상자**

</td>
</tr>
<tr>
<td valign="top">

### 🎁 상자 개봉 & 황금상자
- 일반 상자: **1~4P**, 연속 개봉 지원
- **10% 확률**로 황금상자 드롭 → 광고 시청 후 **8~22P**
- 개봉 중 선택형 보너스 광고 (**+8P**, 원할 때만)

</td>
<td valign="top">

### 🎰 출석 룰렛 & 특별 룰렛
- 하루 1회 **출석 룰렛** (꽝 없음, 최대 300P)
- **3일 이상 연속 출석** 시 25% 확률로 특별 룰렛 티켓
- 특별 룰렛 최대 **1,000P**

</td>
</tr>
<tr>
<td valign="top">

### 👥 파티 매칭 & x2 부스터
- OP.GG 듀오찾기 스타일 모집 게시판
- 참가 요청 시 **내 전적 자동 전송**
- 파티원과 **같은 매치**에 있으면 시간 보상 **x2**

</td>
<td valign="top">

### 🛒 상품권 스토어
- 문화상품권, 구글플레이, 편의점 상품권
- **고액권일수록 할인** (1만 원권 1%, 5만 원권 2%)
- 신청 → 수동 검수 → PIN 발급

</td>
</tr>
</table>

---

## 🧩 이 프로젝트의 기술 과제

### 1. 닉네임 도용 막기: 2단계 하이브리드 소유 검증

보상이 걸린 앱에서 PUBG 닉네임만 입력받으면, **남의 닉네임(스트리머·고수)을 입력해서 보상을 가로채는** 문제가 생깁니다.

- **Steam 로그인(OpenID)**으로는 `SteamID64`는 확실히 알 수 있지만 **PUBG 닉네임은 나오지 않습니다.**
- **PUBG API**는 닉네임으로 매치 기록을 주지만 **SteamID는 알려주지 않습니다.**

그래서 두 API의 **플레이 시간과 시각을 서로 맞춰보는** 방식으로 연결합니다. 유저가 따로 할 일은 없습니다.

```mermaid
flowchart LR
    A["Steam 로그인<br/>SteamID64 확보"] --> B["PUBG 닉네임 입력"]
    B --> C{"1단계: 즉시 대조<br/>Steam 최근 2주 플레이시간<br/>vs PUBG 최근 14일 매치 시간"}
    C -- "모순 있음" --> X["❌ 연결 차단"]
    C -- "모순 없음" --> D["✅ 1차 인증<br/>앱 이용·상자 적립 가능"]
    D --> E{"2단계: 첫 매치 자동 확정<br/>Steam 실행 기록<br/>vs PUBG 신규 매치 시각"}
    E -- "일치" --> F["🏅 정식 인증 (Verified)<br/>상품권 교환 가능"]
```

### 2. API 호출 한도 줄이기
PUBG API 개발 키는 **분당 10회**까지만 호출할 수 있습니다.
Steam `GetPlayerSummaries`는 **한 번에 100명**을 조회할 수 있으므로, **방금 배그를 플레이한 유저만** 먼저 골라내고 그 유저만 PUBG API로 조회하는 구조로 호출량을 줄입니다.

### 3. 보상 계산은 서버에서
지금은 프로토타입이라 앱 안에서 계산하지만, 실서비스에서는 **상자 개봉·확률·포인트 원장(ledger)을 모두 서버로 옮겨서** 클라이언트 조작을 막습니다.

---

## 💰 이코노미 설계

> 모든 수치는 [`lib/config/economy.dart`](lib/config/economy.dart) 한 파일에서 관리합니다. (1P = 1원)

**하루 최대치(32상자 전부 개봉 + 룰렛) 기준 수지**

| 항목 | 유저 지급 (비용) | 광고 수익 (매출) |
|---|---:|---:|
| 일반 상자 32개 + 팝업 광고 (35%) | 80.00 P | 78.40 원 |
| 황금상자 (10% 드롭, 보상형 광고) | 48.00 P | 57.60 원 |
| 선택형 보너스 광고 (+8P) | 25.60 P | 57.60 원 |
| 출석 룰렛 / 특별 룰렛 | 9.37 P | - |
| **합계** | **162.97 P** | **193.60 원** |

➡️ 유저 1명이 하루 최대치를 채워도 **+30.63원 흑자 (마진율 약 15.8%)**

> [!NOTE]
> 광고 단가(전면 1회 약 7원, 보상형 1회 약 18원)는 **가정값**입니다. 폐쇄 알파(P2)에서 실제 eCPM을 측정한 뒤 조정합니다.

---

## 🛠 기술 스택

| 구분 | 현재 (프로토타입) | 계획 (실서비스) |
|---|---|---|
| **앱** | Flutter 3.27+, Material 3 다크 테마 | Flutter + Riverpod |
| **상태 관리** | `ChangeNotifier` + `InheritedNotifier` (외부 패키지 없음) | Riverpod, Repository 패턴 |
| **백엔드** | 목업 데이터 | Firebase (Auth, Firestore, Functions, Remote Config, FCM) |
| **외부 API** | PoC 스크립트 (`tool/poc/`, Node.js) | PUBG 공식 API, Steam Web API, Steam OpenID 2.0 |
| **광고** | 가짜 광고 화면 | Google AdMob (보상형 SSV 서버 검증) |
| **인증** | 데모 인증번호 | Firebase Phone Auth → 교환 시 본인인증(CI) |

---

## 🚀 실행 방법

```bash
# 1) 패키지 설치
flutter pub get

# 2) 실행
flutter run              # 에뮬레이터 / 실기기
flutter run -d chrome    # 브라우저로 빠르게 확인

# 3) APK 빌드
flutter build apk --release

# 4) 테스트
flutter test
```

> Flutter 3.27 이상이 필요합니다. 외부 패키지 의존성은 없습니다.

### 🔬 API PoC 스크립트 (Node.js 18+)

실제 PUBG·Steam API로 동작을 검증하는 스크립트입니다. API 키는 코드에 넣지 않고 **환경 변수**로 넘깁니다.

```powershell
# PUBG API: 닉네임 → 최근 매치 → 상자 보상 시뮬레이션
$env:PUBG_API_KEY="발급받은_키"; node tool/poc/pubg_api_poc.mjs <닉네임>

# 2단계 소유 검증: Steam 플레이시간 ↔ PUBG 매치 시간 대조
$env:STEAM_API_KEY="..."; $env:PUBG_API_KEY="..."
node tool/poc/verify_hybrid_poc.mjs --steam-id 7656119xxxxxxxxxx --pubg-name <닉네임>
```

---

## 🎬 데모 시나리오

1. **온보딩**: 본인인증(인증번호 `123456`) → Steam 로그인(목업) → PUBG 닉네임 입력
2. **매치 감지**: 홈에서 `게임 시작 감지` → 잠시 대기(**1초 = 생존 1분**) → `게임 종료 감지` → 정산 화면
3. **상자 개봉**: 리워드 상자 연속 개봉, 확률로 팝업 광고·황금상자·보너스 광고
4. **일일 미션함**: 매치 결과로 진행도가 채워지면 `상자 받기`
5. **룰렛**: 출석 룰렛 → 3일 연속 시 특별 티켓 (`내 정보 > 데모 도구`에서 세팅 가능)
6. **파티**: 참가 요청(내 전적 전송) 또는 직접 모집 → 수락 → x2 부스터 상태로 게임 시작
7. **스토어**: 상품권 교환 → 검수 중 → 5초 후 PIN 발급

> 💡 `내 정보 > 데모 도구`에서 상자·포인트 지급, 미션 전체 달성, 하루 경과 등을 바로 테스트할 수 있습니다.

---

## 📁 프로젝트 구조

```text
lib/
├─ main.dart                  # 앱 진입점 (온보딩 / 메인 분기)
├─ config/economy.dart        # 이코노미 수치 (보상·확률·한도·룰렛 가중치)
├─ models/models.dart         # 매치, 상품권, 파티, 일일 미션, 적립 내역 모델
├─ data/mock_data.dart        # 목업 데이터 (추후 API 클라이언트로 교체)
├─ state/app_state.dart       # 전역 상태 + 상자·미션·룰렛·파티·교환 로직
├─ theme/app_theme.dart       # 다크 네이비 테마
├─ utils/format.dart          # 숫자·날짜 포맷
├─ widgets/                   # 공통 위젯, 상자/광고/룰렛/정산 연출
└─ screens/                   # 온보딩, 홈, 매치, 파티, 스토어, 내 정보

docs/                         # 기획 검토, 백엔드 설계, 법률 검토, 외부 준비물, 작업 기록
tool/
├─ poc/pubg_api_poc.mjs       # PUBG API PoC (닉네임 묶음 조회, 매치 상세 파싱)
├─ poc/verify_hybrid_poc.mjs  # 2단계 하이브리드 소유 검증 PoC
└─ roadmap.ps1 / roadmap.mjs  # 로드맵 진행률 자동 갱신 스크립트
test/widget_test.dart         # 상자 한도·개봉·할인·온보딩 테스트
```

---

## 🗺 개발 로드맵

1인 개발 · 모바일(Android 우선) 완결 · 약 46주

| 단계 | 목표 | 기간 | 진행 |
|---|---|---|:---:|
| **P0. 검증·준비** | API 약관·법률 검토, 소유 검증 PoC, 이코노미 확정 | 1~6주 | 🟡 12/14 |
| **P1. 백엔드·계정** | 실제 배그 한 판 → 서버 감지 → 상자 지급 루프 완성 | 7~18주 | ⚪ 0/15 |
| **P2. 폐쇄 알파** | 테스터 100명, 광고 연동, 경제 밸런스 검증 | 19~26주 | ⚪ 0/12 |
| **P3. 공개 베타** | 스토어 출시, 본인인증, 상품권 교환 개시 | 27~36주 | ⚪ 0/12 |
| **P4. 모바일 완성** | 실시간 파티 부스터, 오퍼월, 자동 발급 | 37~46주 | ⚪ 0/10 |

자세한 작업 목록은 [ROADMAP.md](ROADMAP.md)에서, 대시보드는 [docs/roadmap.html](docs/roadmap.html)에서 볼 수 있습니다.

### 실서비스 전환 시 교체할 부분

| 프로토타입 | 실서비스 |
|---|---|
| `AppState` 안의 보상 계산 | **서버에서 계산**, 앱은 결과만 표시 |
| `linkSteam()` 목업 | Steam OpenID 2.0 (외부 브라우저 + 딥링크) |
| `verifyPubgNickname()` 목업 | PUBG API + Steam 플레이시간 대조 (서버) |
| `verifyPhone()` 데모 | Firebase Phone Auth / 본인인증 모듈 |
| 가짜 광고 화면 | `google_mobile_ads` + 서버 사이드 검증 |
| `게임 시작/종료` 버튼 | 서버가 Steam·PUBG API 폴링으로 자동 감지 + FCM 푸시 |
| 상품권 PIN 목업 | 상품권 발급사 API (베타: 수동 검수) |

---

## 📚 프로젝트 문서

| 문서 | 내용 |
|---|---|
| [ROADMAP.md](ROADMAP.md) | 단계별 작업, 완료 기준, 진행률 |
| [docs/PLAN_REVIEW.md](docs/PLAN_REVIEW.md) | 기획 검토, 소유 검증 설계, 이코노미 수지표, 법률 체크리스트 |
| [docs/BACKEND_ARCHITECTURE.md](docs/BACKEND_ARCHITECTURE.md) | 호출 한도 절감 폴링 파이프라인, Firebase 데이터 모델 |
| [docs/LEGAL_AND_POLICY_REVIEW.md](docs/LEGAL_AND_POLICY_REVIEW.md) | PUBG API 약관, 사행성·포인트·세무 법률 검토 |
| [docs/EXTERNAL.md](docs/EXTERNAL.md) | API 키·사업자·계약·스토어 계정 등 외부 준비물 |
| [docs/WORK_LOG.md](docs/WORK_LOG.md) | 지금까지의 작업 기록 |

---

## ⚠️ 참고 사항

- 앱은 현재 **목업 데이터로 동작하는 프로토타입**입니다. PUBG·Steam 연동은 `tool/poc/`의 PoC 스크립트 단계이며, 앱 연동·광고·상품권 발급은 아직 구현되지 않았습니다.
- API 키와 비밀값은 앱 코드와 Git에 넣지 않습니다. (서버 환경 변수 / Secret Manager 사용)
- PlayCash는 KRAFTON, PUBG Corporation, Valve Corporation과 관련이 없는 독립 서비스입니다. PUBG·Steam은 각 소유자의 상표입니다.

<div align="center">

**Made with ❤️ by [tkdwk1](https://github.com/tkdwk1)**

</div>
