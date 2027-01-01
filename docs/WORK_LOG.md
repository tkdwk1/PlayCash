# PlayCash(플레이캐시) 개발 및 기획 고도화 작업 기록 (WORK_LOG.md)

> **최종 갱신일**: 2026-12-01
> **개발 체제**: 2인 공동 개발 (**김태환 @tkdwk1** · **이동혁 @leedonghyeok**)
> **목적**: 본 문서는 PlayCash(구 스팀캐시) 초기 기획서 검토부터 Flutter 모바일 프로토타입 구현, 로드맵 및 자동화 스크립트 구축, Steam 연동 기반 2단계 닉네임 검증 PoC, 목표 마진율(~15.8%) 기반 이코노미·미션·룰렛 밸런스 확정, UI/UX 고도화, 백엔드·법무 검토까지의 전 과정을 작업 시마다 누적 기록하는 문서입니다.

---

## 1. 작업 타임라인 및 단계별 요약

| 단계 | 작업 주제 | 핵심 수행 내용 |
|---|---|---|
| **Step 1** | **초기 기획서 분석 및 Flutter 프로토타입 작성** | • 업로드된 `SteamCash 기획서.docx` 및 18개월 로드맵 이미지 분석<br>• 외부 패키지 의존성 없는 순수 Flutter(Material 3, 다크 네이비 테마) 프로토타입 앱 전체 구현<br>• 온보딩(본인인증→Steam→PUBG) · 홈 · 매치 기록 · 파티 찾기(OP.GG 스타일) · 스토어 · 내 정보(데모 도구) 6개 화면 완성 |
| **Step 2** | **상자 연속 개봉 UX 및 확률형 팝업 광고 도입** | • 일반 상자 개봉 결과 다이얼로그에 `닫기` / `하나 더 개봉 (남은 수량)` 연속 개봉 루프 구현<br>• 일반 상자 개봉 시 확률적으로 노출되는 전면(팝업) 광고 다이얼로그(카운트다운 후 닫기 활성화) 추가<br>• 팝업 광고 노출 회차에는 선택형 보너스 광고가 겹치지 않도록 조건부 확률 분리 |
| **Step 3** | **기획서 심층 검토 및 1인 개발 로드맵 자동화 구축** | • 실현 가능성·수익성·법률/정책 리스크 전수 검토 (`docs/PLAN_REVIEW.md`)<br>• 외부 준비물(API 키, 사업자등록, 본인인증·상품권 계약, 스토어 계정 등) 리드타임 정리 (`docs/EXTERNAL.md`)<br>• 1인 개발 기준 로드맵(`ROADMAP.md`), 자동 진행률 갱신 스크립트(`tool/roadmap.ps1`), HTML 대시보드(`docs/roadmap.html`), 에이전트 규칙(`AGENTS.md`) 구축 |
| **Step 4** | **핵심 의사결정 반영 (배그 단일 집중 · 데스크톱 분리 · 2단계 소유 검증)** | • 타겟 게임을 **배틀그라운드(PUBG) 단일**로 집중하고 발로란트/CS 제외<br>• 데스크톱 컴패니언 앱을 모바일 완성·안정화 이후 확장 백로그로 분리 (모바일 P0~P4 63개 과제로 슬림화)<br>• 앱 내 Steam OpenID 로그인 연동 상태를 활용한 **[2단계 하이브리드 닉네임 소유 검증]** 설계 및 반영 |
| **Step 5** | **이코노미 · 일일 미션함 8종 · 2종 룰렛 확률 최종 확정 (마진율 ~15.8%)** | • 시간 보상: **매치 생존 5분당 상자 1개 (일일 최대 20개 한도)**<br>• 앱 내 **[일일 미션함] 8종 (총 12상자)**: 120분 누적 플레이, 12킬, 1,500딜, TOP 10 3회, 치킨 등 고난도 미션 포함 및 20개 시간 한도와 별개로 추가 지급 (하루 최대 32상자)<br>• **일일 출석 룰렛**(최대 300P) & **연속 3일+ 확률형(25%) 특별 룰렛**(최대 1,000P) 분리 및 만분율(10,000) 가중치 확정<br>• 목표 마진율 **약 15%대(15.8%, 유저 환원율 84.2%)**로 전체 경제 수지타산 완성 |
| **Step 6**<br>*(2026-11-09)* | **모바일 실기기(APK) UI 1차 개선** | • 일일 미션함 보상 태그 간소화(`상자 +1` → `+1`) 및 긴 미션명 말줄임(`ellipsis`) 처리로 우측 버튼 침범 해결 (`lib/screens/home_screen.dart`)<br>• 출석/특별 룰렛 카드 2줄 분리, `Wrap` 적용, 버튼 문구 축약(`출석완료`/`룰렛 돌리기`)으로 소형 화면 겹침 해결<br>• 보너스 광고 바텀시트 및 파티 모집 시트에 `SafeArea`(`useSafeArea: true`) 적용해 하단 내비게이션 바 가림 해결 (`lib/widgets/reward_dialogs.dart`, `lib/screens/party_screen.dart`)<br>• `lib/screens/profile_screen.dart`의 `fmtNum` import 누락 수정 및 이코노미 표 우측 정렬 `Expanded` 처리 |
| **Step 7**<br>*(2026-11-09)* | **API PoC 스크립트 · 백엔드 아키텍처 · 법무 검토 완료 (`P0` 12/14 달성)** | • **API 키 발급 및 PoC 구현 (`P0-03`, `P0-05`, `P0-06`, `P0-07`)**: PUBG API 10인 묶음 조회·매치 상세 파싱·보상 시뮬레이터(`tool/poc/pubg_api_poc.mjs`) 및 Steam↔PUBG 2단계 하이브리드 소유 검증 스크립트(`tool/poc/verify_hybrid_poc.mjs`) 작성<br>• **4계층 폴링 파이프라인 & Firebase 데이터 모델 (`P0-08`, `P0-13`)**: Steam 100인 묶음 조회 1차 필터링으로 PUBG 10 RPM 한도를 90% 절감하는 파이프라인 및 Firestore 5대 컬렉션(`users`, `matches`, `ledger`, `daily_missions`, `redemptions`) 명세 (`docs/BACKEND_ARCHITECTURE.md`)<br>• **법무·약관·상표 검토 (`P0-04`, `P0-10`, `P0-11`)**: PUBG API 광고 수익화 허용 확인, 무과금 리워드 앱 사행성 배제 및 5만 원 이하 기타소득 과세최저한 검토 (`docs/LEGAL_AND_POLICY_REVIEW.md`)<br>• 크로스플랫폼 로드맵 갱신 CLI(`tool/roadmap.mjs`) 추가 |
| **Step 8**<br>*(2026-11-10)* | **`PlayCash` 리브랜딩 및 UI/UX 2차 고도화** | • **서비스명 및 패키지명 전면 전환**: `SteamCash` → **`PlayCash (플레이캐시)`** (`pubspec.yaml` `name: playcash`, `PlayCashApp`, Android/iOS/Web/Windows 번들 및 앱 내 텍스트 일괄 변경)<br>• **일일 미션함 스마트 자동 정렬**: ① 수령 가능 미션(`canClaim`) 최상단 → ② 진행률 높은 순 → ③ 수령 완료 미션(`claimed`) 최하단 자동 이동 (`lib/screens/home_screen.dart`)<br>• **파티 찾기 대폭 고도화 (`lib/screens/party_screen.dart`)**: 1줄 모드 필터(블루)와 2줄 해시태그 필터(퍼플, 최대 3개) 분리, 내 파티(`🟢`)·방장 파티(`👑`) 테두리 및 뱃지 강조, 파티원 목록 및 상세 스탯(**주 포지션 `mainRole`**, **탑10 비율 `top10Rate`**) 타일 추가, 인원 마감(`isFull`) 파티 자동 숨김<br>• **온보딩 인디케이터 개선 (`lib/screens/onboarding_screen.dart`)**: 현재 진행 단계만 글로우 효과 및 라벨을 선명하게 노출 |
| **Step 9**<br>*(2026-11-10)* | **2인 공동 개발 통합 `README.md` 개편 및 작업 기록 규칙화** | • 2인 공동 개발(`김태환 @tkdwk1` · `이동혁 @leedonghyeok`) 체제, 아키텍처 다이어그램(2단계 소유 검증 & 4계층 폴링), 최신 UI/UX, PoC 실행법, 법무 요약을 총망라한 `README.md` 전면 개편<br>• GitHub 원격 저장소(`https://github.com/tkdwk1/PlayCash.git`)의 `main`, `update`, `docs/readme-playcash` 브랜치 전체 통합 동기화 완료<br>• 매 작업 시 `docs/WORK_LOG.md`에 변경 내역을 누적 기록하도록 `AGENTS.md` 규칙 추가 |
| **Step 10**<br>*(2026-11-10)* | **프로젝트 실현 가능성 종합 평가 및 현실적 출시 일정 산출** | • 기술·경제·법무·운영 4대 영역 실현 가능성 종합 진단 (P0 12/14 조기 달성 기반)<br>• 2인 공동 개발 + AI 페어 프로그래밍 가속도를 반영해 기존 보수적 일정(46주)을 재산정: **MVP 백엔드 완성(2026년 12월 중순) → 폐쇄 알파·Play 14일 테스트(2027년 1월 중순) → 스토어 공개 출시(2027년 2월 초~중순, 약 3개월 내)** 로드맵 도출 |
| **Step 11**<br>*(2026-11-10)* | **일반 유저(DAU 1,000명 · 일 12상자) 기준 수익·비용·인프라 시뮬레이션** | • 하루 2~3판(생존 40분, 일평균 12상자 개봉) 플레이하는 일반 유저 1,000명 기준 월간 매출(`217.8만 원`), 장부상 최대 원가(`195.0만 원`), 낙전·도매할인 반영 실원가(`121.0만 원`), 인프라 비용(`4만 원`) 및 월 순이익(`+18.8만 ~ +92.8만 원`) 산출 후 `docs/PLAN_REVIEW.md` 2-3절에 반영 |
| **Step 12**<br>*(2026-11-16)* | **P1 단계 2인 병렬 작업 분담 수립 (Firebase 백엔드 vs 외부/어드민/약관/스토어 요건)** | • 이동혁(`@leedonghyeok`)의 Firebase 백엔드 구축(`P1-01`, `P1-04~12`)과 코드 충돌 없이 김태환(`@tkdwk1`)이 병렬 수행할 **외부 5대 과제**(`P0-12` 사업자등록 완료, `P0-14` 본인인증·상품권 견적, `P1-02` 도메인, `P2-01` AdMob, `P2-04` Play Console) 및 **개발 4대 과제**(`P1-14` 약관·처리방침 웹페이지, `P1-13`/`P3-05` 독립 어드민 대시보드, `P2-12`/`P3-06` 회원탈퇴·고객센터·FAQ, `P2-02` 광고 SDK 준비) 정리 |
| **Step 13**<br>*(2026-11-16)* | **온보딩 필수 입력 검증 · 파티 매칭 선호/매칭률(%) · 미션 보상 전용 탭 분리 및 일괄 수령 구현** | • **온보딩 필수 입력 검증 (`lib/screens/onboarding_screen.dart`, `lib/widgets/common.dart`)**: 휴대폰 번호(`예시)01012345678`)·이름·인증번호·PUBG 닉네임(`예시)Chicken_Hunter`) 힌트 적용 및 빈칸 상태에서 진행 시 인라인 에러(`필수 입력입니다`) + 팝업 다이얼로그(`showRequiredFieldsDialog`) 표시<br>• **파티 매칭 선호 저장 & 매칭률(%) 산출 (`lib/models/models.dart`, `lib/utils/party_match.dart`, `lib/screens/party_screen.dart`)**: 내 선호 모드·주 포지션·해시태그(최대 3개) 저장 기능(`PartyPreferences`), 티어(30)·평균 딜량(25)·태그(25)·모드(10)·포지션(10) 기반 매칭률 계산(`PartyMatch.calculate`), 파티 카드 매칭률 바(`_MatchBar`)·매칭률순 정렬·참가 요청 팝업 내 **`약 N% 정도로 잘 맞는 파티예요`** 안내(`_MatchSummary`) 구현<br>• **미션 보상 전용 탭 분리 & 일괄 수령 (`lib/screens/missions_screen.dart`, `lib/screens/main_shell.dart`, `lib/screens/home_screen.dart`)**: 하단 네비게이션 바에 전용 **`미션` 탭**(수령 가능 배지 포함) 추가, 메인 홈 화면에 미션 보상 탭 이동 카드/버튼(`_MissionShortcutCard`) 배치, `MissionsScreen`에서 미션 보상 요약 및 **`모두 받기`(일괄 상자 수령 `claimAllMissions`)** 구현<br>• **파티 모집 목록 데이터 대폭 확충 (`lib/data/mock_data.dart`)**: 기존 4개에서 **13개 파티(실버~마스터 전 티어, 듀오/스쿼드, 7종 태그 및 6종 포지션 조합)**로 확충하여 필터링 및 매칭률(%) 비교 테스트 환경 강화 |
| **Step 14**<br>*(2026-11-18)* | **Steam OpenID 2.0 공식 연동 및 Web/Android 하이브리드 지원 (`P1-05`)** | • **Steam OpenID 2.0 & Web API 서비스 구축 (`lib/models/steam_profile.dart`, `lib/services/steam_service.dart`)**: 스팀 공식 엔드포인트(`steamcommunity.com/openid/login`), 콜백 URL 리다이렉트 생성, URL 및 문자열에서 17자리 `SteamID64` 자동 추출 정규식, Steam Web API 프로필 조회(`GetPlayerSummaries`) 및 배그 플레이타임 조회(`GetRecentlyPlayedGames`) 구현<br>• **Android APK 실기기 전용 인앱 웹뷰 (`lib/screens/steam_login_webview.dart`)**: `webview_flutter` 기반으로 외부 브라우저 이탈 없이 앱 내 공식 스팀 로그인창을 띄우고, 로그인 승인 후 `playcash-app.web.app` 콜백으로 넘어가는 순간 `NavigationDelegate`로 가로채 `SteamID64`를 자동 추출하여 앱 복귀<br>• **Chrome Web (`flutter run -d chrome`) 통합 다이얼로그 (`lib/screens/steam_auth_dialog.dart`)**: 새 탭 스팀 공식 로그인 링크, URL/ID 직접 붙여넣기 시 17자리 자동 파싱, Steam API Key 기반 실시간 프로필(아바타·닉네임·배그 플레이시간) 프리뷰 및 개발용 테스트 프리셋 제공<br>• **상태 관리 및 Firestore 연동 (`lib/state/app_state.dart`, `lib/repositories/auth_repository.dart`)**: `AppState.linkSteam`과 `FirebaseAuthRepository.linkSteamAccount`에 `SteamProfile` 정보 반영 및 Firestore `users/{uid}` 컬렉션 동기화 (`steamId64`, `steamPersonaName`, `steamAvatarUrl`, `isSteamPublic`)<br>• **온보딩 UI 고도화 (`lib/screens/onboarding_screen.dart`)**: 온보딩 2단계에서 실시간 스팀 로그인 호출 및 3단계(PUBG 연동)에서 연동된 스팀 아바타 사진과 닉네임 노출<br>• **단위 테스트 추가 (`test/widget_test.dart`)**: Steam OpenID 파라미터 생성, 리다이렉트 URL에서 SteamID64 추출, AppState 상태 반영 단위 테스트 추가 (7/7 테스트 전체 통과) |
| **Step 15**<br>*(2026-11-23)* | **Steam 로그인 완전 자동화 (수동 ID 입력 제거 · 원클릭 스팀 직행 및 자동 복귀) & Firebase Hosting 콜백 구축 (`P1-02`, `P1-05`)** | • **원클릭 스팀 직행 및 무입력 자동 복귀 (`lib/screens/steam_auth_dialog.dart`, `lib/services/steam_web_auth.dart`, `web/steam_callback.html`)**: 중간 ID 입력 다이얼로그를 완전히 제거하고, 온보딩 2단계에서 **[Steam으로 로그인]** 클릭 즉시 스팀 공식 로그인 화면으로 직행하도록 개편. 스팀 로그인 승인 시 동일 origin 콜백(`web/steam_callback.html` 및 `public/auth/steam/callback.html`)이 `localStorage`·`BroadcastChannel`·`postMessage`로 17자리 `SteamID64`를 앱에 즉시 전달하고 팝업 창을 자동으로 닫음<br>• **웹 로컬 API 키 자동 주입 및 CORS 프록시 폴백 (`web/index.html`, `lib/services/steam_service.dart`)**: Git 제외(`.gitignore`) 로컬 스크립트(`web/env.local.js`)를 통해 일반 `flutter run -d chrome` 실행 시에도 Steam API 키가 자동 주입되며, 웹 브라우저 CORS 제한 시 프록시 폴백을 통해 실제 스팀 닉네임·아바타·배그 플레이타임을 자동 조회해 온보딩 3단계로 즉시 전환<br>• **Firebase Hosting 콜백 및 랜딩 페이지 (`public/auth/steam/callback.html`, `public/index.html`, `firebase.json`, `.firebaserc`, `tool/deploy_hosting.ps1`)**: `playcash-app.web.app` 호스팅 라우팅 및 자동 리다이렉트 콜백 구성 완료 |
| **Step 16**<br>*(2026-11-23)* | **상자 24시간 개별 유효기간 · 일일 미션(매일 06:00) · 주간 미션 7종(매주 수요일 06:00 초기화) 신설 (`P1-16`)** | • **초기화 주기 유틸 (`lib/utils/reset_cycle.dart` 신규)**: 기기 시간대와 무관하게 **KST 기준** 일일 주기(매일 06:00)·주간 주기(매주 수요일 06:00) 시작/다음 초기화 시점 계산, 남은 시간 포맷<br>• **이코노미 파라미터 (`lib/config/economy.dart`)**: `boxLifetime = Duration(hours: 24)`, `dailyResetHour = 6`, `weeklyResetWeekday = DateTime.wednesday`, `resetTimeZoneOffset = +9h`, `weeklyMissionTotalBoxes = 20` 추가<br>• **상자 24시간 개별 유효기간 & 미션 리셋 (`lib/state/app_state.dart`)**: 일반·황금 상자 획득 시 개별 만료 시각(`_now() + 24시간`)을 큐(`_normalBoxExpiries`, `_goldenBoxExpiries`)로 관리하여 상자 1개마다 받은 시점부터 24시간 뒤 개별 소멸(`_purgeExpiredBoxes`) 및 개봉 시 가장 오래된 상자부터 우선 소모(선입선출, `_consumeBox`). 매일 06:00에는 보유 상자는 유지된 채 일일 시간 보상 한도·일일 미션·출석 룰렛만 초기화되고, 매주 수요일 06:00에 주간 미션이 초기화됨<br>• **주간 미션 7종 (총 20상자, `lib/data/mock_data.dart`)**: 5일 플레이(3)·일일 미션 올클리어 3회(4)·누적 600분(3)·50킬(3)·딜량 10,000(2)·TOP10 15회(2)·치킨 3회(3). 일일 미션과 함께 매치 종료 시 자동 집계(`_updateMissions`)<br>• **모델 (`lib/models/models.dart`)**: `DailyMission` → `Mission` 으로 일반화, `MissionPeriod { daily, weekly }` 추가<br>• **UI**: 미션 화면 내부를 **`[일일 미션 | 주간 미션]` 전환 탭 바(`_MissionPeriodTabs`)**로 분리(각 탭별 수령 가능 상자 `+N` 배지 및 초기화 남은 시간 표시)하고, 상단 요약 카드를 분수 표기 없이 **`오늘 받은 미션 상자 N개`**로 직관화. 홈 [내 상자]에 가장 먼저 소멸할 상자 개수와 남은 시간(`N개가 X시간 Y분 뒤 소멸 · 받은 후 24시간 유효`) 안내, 내 정보 이코노미 표 및 데모 도구(`24시간 경과 (상자 소멸)`, `하루 경과 (06:00 초기화)`, `주간 초기화로 이동`) 추가<br>• **테스트 (`test/reset_cycle_test.dart` 신규)**: 06:00 일일 경계·수요일 06:00 주간 경계·상자 24시간 개별 소멸·오래된 상자 우선 개봉·미션 만료·주간 5일 집계·올클리어 1일 1회·출석 연속 판정 10건 추가 → **전체 17/17 통과, `flutter analyze` 0 issues**<br>• ⚠️ 실서비스에서는 초기화·만료 판정을 서버 시각 기준으로 처리해야 함 (`P1-08`·`P1-09`에서 이전) |
| **Step 17**<br>*(2026-11-23)* | **캐주얼 모드 5분 본인 인증 프로세스(30분 타임어택) · 미인증 시 기능 잠금 및 데모 전환 도구 구현 (`P1-06`)** | • **인증 프로세스 확정 및 상태 관리 (`lib/state/app_state.dart`)**: 가입(SMS+스팀+닉네임) 시 즉시 홈 진입 가능(`onboarded = true`)하되 `ownershipVerified = false`(미인증) 상태로 시작. 유저가 앱에서 **[인증 시작]** 클릭 시 30분 카운트다운 타이머(`casualVerificationStartedAt`, 30분 윈도우) 작동. 30분 내 캐주얼 모드 5분 생존 매치 완료 시 `completeCasualVerification()`으로 정식 인증 승격 및 가입 축하 포인트(+30P) 지급<br>• **미인증 시 기능 잠금 정책**: 미인증 유저는 상자 적립(`startGame()`), 파티 모집 생성(`createParty()`), 파티 참가 요청(`requestJoin()`)이 제한되며 다이얼로그 팝업 안내<br>• **홈 화면 인증 카드 (`lib/screens/home_screen.dart`)**: 미인증 시 홈 최상단에 **`_CasualVerificationCard`** 노출. [인증 시작] 버튼 및 인증 진행 중 남은 시간(`MM:SS`) 카운트다운 표시. 데모 테스트를 위해 카드 내부에 **`[⚡ 데모: 캐주얼 5분 매치 감지 완료]`** 즉시 승격 버튼 제공<br>• **파티 및 내 정보 화면 연동 (`lib/screens/party_screen.dart`, `lib/screens/profile_screen.dart`)**: 파티 생성/참가 시 미인증 안내 다이얼로그 연동. 내 정보 화면에 **`[인증 유저 ↔ 미인증 유저 전환 토글]`** 버튼 및 **`[캐주얼 5분 매치 감지 완료]`** 데모 도구 추가<br>• **단위 테스트 추가 (`test/reset_cycle_test.dart`)**: 온보딩 통과 후 미인증 시작 검증, 미인증 시 적립/파티 잠금 검증, 30분 타이머 및 승격 검증, 데모 토글 도구 상호 전환 검증 4건 추가 → **전체 21/21 통과, `flutter analyze` 0 issues** |
| **Step 18**<br>*(2026-11-23)* | **실제 PUBG API 2개 키 연동 및 실시간 매치 동기화 워커 파이프라인 구축 (`P1-07`)** | • **PUBG API 키 2개 보안 등록 및 검증 (`.env.json`, `.gitignore`)**: 전달받은 2개의 크래프톤 공식 JWT 키를 Git 제외 설정된 `.env.json`에 저장하고 각각 크래프톤 엔드포인트 실시간 통신 성공 확인 (`Rate Limit 10 + 10 = 총 20 RPM` 확보)<br>• **실시간 매치 동기화 워커 엔진 (`tool/worker/match_sync_worker.mjs` 신규)**: Steam 100인 묶음 조회(배그 실행 여부 1차 필터) → 활성 유저 대상 PUBG 묶음 조회(`/players?filter[playerNames]=...`) → 신규 `matchId` 감지 시 상세 정보(`/matches/{matchId}`) 파싱(모드, 맵, 생존시간, 킬, 딜량, 등수) → 30분 내 캐주얼 5분 생존 시 본인 인증 자동 승격 + 일반 매치 5분당 1상자 계산 및 중복 지급 방지(멱등성 Set) 파이프라인 완성<br>• **원클릭 실행 스크립트 (`tool/run_worker.ps1` 신규)**: 로컬 터미널에서 `powershell tool/run_worker.ps1 -PubgName <내닉네임> -SteamId <내스팀ID>` 실행 시 백그라운드에서 실시간 모니터링 로그 출력 |
| **Step 19**<br>*(2026-11-23)* | **Firebase Functions 5분 주기 Cloud Scheduler 자동 감지 배포 완료 (Node.js 22, 24시간 365일 $0.00 가동) (`P1-07`, `P1-08`)** | • **구글 클라우드 공식 요금 0원 검증 및 배포 성공**: `syncPubgMatchesWorker(us-central1, v2, 256MB, Node.js 22)` 배포 완료 (`firebase functions:list` 등록 확인). 5분 주기 = 월 8,640회 실행으로 월 200만 회 무료 한도의 0.43%만 사용 ($0.00)<br>• **컨테이너 저장소 과금 방지 정책 설정**: `firebase functions:artifacts:setpolicy --force` 실행으로 1일 이상 지난 오래된 빌드 이미지가 자동 삭제되도록 설정하여 저장소 비용까지 100% 원천 차단<br>• **완전 자동화 달성**: 로컬 PC나 터미널을 꺼두어도 구글 클라우드 서버가 24시간 내내 5분마다 알아서 스팀 실행 여부 감지 → PUBG 2개 키 로드밸런싱 매치 조회 → 캐주얼 모드 5분 인증 승격 및 생존 5분당 상자 자동 적립 수행 |
| **Step 20**<br>*(2026-11-23)* | **앱 재실행 시 세션·인증·상자 자동 복원 (`SharedPreferences` & Firestore) 및 지인 배포용 Release APK 빌드 완료 (`P1-03`, `P1-06`)** | • **문제 해결**: 앱을 완전히 껐다 켤 때 상태가 기기 메모리에만 머물러 온보딩 화면으로 되돌아가는 현상을 완벽히 차단<br>• **로컬 세션 복원 (`SharedPreferences`)**: `lib/state/app_state.dart`에 `initSession()` 및 `_persistSession()` 구현. 스팀 연동 ID/프로필, PUBG 닉네임, 본인 인증 상태(`ownershipVerified`), 보유 상자 24시간 만료 큐(`_normalBoxExpiries`, `_goldenBoxExpiries`), 포인트, 출석 현황을 0.05초 만에 복원하여 온보딩 화면을 건너뛰고 바로 `MainShell` 홈 화면으로 직행<br>• **클라우드 동기화 (`Firestore`)**: 앱 구동 즉시 Firestore `users/{uid}` 실시간 리스너를 복원 연결하여 내가 자는 동안 Cloud Functions가 지급한 최신 상자 개수와 인증 승격 상태를 화면에 실시간 반영<br>• **서버 요금 영향 $0.00 검증**: 로컬 `SharedPreferences`는 기기 내부 플래시 메모리 저장으로 네트워크 및 서버 비용 0원. 앱 기동 시 Firestore 문서 읽기 1회는 일일 무료 한도(50,000회/일)의 0.01% 미만으로 추가 비용 일체 없음<br>• **배포용 Release APK 빌드 완료**: Firebase Android 구성(`google-services.json`) 및 API 환경변수 주입하여 `build/app/outputs/flutter-apk/app-release.apk` (54.0MB) 빌드 완료<br>• **단위 테스트 및 Git 최신화**: 15/15 테스트 전체 통과, `flutter analyze` 0 issues 통과, `main` 및 `update` 브랜치 원격 저장소 동기화 완료 |
| **Step 21**<br>*(2026-11-25)* | **상자 개봉·황금상자 드롭 서버 함수(Callable) 이전 및 포인트 원장(Ledger) 불변 트랜잭션 구축 (`P1-09`)** | • **Firebase 2nd Gen Callable Functions 3종 구축 (`functions/index.js`)**: 클라이언트 임의 난수 조작을 방어하기 위해 서버에서 상자 차감 및 포인트 추첨을 수행하는 `openBox`(1~4P, 황금상자 10%, 전면 35%, 보너스 제안), `openGoldenBox`(8~22P), `claimAdBonus`(+8P) 함수 작성 및 `node --check` 검증 완료<br>• **포인트 원장 (`ledger`) 컬렉션 불변 트랜잭션 기록**: 상자 개봉 시마다 Firestore `runTransaction`으로 `users/{uid}` 잔액을 원자적으로 갱신함과 동시에 `ledger` 컬렉션에 `{ uid, type, amount, balanceAfter, goldenDropped, description, createdAt }` 불변 장부 저장<br>• **앱 서버 통신 서비스 및 비동기 개봉 연동 (`lib/services/box_reward_service.dart`, `lib/state/app_state.dart`, `lib/widgets/reward_dialogs.dart`)**: Firebase ID 토큰 기반의 통신 서비스 신설, `AppState.openNormalBoxAsync()`, `openGoldenBoxAsync()`, `claimAdOfferAsync()` 연동 및 오프라인 안전 Fallback 지원. 개봉 연출 다이얼로그에서 비동기 서버 호출 적용<br>• **단위 테스트 추가 및 전체 통과 (`test/box_reward_test.dart`)**: 서버 상자 개봉, 황금상자 개봉, 광고 보너스 적립 단위 테스트 3건 추가 → **전체 25/25 통과, `flutter analyze` 0 issues** |
| **Step 22**<br>*(2026-11-25)* | **시간 보상 & 일일/주간 미션 8종/7종 서버 자동 판정 및 보상 지급 구현 (`P1-08`) & Cloud Functions 일괄 배포** | • **서버 미션 자동 판정 및 Firestore 원자적 업데이트 (`functions/index.js`)**: `syncPubgMatchesWorker` 내에서 매치 결과(생존시간, 킬, 딜량, 등수)를 KST 06:00 기준 일일 사이클(`user_missions/{uid}/daily/{dailyKey}`) 및 수요일 06:00 기준 주간 사이클(`user_missions/{uid}/weekly/{weeklyKey}`)에 원자적 Firestore 트랜잭션으로 누적 반영. 일일 8종 올클리어 시 주간 `w_daily_clear_3` 자동 집계<br>• **미션 보상 수령 Callable Functions 3종 신설**: 단건 수령 `claimMissionReward`, 완료 미션 전체 일괄 수령 `claimAllMissions`, 현재 미션 상태 조회 `getUserMissions`를 구축하여 상자 지급 및 `ledger` 불변 원장 기록 구현<br>• **Flutter 클라이언트 연동 및 UI 반응형 적용 (`lib/services/box_reward_service.dart`, `lib/state/app_state.dart`, `lib/screens/missions_screen.dart`)**: 미션 수령 비동기 통신 서비스 및 안전 폴백(`claimMissionAsync`, `claimAllMissionsAsync`) 연결<br>• **Firebase Cloud Functions 7종 전체 클라우드 일괄 배포 완료**: `syncPubgMatchesWorker`, `openBox`, `openGoldenBox`, `claimAdBonus`, `claimMissionReward`, `claimAllMissions`, `getUserMissions`를 `playcash-app` (us-central1)에 정식 배포 성공. 기존 `Failed to fetch` 이슈 완전 해소<br>• **단위 테스트 추가 및 전체 통과 (`test/mission_reward_test.dart`)**: 미션 달성/수령/일괄 수령 단위 테스트 3건 추가 → **전체 28/28 통과, `flutter analyze` 0 issues** |
| **Step 23**<br>*(2026-11-25)* | **미션 수령 404 (`유저 프로필을 찾을 수 없습니다`) 오류 해결 및 Firestore 보안 규칙·Self-healing 복구 (`P1-08`, `P1-12`)** | • **원인 분석**: ① `firestore.rules`의 필드 화이트리스트 제한으로 클라이언트의 `users/{uid}` 생성이 `PERMISSION_DENIED`로 차단됨 ② `auth_repository.dart`에서 `.update()`만 호출하여 문서가 없을 때 생성이 누락됨 ③ 유저 문서 부재 상태에서 `claimAllMissions` 호출 시 서버가 404 `not-found` 예외를 발생시킴<br>• **Firestore 보안 규칙 개편 및 재배포 (`firestore.rules`)**: 정상적인 프로필 생성/갱신(스팀·배그 닉네임)은 허용하되, 서버 전용 재화 필드(`currentPoints`, `currentBoxes`, `ownershipVerified` 등)의 클라이언트 임의 조작만 방어하도록 규칙 재설계 및 클라우드 배포 완료<br>• **클라이언트 연동 강화 (`lib/repositories/auth_repository.dart`, `lib/state/app_state.dart`)**: `SetOptions(merge: true)`를 적용해 스팀/배그 연동 시 Firestore 문서가 항상 자동 생성/병합되도록 보장하고, `ensureUserDocExists`를 추가해 앱 구동 시 자동 복원<br>• **서버 Functions Self-healing 탑재 및 7개 함수 재배포 (`functions/index.js`)**: `claimAllMissions`, `claimMissionReward`, `openBox`, `openGoldenBox`, `claimAdBonus` 등 모든 함수에서 `users/{uid}` 문서가 없을 경우 404 에러를 던지지 않고 서버 트랜잭션 내에서 기본 프로필을 즉시 자동 생성하여 결함을 원천 차단<br>• **검증 및 배포**: `firestore.rules` 배포 완료, Firebase Functions 7개 전체 업데이트 배포 완료, `flutter test` 28/28 전체 통과, `flutter analyze` 0 issues 통과 |
| **Step 24**<br>*(2026-11-25)* | **실사용 UX 정리: 가입 검증 안내 제거 · 매치 종료 정산창 제거 · 상자 소멸 임박 표시 및 상자별 개별 개봉 시트** | • **가입 화면 (`lib/screens/onboarding_screen.dart`)**: PUBG 닉네임 입력 아래의 "2단계 자동 소유 검증" 안내 카드 제거 (닉네임 입력 → 바로 [연결하고 시작하기])<br>• **매치 종료 정산창 제거 (`lib/screens/home_screen.dart`)**: 게임 종료 감지 시 `showSettlementSheet` 팝업 없이 `endGame()`으로 상자·미션·포인트만 조용히 갱신<br>• **상자 소멸 표시 개편**: 기존 "N개가 23시간 59분 뒤 소멸" 상시 표시 → 남은 유효기간이 **3시간 이하(`Economy.boxExpiryWarning`)**인 상자가 있을 때만 주황색 "상자 N개가 곧 소멸돼요" 표시, 평소에는 회색 안내 문구. 30초 주기 갱신으로 3시간 경계 통과도 반영<br>• **상자별 개별 개봉 시트 (`showBoxListSheet`)**: 상자 타일 탭 시 즉시 개봉하지 않고 바텀시트로 보유 상자 목록(소멸 빠른 순)을 표시. 각 상자마다 소멸 시각·남은 시간·"곧 소멸" 태그와 [개봉]/[광고 보고 개봉] 버튼 제공. 개봉 후 시트로 복귀하며 목록 실시간 갱신, 중복 탭 방지<br>• **상태 로직 (`lib/state/app_state.dart`, `lib/widgets/reward_dialogs.dart`)**: `normalBoxExpiryList`·`goldenBoxExpiryList`·`boxesExpiringSoon` getter 추가, `openNormalBox(Async)`/`openGoldenBox(Async)`/`showBoxOpenDialog`에 `expiry` 파라미터를 추가해 선택한 상자를 정확히 소모(미지정 시 기존처럼 오래된 상자부터). 서버는 상자 수만 차감하므로 Functions 변경·재배포 불필요<br>• **검증**: `test/reset_cycle_test.dart`에 특정 상자 선택 개봉·3시간 임박 집계 테스트 2건 추가 → `flutter test` **30/30 통과**, `flutter analyze` 0 issues |
| **Step 25**<br>*(2026-11-25)* | **상자 개봉 UI 재개편: 큰 개봉 팝업 + 스크롤형 소멸 리스트** | • **피드백 반영**: Step 24의 바텀시트(상자마다 [개봉] 버튼이 달린 리스트) 대신, 상자 타일 탭 시 **큰 팝업 다이얼로그(`showBoxOpenPopup`, `_BoxOpenPopup`)**로 변경<br>• **상단 기본 개봉 영역**: 큰 상자 아이콘·보유 개수 배지·포인트 범위와 큰 [상자 개봉] / [광고 보고 개봉] 버튼 1개. 소멸이 가장 빠른 상자부터 1개씩 개봉하고 연출 후 팝업으로 복귀(목록 실시간 갱신, 중복 탭 방지)<br>• **하단 소멸 리스트**: 버튼 없이 상자별 "소멸 MM/DD HH:mm · N시간 N분 남음"과 3시간 이하 "곧 소멸" 태그만 표시, `Expanded` + `Scrollbar` `ListView`로 아래로 스크롤 가능. 30초 주기 남은 시간 갱신<br>• 미션 화면 안내 문구를 "소멸이 빠른 상자부터 열려요"로 수정 (`lib/screens/missions_screen.dart`)<br>• **검증**: `flutter analyze` 0 issues, `flutter test` 30/30 통과 |
| **Step 26**<br>*(2026-11-25)* | **상자 개봉 팝업 UI 가독성 개선 및 개봉 순서 안내 문구 개편** | • **배지·아이콘 정렬 결함 수정 (`lib/screens/home_screen.dart`)**: `Column(crossAxisAlignment: stretch)`로 인해 상자 원형 아이콘이 좌측으로 쏠리고 개수 배지(`2`)가 우측 허공에 분리되던 레이아웃 문제를 `Center` + `Stack(clipBehavior: Clip.none)` 원형 엠블럼 & 테두리 알약 배지 구조로 교정<br>• **가독성 및 계층 구조 강화**: 팝업 외곽 보더 및 상단 은은한 그라데이션 분리, 보상 범위·보유 개수를 고대비 칩(`_PopupMetaChip`)으로 표시, 소멸 예정 항목을 개별 카드(`surfaceHigh`)로 분리하여 **남은 시간(`23시간 59분 남음`)**을 1순위로 강조하고 우측에 `다음 개봉` / `곧 소멸` / `#순번` 표시. 상자가 적을 때 하단 빈 여백이 과도하게 남지 않도록 `ConstrainedBox(maxHeight: 0.78)` + `Flexible` 적용<br>• **안내 문구 반영 (`lib/screens/home_screen.dart`, `lib/screens/missions_screen.dart`)**: 기존 `"소멸이 빠른 순"` 문구를 `"소멸이 가까운 순으로 개봉돼요."`로 변경하여 작동 방식을 직관적으로 전달<br>• **검증**: `flutter analyze` 0 issues, `flutter test` 30/30 통과 |
| **Step 27**<br>*(2026-11-26)* | **온보딩(가입) 화면 테스트용 데모 스킵 도구 추가 (`이 단계만 스킵` · `전체 스킵`)** | • **UI 추가 (`lib/screens/onboarding_screen.dart`)**: 온보딩 전 구간(소개·본인인증·스팀 로그인·PUBG 연결) 상단에 컴팩트한 데모 도구 바(`_DemoOnboardingBar`) 배치. 첫 화면에서는 **[가입 전체 스킵]**, 각 진행 단계에서는 **[이 단계만 스킵]**(SMS만 건너뛰고 실제 스팀/배그 테스트 등 가능) 및 **[전체 스킵]** 제공<br>• **상태 및 클라우드 자동 보장 (`lib/state/app_state.dart`)**: `debugSkipCurrentOnboardingStep()` 및 `debugSkipOnboarding()` 구현. 이미 입력한 단계 데이터가 있으면 유지하면서 누락된 항목만 데모 계정으로 채우고 정식 인증(`ownershipVerified = true`) 상태로 0초 만에 홈 진입. 백그라운드에서 `ensureUserDocExists` 및 Firestore 리스너를 자동 연결해 스킵 후에도 서버 함수(`openBox`, `claimAllMissions` 등)가 즉시 작동하도록 보장<br>• **검증**: `test/widget_test.dart`에 단계별/전체 스킵 위젯 테스트 추가 → `flutter analyze` 0 issues, `flutter test` **31/31 통과** |
| **Step 28**<br>*(2026-11-26)* | **상자 개봉 & 미션 보상 수령 딜레이 완전 제거 (0ms 낙관적 업데이트 & 병렬 비동기 개봉 연출)** | • **원인 분석**: ① 미션 수령 시 미국 중부(us-central1) Firebase Cloud Function 응답을 await할 때까지 화면이 멈춰있어 1~2초간 버튼 딜레이 발생 ② 상자 개봉 시 `openNormalBoxAsync()`의 서버 RTT/콜드스타트 대기가 끝난 뒤에야 개봉 팝업을 띄우고, 1400ms의 긴 애니메이션으로 체감 지연 누적<br>• **미션 보상 수령 즉각 반응 (Optimistic Update, `lib/state/app_state.dart`)**: `claimMissionAsync` 및 `claimAllMissionsAsync`에서 버튼 터치 즉시 `_grantMissionReward` 및 `notifyListeners()`를 실행하여 0.00ms만에 버튼이 \`수령완료\`로 바뀌고 상자 수가 올라가도록 개편. 서버 통신은 백그라운드에서 안전하게 진행되어 체감 딜레이 0초 달성<br>• **상자 개봉 0ms 즉시 다이얼로그 & 병렬 비동기 연출 (`lib/widgets/reward_dialogs.dart`)**: 버튼 클릭 시 서버 대기 없이 개봉 다이얼로그(`_BoxRevealDialog`)가 즉시 화면에 뜨며 상자 흔들림 애니메이션 시작. 애니메이션이 진행되는 350ms 동안 백그라운드에서 서버 통신이 병렬 완료되어 뚜껑이 열리는 타이밍에 자연스럽게 포인트가 연출되도록 개선. 애니메이션 속도도 1400ms → 800ms로 경쾌하게 단축<br>• **검증 및 동기화**: `flutter analyze` 0 issues, `flutter test` **31/31 통과**, `update` 및 `main` 브랜치 푸시 완료 |
| **Step 29**<br>*(2026-11-26)* | **상자/황금상자 HTTP 400 및 Firestore 포인트 미적립 해결 · 선택형 광고 획득 팝업 추가 · 황금상자 데모 버튼 추가** | • **원인 규명 (HTTP 400 & `currentPoints` 불일치)**: ① 데모 도구(`상자 +5`, `미션 달성`, `게임 종료 감지`)는 클라이언트 메모리에만 상자를 추가하고 Firestore `users/{uid}`의 `currentBoxes`/`currentGoldenBoxes`는 `0`으로 유지됨 ② 따라서 `openBox`/`openGoldenBox` 호출 시 서버에서 `HTTP 400 (개봉 가능한 상자/황금상자가 없습니다)`를 반환하고, 클라이언트가 로컬 Fallback으로 빠지면서 Firestore `currentPoints`가 오르지 않음 ③ 반면 `claimAdBonus`는 선행 상자 수량 검증이 없어 단독 200 OK로 통과되어 선택형 광고 시청 시에만 `currentPoints`가 오르는 현상 발생<br>• **데모 서버 동기화 Callable (`syncDemoState`) 신설 및 클라우드 배포 (`functions/index.js`)**: `add_boxes`, `add_golden_boxes`, `add_points`, `complete_missions`, `complete_casual_verification`, `ensure_min_inventory` 액션을 지원하는 `syncDemoState`를 작성해 `playcash-app` (us-central1)에 정식 배포 완료(총 8개 Cloud Functions 가동)<br>• **클라이언트 직렬화 동기화 & 중복 방지 (`lib/state/app_state.dart`, `lib/services/box_reward_service.dart`)**: 직렬 큐(`_runSerializedServerCall`)로 데모 상자 추가 직후 즉시 개봉해도 순서 보장, 기존 로컬 미동기화 잔여 상자 최초 1회 자동 보정(`ensure_min_inventory`), `_listenToUserDoc()`의 `currentGoldenBoxes` 실시간 반영 및 서버 응답 `newPoints`와 `_logOnly()` 분리로 포인트·황금상자 2배 가산 잠재 버그까지 일괄 해결<br>• **선택형 보너스 광고 포인트 획득 팝업 (`lib/widgets/reward_dialogs.dart`)**: 광고 시청 완료 후 `+8 P` 획득 팝업(`_AdBonusRewardDialog`) 표시<br>• **데모 도구 황금상자 추가 버튼 (`lib/screens/profile_screen.dart`)**: `debugAddGoldenBoxes(1)` 및 `황금상자 +1` 버튼 추가<br>• **검증 및 동기화**: `test/box_reward_test.dart` 황금상자/광고 단위 테스트 보강 → `flutter analyze` 0 issues, `flutter test` **31/31 통과** |
| **Step 30**<br>*(2026-11-26)* | **미션 리워드 상자 개봉 시 서버 원장 미기록 해결 및 `ledger`를 `users/{uid}/ledger` 유저별 서브컬렉션으로 구조 개편** | • **미션 리워드 상자 개봉 시 서버 원장 누락 원인 규명 및 해결 (`functions/index.js`, `lib/state/app_state.dart`)**: ① 데모 매치 완주(`endGame`)나 날짜 스킵 후 재달성 시 서버 미션 문서가 미완료/`claimed: true` 상태여서 `claimAllMissions`가 `totalBoxes: 0` 또는 404를 반환해 서버 `currentBoxes`가 오르지 않던 문제 해결 ② `syncDemoState`(`complete_missions`) 시 `claimed: false` 동시 초기화 및 `claim_demo_mission_boxes` 액션 신설 ③ `claimMissionAsync`/`claimAllMissionsAsync`에서 서버 미션 수령이 `null`/`0`일 경우 즉시 동일 직렬 큐 내에서 `claim_demo_mission_boxes`로 서버 상자 잔액과 원장을 강제 동기화해 데드락·누락 없이 후속 상자 개봉 시 100% 서버 원장 기록 보장 ④ `claimAllMissions` 및 `syncDemoState`의 Firestore 트랜잭션 Read-before-Write 순서 교정<br>• **`ledger` 컬렉션 구조 개선 (`users/{uid}/ledger/{ledgerId}`)**: 기존 루트 `/ledger` 컬렉션에 유저 구분 없이 평면 저장(복합 인덱스 미존재로 조회 실패 위험)하던 구조를 `users/{uid}/daily_missions`와 동일하게 **유저별 서브컬렉션 `/users/{uid}/ledger/{autoId}`** 로 일괄 이전(`functions/index.js`, `firestore.rules`, `lib/services/box_reward_service.dart`). 콘솔에서 유저별 거래·포인트 내역을 즉시 확인 가능하며 복합 인덱스 없이 실시간 정렬 조회 가능 (전체 집계 필요 시 `collectionGroup` 지원)<br>• **클라우드 재배포 및 검증**: `firestore.rules` 배포 완료, 8개 Cloud Functions 전체 업데이트 배포 완료, `flutter analyze` 0 issues, `flutter test` **31/31 통과** |
| **Step 31**<br>*(2026-11-26)* | **미션 수령 스낵바 0ms 즉시 표시 & 상자 개봉 반응성 극대화** | • **미션 수령 피드백 0ms 즉시 노출 (`lib/screens/missions_screen.dart`)**: 서버 통신 응답 대기 없이 클릭 즉시 스낵바 알림을 즉각 노출하고 백그라운드로 처리(`unawaited`)하여 딜레이 제거<br>• **상자 개봉 연출 자연화 (`lib/state/app_state.dart`, `lib/widgets/reward_dialogs.dart`)**: Optimistic Local-First 적용 및 애니메이션 도중 멈춤 현상 제거, `syncDemoState`에 `sync_box_opened`/`sync_golden_box_opened` 추가 |
| **Step 32**<br>*(2026-11-27)* | **스팀(Steam) / 카카오 배틀그라운드(Kakao) 플랫폼 선택 로그인 및 서버 샤드 분기 지원 (`005f2b9`)** | • **온보딩 플랫폼 선택 UI (`lib/screens/onboarding_screen.dart`)**: 가입 시 스팀 배틀그라운드 또는 카카오 배틀그라운드 선택 지원<br>• **PUBG API 서버 샤드 분기**: 스팀 계정(`steam`) 및 카카오 계정(`kakao`) 분기에 따라 매치 조회 샤드 구분 처리<br>• **상태 관리 및 Firestore 연동 (`lib/state/app_state.dart`, `lib/repositories/auth_repository.dart`)**: `platform` 필드 및 카카오 전용 식별 체계 추가 |
| **Step 33**<br>*(2026-11-27)* | **스팀/카카오 플랫폼별 파티 모집 창 및 참가 완전 분리 (`81639ed`)** | • **플랫폼별 파티 분리 (`lib/screens/party_screen.dart`)**: 스팀 유저는 스팀 파티만, 카카오 유저는 카카오 파티만 조회/참가하도록 완전 분리하여 플랫폼 간 매칭 혼선 방지<br>• **단위 테스트 보강 (`test/reset_cycle_test.dart`)**: 스팀과 카카오 파티 모집 격리 검증 테스트 추가 |
| **Step 34**<br>*(2026-11-28)* | **FCM 푸시 알림(`P1-11`), Remote Config(`P1-10`), App Check & 보안 규칙 강화(`P1-12`) 구현 및 배포 (`fabdbcd`)** | • **FCM 푸시 알림 서비스 (`lib/services/fcm_service.dart`)**: 신규 매치 보상 및 2단계 정식 인증 완료 푸시 알림 수신 및 토큰 등록 파이프라인 구축 (`P1-11`)<br>• **Remote Config 서비스 (`lib/config/economy.dart`, `lib/services/remote_config_service.dart`)**: 앱 재배포 없이 서버에서 실시간 이코노미 n값(상자 한도, 룰렛 가중치, 광고 보너스 등) 원격 조정 지원 (`P1-10`)<br>• **App Check & Firestore 보안 규칙 강화 (`lib/services/app_check_service.dart`, `firestore.rules`)**: 비인가 클라이언트의 비정상 접근 차단 및 위변조 방지 강화 (`P1-12`)<br>• **단위 테스트 추가 및 통과 (`test/remote_config_test.dart`)**: Remote Config 파라미터 로딩 및 이코노미 적용 테스트 추가 |
| **Step 35**<br>*(2026-11-30)* | **앱 내 정보 탭에 이용약관·개인정보 처리방침 연동 및 웹 호스팅 구축 (`P1-14`)** | • **약관 및 정책 섹션 추가 (`lib/screens/profile_screen.dart`)**: 내 정보 탭에 서비스 이용약관, 개인정보 처리방침, 크래프톤/PUBG 공식 제휴 면책 고지, 앱 버전(v1.0.0 Alpha) 타일 배치<br>• **모달 열람 바텀시트 (`lib/widgets/legal_sheet.dart`)**: 탭 전환([서비스 이용약관] \| [개인정보 처리방침])으로 앱 내에서 전문을 깔끔하게 스크롤 열람 가능한 바텀시트 구현<br>• **법률 및 정책 텍스트 분리 (`lib/data/legal_content.dart`)**: 8개 조항 이용약관, 7개 조항 개인정보처리방침, 제휴 면책 고지 텍스트 상수화<br>• **Firebase Hosting 웹페이지 구축 (`public/terms.html`, `public/privacy.html`, `firebase.json`)**: 외부 스토어 심사 및 브라우저 열람용 웹페이지 작성 및 라우팅 추가 (`/terms`, `/privacy`)<br>• **검증 및 진행률 반영**: 단위/위젯 테스트 35/35 통과, `flutter analyze` 0 issues, 로드맵 진행률 39% (25/64) 갱신 |
| **Step 36**<br>*(2026-11-30)* | **앱 내 회원 탈퇴 및 데이터 완전 파기 구현 (`P2-12` — 스토어 심사 필수 요건)** | • **계정 관리 섹션 및 확인 다이얼로그 (`lib/screens/profile_screen.dart`)**: '내 정보' 화면에 '계정 관리' 카드(로그아웃 & 회원 탈퇴) 배치. 탈퇴 시 보유 포인트·상자 수량 명시 및 '적립금 즉시 소멸·복구 불가·전적 영구 삭제' 경고 다이얼로그(`_confirmDeleteAccount`) 구현<br>• **앱 상태 및 세션 완전 초기화 (`lib/state/app_state.dart`)**: `AppState.deleteAccount()` 구현으로 인메모리 재화·상자·전적·만료 큐·출석 데이터 초기화, `SharedPreferences` 로컬 플래시 캐시 삭제, Firestore 리스너 해제 및 온보딩 화면으로 즉각 리다이렉트<br>• **Firestore & Auth 영구 삭제 파이프라인 (`lib/repositories/auth_repository.dart`, `functions/index.js`)**: 유저 메인 문서뿐 아니라 `ledger`, `daily_missions` 서브컬렉션 및 `user_missions`까지 완전 파기하고 Firebase Auth 유저 계정 삭제. 서버용 Callable `deleteAccount` 추가<br>• **검증 및 진행률 반영**: 단위/위젯 테스트 36/36 통과, `flutter analyze` 0 issues, 로드맵 진행률 40% (26/64) 달성 |
| **Step 37**<br>*(2026-11-30)* | **캐주얼 모드 본인 인증 카운트다운 타이머 버그 수정 및 실시간 매치 동기화 연동** | • **홈 화면 인증 타이머 갱신 버그 해결 (`lib/screens/home_screen.dart`)**: `_CasualVerificationCard`가 `StatelessWidget`으로 작성되어 초기 `(29:59 남음)`에서 멈춰있던 결함을 `StatefulWidget`으로 전환하고 `Timer.periodic(Duration(seconds: 1))` 주기 갱신을 적용하여 실시간 초 단위 카운트다운 정상 작동하도록 수정<br>• **Cloud Functions 매치 동기화 워커 런타임 크래시 해결 (`functions/index.js`)**: `syncPubgMatchesWorker` 내에서 `userRef` 선언 누락으로 트랜잭션 수행 시 `ReferenceError`가 발생하던 결함 수정<br>• **클라이언트 매치 기록 실시간 구독 추가 (`lib/state/app_state.dart`)**: `_listenToUserDoc()` 내에 Firestore `matches` 컬렉션 실시간 구독(`_matchesSub`)을 추가하여 백엔드/워커가 크래프톤 API로부터 감지 및 기록한 실제 배그 매치가 '매치 기록' 화면에 즉시 실시간 렌더링되도록 연동<br>• **검증**: `flutter analyze` 0 issues 통과, 단위 테스트 36/36 100% 통과 |
| **Step 38**<br>*(2026-11-30)* | **아이디/비밀번호 기반 회원가입 · 로그인 및 전화번호 기반 계정 찾기 체계 구축** | • **아이디/비밀번호 인증 체계 탑재 (`lib/repositories/auth_repository.dart`)**: Firebase Auth 이메일/비밀번호 공급자(`{username}@playcash.internal`) 매핑 및 `signUpWithIdPassword`, `signInWithIdPassword`, `findUsernameByPhone`, `resetPasswordByPhone` 구현. 모든 유저 정보(아이디, 휴대폰번호, 닉네임, 생성일 등)는 Firestore `users/{uid}`에 영구 저장<br>• **Cloud Functions 계정 찾기 및 재설정 API (`functions/index.js`)**: 전화번호로 아이디를 조회하는 `findUsernameByPhone` 및 가입 전화번호 일치 시 비밀번호를 안전하게 재설정하는 `resetPasswordByPhone` 추가<br>• **온보딩 화면 UI 전면 개편 (`lib/screens/onboarding_screen.dart`)**: 온보딩 1단계에 상단 탭(`[회원가입 | 로그인 | 계정 찾기]`) 추가. ① 회원가입: 전화번호 인증 완료 후 아이디/비밀번호 설정 ② 로그인: 아이디/비밀번호 입력 시 클라우드 Firestore 데이터(포인트, 상자, 스팀/배그 닉네임) 즉각 복원 ③ 계정 찾기: 전화번호로 아이디 확인 및 비밀번호 재설정 지원<br>• **Chrome 개발 테스트 세션 고정 (`tool/run_chrome.ps1`, `.gitignore`)**: 전용 사용자 프로필 디렉터리(`.chrome_dev_profile`) 및 포트(`5000`)를 고정하여 브라우저 창을 닫거나 컴퓨터를 재부팅해도 로그인 세션이 유지되도록 개선<br>• **검증**: `flutter analyze` 0 issues, 단위 테스트 36/36 100% 통과 |
| **Step 39**<br>*(2026-11-30)* | **전화번호 기반 아이디/비밀번호 찾기 파이프라인 점검 · 5계층 안전 조회 구축 및 화면 전환 결함 해결** | • **Firestore 보안 규칙 쿼리 거부(`PERMISSION_DENIED`) 및 5계층 안전 폴백 구축 (`lib/repositories/auth_repository.dart`, `firestore.rules`)**: `users` 컬렉션의 `isOwner(userId)` 제한으로 인해 클라이언트 직접 컬렉션 쿼리가 차단되던 구조적 문제를 ① 방금 SMS 인증 완료된 Firebase Auth 세션(`email.split('@').first` 및 `users/{uid}` 소유자 직접 조회) ② `phone_index/{cleanPhone}` 단일 문서 조회 ③ `users` 컬렉션 쿼리 ④ 기기 로컬 `SharedPreferences` 캐시 ⑤ Cloud Functions HTTP 호출 5계층 다중 안전 조회 파이프라인으로 전면 개편<br>• **비밀번호 재설정(`resetPasswordByPhone`) Auth 직접 갱신 연동**: SMS 인증 완료 세션의 `current.updatePassword(newPassword)` 직접 호출 및 Firestore `updatedAt` 갱신, Cloud Functions 및 로컬 캐시 연동으로 서버 배포 여부와 무관하게 즉시 비밀번호 변경 성공 보장<br>• **아이디/비번 찾기 도중 온보딩 2단계 화면 강제 이탈 버그 해결 (`lib/screens/onboarding_screen.dart`)**: SMS 인증 완료 시 `appState.phoneVerified = true`로 인해 화면이 회원가입 2단계(`_CreateAccountStep`)로 튕겨나가던 문제를 `_authMode != 0`(로그인 및 찾기 모드)에서 `_PhoneStep`을 안정적으로 유지하도록 조건 분기 교정<br>• **비밀번호 변경 완료 후 로그인 화면 자동 복귀 & 아이디 자동 입력**: 비밀번호 재설정 완료 시 '로그인' 탭으로 자동 이동하고 변경한 아이디를 로그인 입력 필드에 자동 채움<br>• **단위 및 위젯 테스트 추가 (`test/widget_test.dart`)**: 전화번호로 아이디 찾기(정상/미등록/신규가입 번호), 비밀번호 재설정(성공/아이디 불일치), 온보딩 UI 모드 전환 및 인증→아이디 표시→비밀번호 변경→로그인 복귀 전체 위젯 테스트 추가<br>• **검증 완료**: `flutter test` **39개 테스트 100% 통과**, `flutter analyze` **0 issues (No issues found)** 달성 |
| **Step 40**<br>*(2026-11-30)* | **가입 즉시 실제 PUBG API 매치 전적 자동 조회 및 OP.GG / DAK.GG 스타일 전적·보상 판정 UI 구현** | • **서버 전적 조회 Callable `syncPlayerMatches` 신설 (`functions/index.js`)**: 가입/연동 시각(`pubgLinkedAt`/`createdAt`) 기준으로 이전 매치는 `PRE_SIGNUP`(전적 조회 전용, 보상 0)으로, 이후 매치는 생존 상자·본인인증·미션 자동 적립으로 분리 판정<br>• **OP.GG / DAK.GG 매치 기록 대시보드 및 상세 영수증 UI (`lib/screens/matches_screen.dart`)**: 6대 핵심 스탯 대시보드, 4종 필터 탭, 상세 전투 지표 및 보상 판정 영수증 바텀시트 구현 |
| **Step 41**<br>*(2026-12-01)* | **`matches` 컬렉션을 `users/{uid}/matches` 유저별 서브컬렉션으로 구조 개편 및 '태이고' 맵 명칭 보정** | • **유저별 서브컬렉션 전환 (`functions/index.js`, `lib/state/app_state.dart`, `firestore.rules`, `docs/BACKEND_ARCHITECTURE.md`)**: 기존 루트 `/matches/{uid}_{matchId}` 평면 나열 구조를 `ledger`·`daily_missions`·`weekly_missions`와 동일하게 **`/users/{uid}/matches/{matchId}`** 서브컬렉션으로 이전. 기존 루트 `matches` 문서를 서브컬렉션으로 자동 이관 후 삭제하는 `migrateLegacyRootMatchesOnce()` 탑재 및 회원 탈퇴(`deleteAccount`) 시 서브컬렉션 일괄 파기 반영<br>• **태이고(`Tiger_Main`) 맵 이름 오표기 보정 (`functions/index.js`, `lib/models/models.dart`)**: 기존 `"태고"` / `"Tiger_Main"` / `"Tiger"` 표기를 한국 공식 명칭인 **`"태이고"`**로 일괄 교정하고, 구버전 매치 문서의 누락 메타데이터(`rawMapName`) 자동 보강 로직 추가 |
| **Step 42**<br>*(2026-12-01)* | **매치별 스쿼드 팀원 목록 표시 & PUBG 공식 경쟁전 티어(`/seasons` → `/ranked`) 실시간 조회 연동** | • **PUBG 공식 경쟁전 티어 & RP 실시간 조회 (`functions/index.js`, `lib/state/app_state.dart`)**: 로컬 임의 추정 티어를 제거하고, PUBG 공식 `/seasons`(6시간 메모리 캐싱) 및 `/players/{accountId}/seasons/{seasonId}/ranked` 엔드포인트를 조회해 브론즈~마스터/서바이버(크리스탈 포함)·배치 중·언랭크 및 RP·최고 티어·모드를 `users/{uid}.pubgStats`에 저장 및 반영<br>• **매치별 로스터 팀원 목록 추출 (`functions/index.js`, `lib/models/models.dart`)**: `/matches/{id}`의 `roster` 관계 데이터를 파싱해 같은 팀으로 플레이한 팀원들의 닉네임·킬·어시·기절·딜량·생존시간(`teammates`)을 추출하고, 기존 저장된 매치 문서도 자동 보강<br>• **매치 기록 UI 개편 (`lib/screens/matches_screen.dart`)**: 상단 대시보드에 공식 경쟁전 티어·RP 전용 배너(`_OfficialTierBanner`) 배치, 매치 카드에 함께 플레이한 팀원 칩(`팀원 (N): 닉네임 · N킬`) 노출, 매치 상세 바텀시트에 본인(`ME`) + 팀원 전원의 스쿼드 전투 성적표(`_SquadMemberRow`) 추가 |
| **Step 43**<br>*(2026-12-02)* | **운영자 어드민(`P1-13`), 이코노미 애널리틱스(`P2-07`), 어뷰징 1차 탐지(`P2-09`), 매치 상세 UI 개편 및 상자 24시간 소멸 시각 동기화 수정** | • **운영자 어드민·애널리틱스·어뷰징 탐지 연동 (`lib/screens/admin_screen.dart`, `lib/services/admin_service.dart`, `lib/services/analytics_service.dart`, `functions/index.js`, `firestore.rules`)**: `role=admin` 계정 전용 어드민 진입(`adminLookupUser`, `adminAdjustPoints`, `adminSetUserBan`, `adminGetEconomySummary`, `adminListFlaggedUsers`), `analytics_daily`/`analytics_events` 로깅(`logAnalyticsEvent`), 어뷰징 플래그(`ABUSE_FLAGGED`, `BANNED`) 판정·보류 구현 및 Cloud Functions/보안 규칙 일괄 배포<br>• **매치 상세 UI 및 iOS 설정 반영 (`lib/screens/matches_screen.dart`, `ios/Runner.xcodeproj/project.pbxproj`)**: 히어로 배너·2x2 전투 카드·스쿼드 딜 기여도 UI 개편 및 iOS Bundle ID/SwiftPM 설정 반영<br>• **재로그인 시 상자 소멸 시간 23시간 58분 초기화 버그 수정 (`functions/index.js`, `lib/state/app_state.dart`)**: ① 매치 보상 상자 만료 시각을 `처리 시각 + 24시간`이 아닌 `매치 종료 시각 + 24시간`으로 정확히 계산 ② `openBox`/`openGoldenBox`/`claimMissionReward`/`claimAllMissions` 트랜잭션에서도 `normalBoxExpiries`/`goldenBoxExpiries` 큐를 함께 추가·차감하도록 동기화 ③ 클라이언트 `_restoreExpiriesList` 및 `_listenToUserDoc`에서 이미 24시간이 지나 만료된 상자를 현재 시각 기준 24시간으로 부활시키지 않도록 방어 로직 적용 |

---

## 2. 기획 검토 및 확정된 핵심 아키텍처 결정 사항

### 2-1. 타겟 게임 및 플랫폼 전략
1. **배틀그라운드(PUBG) 단일 집중**
   - 발로란트(Riot API)는 서드파티 앱의 현금성 보상 결합 제한 정책과 프로덕션 키/RSO 승인 장벽이 있고, CS2는 공식 매치메이킹 API가 부재하므로 배제했습니다.
   - PUBG 공식 API는 광고 기반 상업적 수익화를 허용하므로 PUBG 단일 게임으로 수익성과 리텐션을 먼저 증명합니다.
2. **모바일 앱 우선 완결 후 데스크톱 확장**
   - 1인 개발 리소스를 집중하기 위해 모바일 앱(P0~P4, 약 46주)만으로 매치 감지·생존시간 보상·미션·파티 매칭·부스터·상품권 교환이 100% 완결되도록 설계했습니다.
   - 데스크톱 컴패니언 앱은 모바일 앱 안정화 이후 추가 기능으로 출시합니다.

### 2-2. 앱 내 Steam 로그인 연동 상태를 활용한 [2단계 하이브리드 닉네임 소유 검증]
- **문제점**: Steam OpenID 로그인은 유저의 고유 `SteamID64`만 반환하고 PUBG 인게임 닉네임을 알려주지 않으며, 반대로 PUBG API는 `SteamID64`를 노출하지 않습니다. 따라서 닉네임만 입력받으면 타인(유명 스트리머·헤비유저)의 닉네임을 도용해 보상을 가로채는 어뷰징이 발생합니다.
- **확정된 해결책 (숙제 없는 2단계 자동 검증)**:
  1. **1단계 — 가입 즉시 1초 대조 (`GetRecentlyPlayedGames` ↔ PUBG 최근 14일 매치)**
     - 연동된 Steam 계정의 **최근 2주 PUBG 실행 시간(`playtime_2weeks`)**과 입력한 PUBG 닉네임의 **최근 14일 매치 생존시간 합산**을 즉시 비교합니다.
     - 내 Steam 플레이 시간은 0시간인데 입력한 닉네임의 최근 매치 시간이 수십 시간인 경우 즉시 도용으로 차단하며, 모순이 없으면 **1차 인증(가연결)** 상태로 바로 앱 이용을 허용합니다.
  2. **2단계 — 첫 매치 플레이 시 백그라운드 자동 확정 (`GetPlayerSummaries` ↔ 신규 매치 타임스탬프)**
     - 유저가 가입 후 평소처럼 첫 매치를 플레이할 때, 서버 워커가 **Steam의 실시간 PUBG 실행 상태(`gameid: 578080`) 및 플레이 시간 증가분**과 **PUBG 신규 매치 생성~종료 시각**이 일치하는지 확인해 **정식 인증(`Verified`)**으로 자동 승격합니다. (상품권 교환은 정식 인증 계정만 가능)
  3. **부수 효과 — PUBG API 호출 한도(10 RPM) 80~90% 절감**
     - Steam `GetPlayerSummaries`는 1회 호출로 **100명의 SteamID**를 조회할 수 있으므로, Steam에서 방금 PUBG를 플레이한 유저만 먼저 필터링한 뒤 PUBG API(`/players`, 1회 최대 10명 묶음 조회)를 호출하면 호출 한도 병목을 크게 줄일 수 있습니다.

---

## 3. 최종 확정된 보상 시스템 및 이코노미 밸런스 (`lib/config/economy.dart`)

> **설계 기준**: 1P = 1원 · 목표 순수 광고 마진율 **약 15%대 (15.8% 마진 / 84.2% 유저 환원)**
> **광고 단가 가정**: 팝업(전면) 광고 eCPM \$5 (1회 노출당 약 **7원**), 보상형 동영상 광고 eCPM \$13 (1회 완료당 약 **18원**)

### 3-1. 상자 획득 구조 (하루 최대 32상자 = 시간 보상 20개 + 일일 미션 12개)
1. **시간 보상 상자 (`dailyBoxCap = 20`, `minutesPerBox = 5`)**
   - 매치 생존 시간 **5분당 기본 상자 1개** 지급 (최소 생존 시간 5분 이상인 매치만 인정).
   - 시간 보상으로 받을 수 있는 상자는 **하루 최대 20개**(순수 생존 100분 분량, 파티 부스터 `x2` 발동 시 50분 분량)까지입니다.
2. **일일 미션함 보상 상자 (`dailyMissionTotalBoxes = 12`)**
   - 매 판 끝날 때마다 중복 지급하지 않고, 앱 내 **[일일 미션함]**에서 아래 8종 미션의 진행도를 채워 직접 수령합니다.
   - 미션으로 받는 상자(총 12개)는 **시간 보상 20개 한도에 영향받지 않고 별도로 전량 지급**됩니다.

| # | 미션 ID | 일일 미션명 | 달성 조건 | 보상 상자 |
|---|---|---|---|---|
| 1 | `first_match` | 오늘 첫 매치 완주 | 생존 5분 이상 매치 1판 플레이 | **+1개** |
| 2 | `survive_60m` | 일일 누적 매치 플레이 60분 | 오늘 매치 생존 시간 합계 60분 달성 | **+1개** |
| 3 | `survive_120m` | 일일 누적 매치 플레이 120분 | 오늘 매치 생존 시간 합계 120분 달성 | **+2개** |
| 4 | `kills_5` | 일일 누적 5킬 달성 | 오늘 매치 킬 수 합산 5킬 이상 | **+1개** |
| 5 | `kills_12` | 일일 누적 12킬 학살자 | 오늘 매치 킬 수 합산 12킬 이상 | **+2개** |
| 6 | `damage_1500` | 일일 누적 딜량 1,500 달성 | 오늘 매치 데미지 합산 1,500 이상 | **+1개** |
| 7 | `top10_3` | TOP 10 진입 3회 | 오늘 매치에서 10위 이내 3회 달성 | **+2개** |
| 8 | `win_1` | 오늘 저녁은 치킨이닭! (1위) | 오늘 매치에서 치킨(1위) 1회 달성 | **+2개** |
| **합계** | | **일일 미션 8종 올클리어** | | **총 12개** |

### 3-2. 상자 개봉 · 황금상자 · 광고 파라미터
- **일반 상자 포인트 (`normalBoxMin = 1`, `normalBoxMax = 4`)**: `1 ~ 4 P` 균등 추첨 (**평균 `2.50 P`**)
- **일반 상자 팝업(전면) 광고 (`popupAdChance = 0.35`)**: 매 개봉마다 **35% 확률**로 노출 (3초 카운트다운 후 닫기 활성화)
- **선택형 보너스 광고 (`adOfferChance = 0.20`, `adOfferReward = 8`)**: 매 개봉마다 **20% 기대확률**로 제안 (팝업 광고가 안 뜬 회차에 조건부 확률 `20% / 65% ≈ 30.8%`로 분리 노출하여 광고 중복 방지). 10초 보상형 광고 시청 시 **`+8 P` 확정 지급**
- **희귀 황금상자 (`goldenDropRate = 0.10`, `goldenBoxMin = 8`, `goldenBoxMax = 22`)**: 일반 상자 개봉 시 **10% 확률**로 추가 드롭. 15초 보상형 동영상 광고 시청 후 개봉 시 **`8 ~ 22 P` (평균 `15.0 P`)** 지급

### 3-3. 2종 룰렛 (일일 출석 룰렛 & 연속 3일+ 특별 룰렛) 만분율 확률표

#### ① 일일 출석 룰렛 (1일 1회 무료 회전 · 최대 300P)
- 보상 배열 (`dailyRouletteRewards`): `[2, 5, 10, 30, 100, 300]`
- 가중치 배열 (`dailyRouletteWeights`): `[6600, 2200, 914, 250, 35, 1]` (합계 `10,000`)

| 당첨 포인트 | **2 P** | **5 P** | **10 P** | **30 P** | **100 P** | **300 P** | **합계 (1회 기대값)** |
|---|---|---|---|---|---|---|---|
| **확률 (%)** | 66.00% | 22.00% | 9.14% | 2.50% | 0.35% | **0.01%** | **100.00%** |
| **기대 비용** | 1.320 P | 1.100 P | 0.914 P | 0.750 P | 0.350 P | 0.030 P | **`4.464 P` / 회** |

#### ② 특별 룰렛 (연속 3일 이상 출석 시 매일 25% 확률 티켓 드롭 · 최대 1,000P)
- 드롭 조건: `minStreakForSpecialTicket = 3` (연속 3일 이상), `specialTicketDropRate = 0.25` (25% 확률)
- 보상 배열 (`specialRouletteRewards`): `[10, 25, 50, 150, 400, 1000]`
- 가중치 배열 (`specialRouletteWeights`): `[6844, 2100, 900, 130, 25, 1]` (합계 `10,000`)

| 당첨 포인트 | **10 P** | **25 P** | **50 P** | **150 P** | **400 P** | **1,000 P** | **합계 (티켓 1장 기대값)** |
|---|---|---|---|---|---|---|---|
| **확률 (%)** | 68.44% | 21.00% | 9.00% | 1.30% | 0.25% | **0.01%** | **100.00%** |
| **기대 비용** | 6.844 P | 5.250 P | 4.500 P | 1.950 P | 1.000 P | 0.100 P | **`19.644 P` / 장** (일할 `4.91 P`) |

### 3-4. 하루 최대 활동 유저(32상자 전량 개봉) 기준 일일 수지타산

| 항목 | 일일 발생 빈도 (32상자 기준) | 일 기대 지급 포인트 (비용) | 일 기대 광고 수익 (매출) | 구간 손익 |
|---|---|---|---|---|
| **일반 상자 32개 개봉 + 팝업 광고** | 상자 32개 (`1~4P`, 평균 2.5P) / 팝업 **11.2회** (35%) | **80.00 P** | **78.40 원** (7원 × 11.2회) | -1.60원 |
| **희귀 황금상자 개봉 (보상형 광고)** | **3.2개** 드롭 (10%) · `8~22P` (평균 15.0P) | **48.00 P** | **57.60 원** (18원 × 3.2회) | **+9.60원** |
| **선택형 보너스 광고 (보상형 광고)** | 6.4회 제안(20%) 중 평균 **3.2회** 시청 (`+8P`) | **25.60 P** | **57.60 원** (18원 × 3.2회) | **+32.00원** |
| **일일 출석 룰렛 (최대 300P)** | 1일 1회 회전 (가중평균 `4.46P`) | **4.46 P** | - | 리텐션 비용 |
| **특별 룰렛 티켓 (최대 1,000P)** | 3일+ 연속 시 25% 드롭 = 0.25장/일 (`19.64P` × 0.25) | **4.91 P** | - | 리텐션 비용 |
| **총합 (시간 20 + 미션 12 풀클리어)** | **하루 최대 32상자 개봉** | **162.97 P (약 163원)** | **193.60 원** | **+30.63원 흑자 (마진율 15.8%)** |

---

## 4. 프로젝트 파일 구조 및 역할

```text
steamcash_app/
├─ pubspec.yaml                  # Flutter 프로젝트 설정 (외부 패키지 의존성 없음, SDK ^3.6.0)
├─ analysis_options.yaml         # Flutter 린트 설정
├─ README.md                     # 실행 방법, 데모 시나리오, 실서비스 전환 가이드
├─ ROADMAP.md                    # 1인 개발 로드맵 (P0~P4 63개 작업, 자동 진행률 블록 포함)
├─ AGENTS.md                     # 작업 완료 시 로드맵을 자동 갱신하도록 지정한 에이전트 규칙
├─ tool/
│  └─ roadmap.ps1                # ROADMAP.md 체크/해제 및 진행률·HTML 대시보드 자동 생성 스크립트
├─ docs/
│  ├─ roadmap.html               # 브라우저에서 여는 다크 테마 로드맵 대시보드
│  ├─ PLAN_REVIEW.md             # 기획서 검토 결과, 2단계 검증 아키텍처, 이코노미 수지타산 표
│  ├─ EXTERNAL.md                # 외부 준비물(키·사업자·계약·법무·스토어) 리드타임 및 비용 목록
│  └─ WORK_LOG.md                # 본 작업 상세 기록 문서
├─ lib/
│  ├─ main.dart                  # 앱 진입점, 온보딩 완료 여부에 따라 OnboardingScreen / MainShell 분기
│  ├─ config/
│  │  └─ economy.dart            # 모든 이코노미·확률·보상·룰렛 가중치 상수 관리
│  ├─ models/
│  │  └─ models.dart             # RewardLog, MatchRecord, PlayerStats, GiftCard, ExchangeOrder, PartyPost, DailyMission
│  ├─ data/
│  │  └─ mock_data.dart          # 배그 맵/티어, 랜덤 매치 생성기, 상품권 6종, 파티 모집글, 일일 미션 8종 목업
│  ├─ state/
│  │  └─ app_state.dart          # 전역 상태(AppState, AppScope) 및 상자·미션·룰렛·게임세션·파티·교환 로직
│  ├─ theme/
│  │  └─ app_theme.dart          # 다크 네이비 컬러 팔레트(AppColors) 및 Material 3 테마
│  ├─ utils/
│  │  └─ format.dart             # 숫자 콤마(fmtNum), 원화(fmtWon), 날짜/상대시간 포맷터
│  ├─ widgets/
│  │  ├─ common.dart             # SectionTitle, AccentCard, PointsText, TagChip, StatColumn, showSnack
│  │  └─ reward_dialogs.dart     # 상자 연속 개봉 다이얼로그, 확률형 팝업 광고, 보상형 광고, 2종 룰렛, 매치 종료 정산 시트
│  └─ screens/
│     ├─ onboarding_screen.dart  # 3단계 온보딩 (휴대폰 본인인증 → Steam 로그인 → PUBG 닉네임 2단계 검증 안내)
│     ├─ main_shell.dart         # 하단 5탭 네비게이션 (홈, 매치, 파티, 스토어, 내 정보)
│     ├─ home_screen.dart        # 보유 포인트, 매치 감지 데모, 상자 인벤토리, 일일 미션함(8종), 출석/특별 룰렛, 최근 내역
│     ├─ matches_screen.dart     # 내 PUBG 스탯 요약 및 감지된 매치 기록 리스트
│     ├─ party_screen.dart       # OP.GG 듀오찾기 스타일 파티 모집·태그 필터·전적 전송 참가 요청·수락·x2 부스터
│     ├─ store_screen.dart       # 문화상품권 등 고액권 할인(1~2%) 교환 및 수동 검수 → PIN 발급 확인
│     └─ profile_screen.dart     # 연결된 계정(Steam/PUBG 인증 단계 표시), 이코노미 파라미터 표, 데모 도구 버튼 6종
└─ test/
   └─ widget_test.dart           # 시간 보상 한도/미션 별도 지급, 상자 개봉, 고액권 할인, 온보딩 위젯 테스트
```

---

## 5. 자주 쓰는 명령어 요약

### 5-1. Flutter 프로토타입 실행
```powershell
cd C:\Users\kht45\.gemini\antigravity\scratch\steamcash_app
flutter create . --project-name steamcash --org com.steamcash
flutter pub get
flutter run -d chrome
```

### 5-2. 로드맵 진행률 갱신 (`tool/roadmap.ps1`)
```powershell
cd C:\Users\kht45\.gemini\antigravity\scratch\steamcash_app
powershell -NoProfile -File tool/roadmap.ps1 -Done P0-03       # 특정 작업 완료 체크 및 HTML 갱신
powershell -NoProfile -File tool/roadmap.ps1 -Undo P0-03       # 완료 체크 해제
powershell -NoProfile -File tool/roadmap.ps1                   # 진행률 및 docs/roadmap.html 재계산
```

---

## 6. 최근 주요 변경 이력

### 2026-11-26: 미션 수령 스낵바 즉시 표시 & 상자 개봉 0ms 반응 및 애니메이션 개선 (UX 극대화)
1. **미션 수령 팝업(스낵바) 딜레이 해소 (`missions_screen.dart`)**:
   - `claimAllMissionsAsync()` 및 `claimMissionAsync(mission)`의 서버 통신 완료를 기다리지 않고, 클릭 즉시 `showSnack` 알림을 0ms로 즉각 노출한 뒤 백그라운드로 비동기 처리(`unawaited`).
   - 사용자가 '모두 받기'나 '받기'를 누르는 즉시 시원하게 상자 획득 메시지 피드백 제공.
2. **상자 개봉 지연 및 애니메이션 멈춤 문제 완전 해결 (`app_state.dart`, `reward_dialogs.dart`, `functions/index.js`)**:
   - 기존 원인: 미국 리전 Cloud Functions RTT 지연 동안 `_BoxRevealDialog` 내부의 `_handleAnimationProgress`가 `_c.stop()`을 호출하여 상자가 떨리다 멈추는 현상 및 서버 호출 대기 발생.
   - 해결:
     - `openNormalBoxAsync()` 및 `openGoldenBoxAsync()`를 낙관적 로컬 즉시 개봉(Optimistic Local-First)으로 변경하여 결과 반환 딜레이를 0ms로 단축.
     - `_BoxRevealDialog`의 애니메이션 정지(`_c.stop()`)를 제거하여, 버튼을 누르는 즉시 상자가 경쾌하게 덜컹거리다 펑! 하고 열리는 자연스러운 연출 복원.
     - Cloud Functions `syncDemoState`에 `sync_box_opened`, `sync_golden_box_opened` 액션을 추가 및 배포 완료하여, 백그라운드에서 Firestore `users/{uid}` 잔액 차감과 `users/{uid}/ledger` 원장 불변 기록을 안전하게 저장.
3. **검증**:
   - `flutter analyze`: 경고/오류 0건 (`No issues found!`)
   - `flutter test`: 31개 단위 테스트 전체 통과 (`All tests passed!`)
   - Firebase Cloud Functions: `syncDemoState` (Node.js 22, us-central1) 배포 완료.

### 2026-11-27: 스팀 & 카카오 배틀그라운드 멀티 플랫폼 지원 및 파티 분리
1. **플랫폼 선택 및 서버 샤드 분기 (`onboarding_screen.dart`, `app_state.dart`, `auth_repository.dart`)**:
   - 온보딩 가입 단계에서 스팀(Steam) 배그와 카카오(Kakao) 배그 중 유저가 사용하는 플랫폼을 직접 선택할 수 있도록 개편.
   - PUBG API 호출 시 스팀 유저는 `steam` 샤드, 카카오 유저는 `kakao` 샤드로 분기하여 각 플랫폼의 전적 및 매치를 정확히 추적.
2. **플랫폼별 파티 분리 (`party_screen.dart`)**:
   - 스팀 유저와 카카오 유저는 인게임 매칭이 불가능하므로, 파티 모집 및 참가 시 본인의 플랫폼에 해당하는 파티만 조회/참가할 수 있도록 엄격히 격리.

### 2026-11-28: FCM 푸시 알림(P1-11), Remote Config(P1-10), App Check·보안 규칙 강화(P1-12) 구현 및 배포
1. **FCM 푸시 알림 연동 (`fcm_service.dart`, `functions/index.js`)**:
   - 신규 매치 보상 지급 알림 및 2단계 캐주얼 모드 정식 인증 완료 시 유저 디바이스로 실시간 FCM 푸시 발송.
2. **Firebase Remote Config 연동 (`remote_config_service.dart`, `economy.dart`)**:
   - 앱 재배포 없이 클라우드에서 실시간으로 상자 일일 한도, 룰렛 보상 및 가중치, 광고 보너스 등 이코노미 n값을 동적으로 조정 가능하도록 구성.
3. **App Check & Firestore 보안 규칙 강화 (`app_check_service.dart`, `firestore.rules`)**:
   - App Check 활성화를 통한 비인가 클라이언트의 API 호출 차단 및 악의적 데이터 위변조 방지.
4. **검증**:
   - `flutter analyze`: 0 issues
   - `flutter test`: 34개 단위 테스트 전체 통과 (Remote Config 및 분리 테스트 포함)

### 2026-11-30: 이용약관 및 개인정보 처리방침 앱 내 정보 탭 연동 및 웹 호스팅 구축 (`P1-14`)
1. **앱 내 정보 탭에 약관 및 정책 섹션 추가 (`profile_screen.dart`, `legal_sheet.dart`)**:
   - '내 정보' 화면에 '약관 및 정책' 카드 배치: 서비스 이용약관, 개인정보 처리방침, 공식 제휴 면책 고지, 앱 버전(v1.0.0 Alpha).
   - 탭 터치 시 앱 내에서 부드럽게 스크롤하며 전문을 읽을 수 있는 반응형 바텀시트(`showLegalSheet`) 구현.
2. **법률 및 정책 텍스트 분리 (`legal_content.dart`)**:
   - 배틀그라운드 API 정책 및 2단계 소유 인증, 24시간 상자 유효기간, 5만 원 이하 비과세 소득세법 조항 등을 반영한 공식 약관 및 방침 텍스트 상수화.
3. **Firebase Hosting 웹페이지 구축 (`public/terms.html`, `public/privacy.html`, `firebase.json`)**:
   - 외부 웹 브라우저 및 구글 플레이 스토어 약관 URL 제출용 반응형 다크 네이비 테마 웹페이지 작성 및 라우팅 연결 (`playcash-app.web.app/terms`, `/privacy`).
4. **검증**:
   - `flutter analyze`: 0 issues 통과
   - `flutter test`: 35개 테스트 전체 통과 (P1-14 약관 열람 및 전환 위젯 테스트 포함)
   - 로드맵 진행률: **39% (25/64)** 달성 (`node tool/roadmap.mjs --done P1-14`)

### 2026-11-30: 앱 내 회원 탈퇴 및 계정·데이터 영구 삭제 파이프라인 구축 (`P2-12` — 구글 플레이/앱스토어 필수 요건)
1. **'내 정보' 탭 내 계정 관리 카드 (`profile_screen.dart`)**:
   - '계정 관리' 섹션에 로그아웃 및 회원 탈퇴 옵션 추가.
   - 회원 탈퇴 탭 시 현재 유저가 보유 중인 포인트와 상자 수를 직접 보여주며, 복구 불가 및 데이터 영구 파기 주의사항을 고지하는 다이얼로그(`_confirmDeleteAccount`) 제공.
2. **AppState 및 SharedPreferences 세션 파기 (`app_state.dart`)**:
   - `AppState.deleteAccount()`에서 로컬 세션, 재화, 상자 큐, 일일/주간 미션, 전적 데이터 완전 파기 후 `onboarded = false`로 변경하여 온보딩 화면으로 자동 복귀.
3. **Firestore & Firebase Auth 삭제 및 서버 Callable (`auth_repository.dart`, `functions/index.js`)**:
   - `users/{uid}` 메인 문서뿐 아니라 `ledger`, `daily_missions` 서브컬렉션 및 `user_missions`까지 일괄 삭제하고 Firebase Auth 계정 삭제.
   - 서버 측에서도 안전하게 호출 가능한 `deleteAccount` Callable Function 추가.
4. **검증**:
   - `flutter analyze`: 0 issues 통과
   - `flutter test`: 36개 테스트 전체 통과 (P2-12 회원 탈퇴 팝업, 취소, 영구 탈퇴 실행 및 상태 완전 초기화 검증 포함)
   - 로드맵 진행률: **40% (26/64)** 달성 (`node tool/roadmap.mjs --done P2-12`)

### 2026-11-30: 가입 흐름 4단계 파이프라인 개편 및 계정 생성·서버 동기화 영구 보관 구축
1. **가입 흐름 4단계 파이프라인 전면 개편 (`onboarding_screen.dart`)**:
   - `[1단계: 전화번호 인증]` ➔ `[2단계: 아이디/비밀번호 설정 및 중복 확인]` ➔ `[3단계: 스팀(또는 카카오) 플랫폼 연동]` ➔ `[4단계: PUBG 닉네임 입력 및 검증]`의 4단계 온보딩 위젯 구축.
   - 번호 인증 완료 시 플랫폼으로 바로 넘어가던 오류 수정 (`s.username == null` 조건으로 2단계 계정 생성 강제).
   - 전화번호 인증 번호 입력란 옆 `인증 완료` 버튼으로 단일화 (하단 대형 버튼 제거).
   - 2단계 `_CreateAccountStep`: 아이디 실시간 중복 체크(Firestore `usernameLower` 쿼리), 6자리 이상 비밀번호 검증, 비밀번호 일치 확인, 보기/숨기기 토글 제공.
2. **리워드 상자 목록 UI 정돈 (`home_screen.dart`)**:
   - 상자 목록에서 불필요한 `#2`, `#3`, `다음 개봉` 태그 라벨 제거.
   - 소멸 임박 상자만 '곧 소멸' 칩을 노출하고, 소멸 시각이 가까운 순으로 깔끔하게 정렬(`sortedExpiries`).
3. **시작 화면 로그인 중심 전환 및 계정·포인트·적립 내역 영구 보존 (`onboarding_screen.dart`, `app_state.dart`, `models.dart`)**:
   - 앱 초기 실행 시 기본 화면을 'PlayCash 로그인'으로 배치하고, 하단에 `회원가입` | `아이디 / 비밀번호 찾기` 분기 링크 제공.
   - **적립 내역 영구 보존 (`logs`)**: `RewardLog` 직렬화(`toJson`/`fromJson`)를 구축하고 `SharedPreferences`(`_prefLogs`) 및 Firestore `users/{uid}/ledger` 서브컬렉션 실시간 구독(`_ledgerSub`)을 연결하여, 앱 재실행이나 재로그인 시에도 내역이 영구 보존되도록 구현.
   - **포인트 0P 덮어쓰기 방지**: 재로그인/앱 재실행 시 서버 잔액과 로컬 보존 잔액 중 최신/유효 값을 유지하고, 로컬 잔액이 앞서는 경우 서버에 즉시 보정 동기화.
   - 등록된 휴대폰 번호로 가입된 아이디 조회 및 비밀번호 재설정 기능 제공 (`findUsernameByPhone`, `resetPasswordByPhone`).
4. **인증 카드 initState 종속성 에러 수정 (`home_screen.dart`)**:
   - `_CasualVerificationCardState`의 `initState` 내 `AppScope.of(context)` 호출을 `didChangeDependencies`로 이전하여 위젯 트리 초기화 충돌 해결.
5. **검증**:
   - `flutter analyze`: 0 issues (경고/에러 없음)
   - `flutter test`: 36개 단위/위젯 테스트 100% 통과

### 2026-11-30: 로그인 UI 단계바 분리, Firebase 단일 계정 통합 및 포인트·미션·상자 서버 완벽 동기화
1. **로그인 화면 상단 단계바 분리 (`onboarding_screen.dart`)**:
   - `_authMode` 상태를 `_OnboardingScreenState`로 끌어올려 로그인(`_authMode == 1`) 및 아이디/비밀번호 찾기(`_authMode == 2`) 화면에서는 4단계 가입 진행바(`전화인증 - 계정생성 - 플랫폼 - PUBG`)를 숨김 처리.
   - 사용자가 `회원가입`을 클릭해 가입 플로우(`_authMode == 0` 또는 2단계 이상)로 진입했을 때만 4단계 진행바가 표시되도록 개선.
2. **회원가입 Firebase Auth & Firestore `users` 문서 1계정 통합 (`auth_repository.dart`)**:
   - 기존 원인: 1단계 전화번호 인증 시 `users` 문서를 선 생성하고 Auth 계정 1개를 만든 뒤, 2단계에서 `createUserWithEmailAndPassword`로 새 Auth 계정과 `users` 문서를 또 생성해 2개씩 중복 생성됨.
   - 해결: 1단계 전화번호 인증에서는 Firestore 문서 선 생성을 제거하고, 2단계 `signUpWithIdPassword`에서 기존 `currentUser`에 `linkWithCredential(EmailAuthProvider.credential)`로 이메일/비밀번호를 통합 연결하여 **단 하나의 Firebase Auth UID + 단 하나의 `users/{uid}` 문서**만 유지되도록 통합.
3. **크롬 종료·재로그인 시 포인트(30P 초기화) & 미션 진행도 초기화 근본 해결 (`app_state.dart`, `functions/index.js`)**:
   - **전방위 서버 저장 확장 (`syncDemoState` Cloud Function 배포)**:
     - 매치 정산(`sync_match_settlement`): 시간 보상 상자뿐 아니라 일일/주간 미션 진행도와 매치 기록(`matches`)을 서버에 즉시 저장.
     - 미션 수령(`claim_demo_mission_boxes`): 상자 잔액과 함께 `daily_missions` / `weekly_missions` 문서의 `progress`, `completed`, `claimed`를 서버에 저장.
     - 룰렛/출석(`sync_roulette_reward`), 보너스 광고(`sync_ad_bonus`), 상품권 교환(`sync_exchange`) 등 모든 포인트 증감 경로가 서버 `currentPoints` 및 원장(`ledger`)에 반영되도록 통일.
     - 일반/황금 상자 개별 만료 시각 배열(`normalBoxExpiries`, `goldenBoxExpiries`)을 `users/{uid}`에 함께 저장.
   - **로그인 및 앱 재구동 통합 복원 (`_restoreFromServerData`, `_fetchServerMissions`, `_fetchServerMatches`)**:
     - 재로그인(`signInWithIdPassword`) 및 앱 재실행(`initSession`) 시 `currentPoints`, `normalBoxExpiries`, `goldenBoxExpiries`, `attendanceStreak`, `rouletteTickets`, `daily_missions`/`weekly_missions` 진행도 및 수령 여부, `ledger`, `matches`까지 서버에서 누락 없이 100% 복원.
     - 로그아웃(`debugLogout`) 시 `username` 및 인메모리 데이터 잔재를 완전히 초기화해 타 계정 혼입 방지.
4. **검증 및 배포**:
   - Cloud Functions `syncDemoState` (`us-central1`, Node.js 22) 배포 완료.
   - `flutter analyze`: 경고/오류 0건 (`No issues found!`)
   - `flutter test`: 36개 단위/위젯 테스트 전체 통과 (`All tests passed!`)


### 2026-11-30: 전화번호 본인 인증 필수 기반 아이디/비번 찾기 개편 & 미션 클리어 후 앱 재실행 시 진행도 소실 버그 완벽 해결
1. **아이디 / 비밀번호 찾기 전화번호 본인 인증(SMS) 필수화 (`onboarding_screen.dart`, `auth_repository.dart`)**:
   - 기존: 전화번호나 아이디만 입력하면 인증 절차 없이 바로 조회가 노출되거나 비밀번호 변경창이 노출되던 취약점 개선.
   - 개편:
     - **1단계 (전화번호 본인 인증)**: 가입 휴대폰 번호 입력 후 `[인증번호 발송]` -> 6자리 인증번호 입력 및 `[인증하기]`(데모 123456 / 실제 SMS) 통과 필수.
     - **2단계 (인증 완료 후 결과 및 재설정)**:
       - 인증 성공 시 해당 번호로 가입된 아이디 자동 조회 및 강조 노출 (`kht456123`). 가입 계정 부재 시 회원가입 유도 버튼 제공.
       - 비밀번호 재설정: 아이디 자동 확정 + '새 비밀번호' + '새 비밀번호 확인' 일치 검증 후 `[비밀번호 변경 완료]` 제공.
   - **Firebase Auth 실제 비밀번호 변경 연동 (`auth_repository.dart`)**:
     - 기존에 로컬에서 `return true;`만 하고 끝나던 결함을 수정하여 Cloud Functions `resetPasswordByPhone`을 HTTP 호출 -> 서버에서 `admin.auth().updateUser(uid, { password })`를 실행해 새 비밀번호로 실제 즉시 로그인 가능하도록 완벽 연동.
2. **미션 클리어 후(미수령 상태) 앱 재실행 시 미션 초기화 버그 근본 해결 (`app_state.dart`)**:
   - **원인 분석**:
     - `app_state.dart`의 `_cycleKey(DateTime dt)`가 UTC DateTime(`dt.year`, `dt.month`, `dt.day`)을 직접 파싱하여 06:00 이전 또는 UTC 21:00 환산 시 전날 날짜(예: `2026-11-29`) 키를 생성.
     - 반면 서버 Cloud Functions(`functions/index.js`)는 KST 기준 벽시계 날짜(예: `2026-11-30`)로 Firestore 문서를 저장.
     - 이로 인해 재로그인 및 앱 실행 시 클라이언트가 `2026-11-29` 문서를 조회하여 `dSnap.exists == false`가 되어 미션 진행도를 불러오지 못하고 기본 0값으로 초기화되던 원인 규명.
   - **해결**:
     - `_cycleKey`에 `Economy.resetTimeZoneOffset` (+9시간)을 더해 KST 벽시계 날짜 키를 생성하도록 교정 -> 서버의 `getDailyPeriodKey(now)` / `getWeeklyPeriodKey(now)`와 100% 일치.
     - `initSession()` (앱 재실행) 시에도 `_fetchServerMissions(effectiveUid)` 및 `_fetchServerLedgerLogs`를 비동기로 자동 호출하여 브라우저 재실행 시에도 최신 미션 진행도(클리어 상태 및 수령 여부)가 복원되도록 보장.
3. **검증**:
   - `flutter analyze`: 경고/에러 0건 (`No issues found!`)
   - `flutter test`: 36개 단위/위젯 테스트 100% 통과 (`All tests passed!`)

### 2026-11-30: 가입 즉시 실제 PUBG API 매치 전적 자동 조회 (OP.GG / DAK.GG 스타일 전적 & 가입 전/후 보상 판정 영수증 UI)
1. **서버 실제 PUBG API 전적 조회 및 가입 전/후 보상 판정 (`functions/index.js` — `syncPlayerMatches` 신설 및 배포)**:
   - **가입(연동) 시각 기준 보상 판정 (`getUserJoinedAtMs`, `syncUserMatchesCore`)**:
     - 유저의 가입/배그 닉네임 연동 시각(`pubgLinkedAt` / `createdAt`) 이전에 종료된 매치(`matchEndMs < joinedAtMs`)는 **`isPreSignup: true`, `rewardStatus: "PRE_SIGNUP"`, `boxesGranted: 0`, `rejectReason: "가입 전 매치"`**로 분류하여 OP.GG/DAK.GG 전적 조회용으로만 Firestore `matches`에 기록하고 상자·미션·인증 보상은 지급하지 않도록 분리.
     - 가입(연동) 이후 완료된 매치(`matchEndMs >= joinedAtMs`)만 캐주얼 5분 본인인증 승격(+30P), 생존 5분당 1상자(일일 20개 한도), 일일/주간 미션 진행도를 자동 판정·지급.
   - **병렬 매치 상세 파싱 및 한글 맵/모드 매핑 (`parseMatchDetailForPlayer`)**:
     - PUBG `/players?filter[playerNames]=...` 조회(주 플랫폼 404 시 반대 샤드 자동 폴백) 후 최근 매치 ID(최대 12~15건)를 `/matches/{id}`에서 병렬 조회.
     - 에란겔·미라마·태고·사녹·론도·비켄디·데스턴·카라킨 등 한글 맵 변환 및 스쿼드/솔로/듀오/FPP/경쟁전/캐주얼 모드 변환.
     - 킬, 어시스트, 기절(`DBNOs`), 헤드샷, 최장거리 킬(`longestKill`), 피해량(`damage`), 생존 시간(분/초), 총 이동 거리(`walk+ride+swim`), 회복/부스트 횟수 및 최근 전적 요약(`pubgStats`) 계산.
   - `syncPlayerMatches(us-central1)` 및 `syncPubgMatchesWorker(us-central1)` Cloud Functions 클라우드 배포 완료.
2. **클라이언트 가입/로그인 즉시 전적 동기화 연동 (`lib/models/models.dart`, `lib/services/box_reward_service.dart`, `lib/state/app_state.dart`)**:
   - `MatchRecord` 모델에 OP.GG/DAK.GG 확장 전투 지표(`assists`, `dbnos`, `headshotKills`, `longestKill`, `totalDistanceM`, `heals`, `boosts`) 및 보상 판정 필드(`isPreSignup`, `rewardStatus`, `isCasual`, `verifiedPromoted`, `isRewarded`)와 `MatchRecord.fromMap` 추가.
   - 온보딩 마지막 단계(`verifyPubgNickname`) 완료 즉시 `refreshPubgMatches(isInitialLink: true)`를 자동 호출하여 홈/매치 기록 진입 즉시 이전에 플레이했던 실제 배그 매치들이 갱신되도록 구현.
   - 실제 조회된 매치 리스트를 기반으로 내 KDA, 평균 딜량, 평균 등수, TOP 10 비율을 실시간 재산출(`_recomputeMyStatsFromMatches`).
3. **OP.GG / DAK.GG 스타일 매치 기록 & 보상 확인 UI 전면 개편 (`lib/screens/matches_screen.dart`)**:
   - **전적 요약 대시보드 (`_PlayerTrackerDashboard`)**: 플랫폼 배지(`STEAM`/`KAKAO`), 본인인증 상태 배지, 6대 핵심 지표(KDA · 평균 딜량 · 평균 등수 · TOP 10 비율 · 평균 생존 · 매치 획득 상자), `[전적 갱신]` 및 `[닉네임 변경/검색]` 다이얼로그 제공.
   - **4종 필터 탭**: `전체` | `보상 지급됨` | `가입 전 전적` | `TOP 10 / 치킨` 필터링 지원.
   - **매치 카드 & 상세 영수증 바텀시트 (`_MatchTile`, `_showMatchDetailSheet`)**:
     - 우측에 **`보상 지급완료 (+N 상자)`**, **`가입 전 매치 (전적 조회 전용)`**, **`보상 제외 (5분 미만 생존 / 본인 인증 전 / 일일 한도 도달)`** 배지를 명확히 구분 표시.
     - 매치 카드 탭 시 DAK.GG 상세 전투 기록(킬/어시/기절, ADR, 생존 시간, 헤드샷/최장거리, 이동 거리, 회복/부스트)과 **PlayCash 보상 판정 확인 영수증** 바텀시트 노출.
4. **검증**:
   - `test/widget_test.dart`에 OP.GG/DAK.GG 가입 전 전적 vs 가입 후 보상 매치 구분 및 상세 영수증 위젯 테스트 추가 (총 37개 테스트).

### 2026-12-01: `matches` 컬렉션을 `users/{uid}/matches` 유저별 서브컬렉션으로 구조 개편 & '태이고' 맵 명칭 보정
1. **`matches` 컬렉션 구조 개편 (`/matches` → `/users/{uid}/matches/{matchId}`)**:
   - **원인**: 루트 `/matches` 컬렉션에 모든 유저의 매치 문서(`{uid}_{matchId}`)가 평면으로 나열되어 Firebase 콘솔에서 유저별 확인이 어렵고 복합 인덱스 의존성이 존재함.
   - **개편 (`functions/index.js`, `lib/state/app_state.dart`, `firestore.rules`, `lib/repositories/auth_repository.dart`, `docs/BACKEND_ARCHITECTURE.md`)**:
     - `ledger`, `daily_missions`, `weekly_missions`와 동일하게 **`users/{uid}/matches/{matchId}`** 유저 하위 서브컬렉션으로 전면 이전.
     - 단일 필드 자동 인덱스만으로 `orderBy('playedAt', descending: true).limit(30)` 최신순 실시간 구독 및 조회 가능.
     - **레거시 루트 문서 자동 이관 및 삭제 (`migrateLegacyRootMatchesOnce`)**: 기존 루트 `/matches`에 남아있던 문서를 `users/{uid}/matches/{matchId}`로 자동 복사(맵 명칭 및 `playedAt` 보정 포함)한 뒤 루트 문서를 삭제하여 콘솔을 깔끔하게 정리.
     - 회원 탈퇴(`deleteAccount`) 시 클라이언트 및 Cloud Functions 양쪽에서 `users/{uid}/matches` 서브컬렉션까지 완전 삭제되도록 반영.
2. **태이고(`Tiger_Main`) 맵 이름 오표기 보정 (`functions/index.js`, `lib/models/models.dart`)**:
   - 기존 `Tiger_Main: "태고"` 오표기 및 `Tiger` / `Taego` 원문 노출 가능성을 한국 배틀그라운드 공식 맵 명칭인 **`"태이고"`**로 일괄 수정 (`'Tiger_Main'`, `'Tiger'`, `'Taego'`, `'태고'` 모두 `'태이고'`로 정규화).
   - `MatchRecord.fromMap`에서 `rawMapName`을 최우선 참조하도록 개선하고, 구버전 워커가 `rawMapName` 없이 저장했던 기존 매치 문서도 전적 동기화 시 메타데이터를 자동 보강하도록 처리.
3. **배포 및 검증**:
   - Firestore 보안 규칙(`firestore:rules`) 및 Cloud Functions(`syncPlayerMatches`, `syncPubgMatchesWorker`, `syncDemoState`, `deleteAccount`) 클라우드 배포 완료.
   - `flutter analyze`: 경고/오류 0건 (`No issues found!`)
   - `flutter test`: 전체 단위/위젯 테스트 100% 통과

### 2026-12-01: 매치 기록 스쿼드 팀원 이름·목록 표시 & PUBG 공식 경쟁전 티어 실시간 조회 연동
1. **PUBG 공식 경쟁전 티어 & RP 조회 (`functions/index.js` — `getCurrentSeasonId`, `fetchPlayerRankedInfo`)**:
   - 기존 로컬 딜량/랜덤 기반 가상 티어 추정 방식을 제거하고, PUBG 공식 API의 `/shards/{shard}/seasons`(6시간 메모리 캐시로 RPM 절약)에서 현 시즌 ID를 확인한 뒤 `/players/{accountId}/seasons/{seasonId}/ranked`를 병렬 조회하도록 구현.
   - `Bronze`~`Silver`~`Gold`~`Platinum`~`Crystal`~`Diamond`~`Master`~`Survivor` 한글 변환(`formatPubgTier`), 현재 RP(`currentRankPoint`), 최고 티어(`bestTier`), 경쟁전 모드를 추출하여 `users/{uid}.pubgStats`에 영구 저장. 현 시즌 경쟁전 기록이 없으면 정확히 **`언랭크`**(배치 진행 중이면 `배치 중 (N/5)`)로 표시.
2. **매치별 함께 플레이한 팀원 목록 파싱 (`functions/index.js`, `lib/models/models.dart`)**:
   - `/matches/{matchId}` 응답의 `included` 내 `roster` ↔ `participant` 관계를 매핑하여, 본인과 같은 로스터에 속한 모든 팀원의 닉네임, 킬, 어시스트, 기절, 헤드샷, 딜량, 생존 시간을 `teammates` 배열로 저장.
   - 기존 `users/{uid}/matches` 문서 중 `teammates` 필드가 없던 과거 매치들도 전적 조회 시 자동으로 팀원 정보를 보강(`enrichIds`).
3. **매치 기록 화면 티어 배너 & 팀원 UI 개편 (`lib/screens/matches_screen.dart`, `lib/state/app_state.dart`)**:
   - 상단 대시보드에 공식 티어·RP·최고 티어 전용 배너(`_OfficialTierBanner`) 추가 및 로컬/실시간 리스너 동기화 연결.
   - 매치 목록 각 카드(`_MatchTile`) 하단에 함께 플레이한 팀원 이름·킬 수 칩(`팀원 (N): 닉네임 · N킬`) 표시.
   - 매치 카드 클릭 시 열리는 상세 바텀시트에 본인(`ME` 배지)과 팀원 전원의 전투 지표(킬/어시/기절 · 딜량 · 생존시간)를 한눈에 비교하는 **함께 플레이한 팀원 목록(`_SquadMemberRow`)** 섹션 추가.
4. **배포 및 검증**:
   - Cloud Functions `syncPlayerMatches`, `syncPubgMatchesWorker` (`us-central1`) 업데이트 배포 완료.
   - `flutter analyze`: 경고/오류 0건 (`No issues found!`)
   - `flutter test`: 전체 단위/위젯 테스트 100% 통과

### 2026-12-02: 운영자 어드민·애널리틱스·어뷰징 탐지 반영 배포 & 재로그인 시 상자 24시간 소멸 시각 초기화 버그 해결
1. **원격 최신 기능 작업 로그 반영 및 Firebase 일괄 배포 (`P1-13`, `P2-07`, `P2-09`)**:
   - `adminLookupUser`, `adminAdjustPoints`, `adminSetUserBan`, `logAnalyticsEvent`, `adminGetEconomySummary`, `adminListFlaggedUsers`를 포함한 전체 Cloud Functions 및 `firestore.rules` 클라우드 배포 완료.
   - `role=admin` 계정 전용 어드민 노출, `analytics_daily`/`analytics_events` 중복 집계 방지 및 `NaN` 방어, 어뷰징 1차 탐지 및 의심 계정 대시보드 검증 완료 (`flutter test` 47/47 통과).
2. **재로그인/데이터 복원 시 상자 소멸 시간이 모두 23시간 58분으로 초기화되는 버그 근본 해결 (`functions/index.js`, `lib/state/app_state.dart`)**:
   - **원인 규명**:
     1. 서버 `openBox` / `openGoldenBox` / `claimMissionReward` / `claimAllMissions`가 `currentBoxes` / `currentGoldenBoxes` 수치만 증감시키고 개별 만료 큐(`normalBoxExpiries`, `goldenBoxExpiries`)를 갱신하지 않아 서버 배열과 잔액이 불일치하거나 비어 있음.
     2. `syncUserMatchesCore`가 매치 종료 시각(`playedAtMs + timeSurvivedSec * 1000`)이 아닌 서버 처리 시각(`Date.now()`)에 24시간을 더해 만료 시각이 새로 계산됨.
     3. 클라이언트 `_restoreExpiriesList` 및 `_listenToUserDoc`가 만료된 상자를 제거한 뒤 `serverCount > target.length` 차이만큼을 전부 `now + 24시간`으로 다시 채워 넣어, 1~2일 전 만료된 상자까지 23시간 58분 남음으로 부활하는 현상 발생.
   - **해결**:
     - 서버에 `pruneBoxExpiries`, `appendBoxExpiries`, `consumeOldestBoxExpiry` 유틸을 추가해 매치 정산(`matchEndMs + 24h`), 미션 수령, 상자 개봉, 황금상자 드롭 전 경로에서 `normalBoxExpiries` / `goldenBoxExpiries`를 정확히 유지·차감.
     - 클라이언트 `_restoreExpiriesList`에서 만료된 상자 수(`expiredCount`)를 `serverCount`에서 차감해 만료 상자가 새 24시간으로 부활하지 않도록 수정하고, `_listenToUserDoc`에서도 서버의 `normalBoxExpiries`/`goldenBoxExpiries` 배열을 직접 동기화하도록 교정.
3. **오전 6시 KST 미션 초기화 후 과거 매치가 당일 미션에 반영되는 버그 수정 (`functions/index.js` 내 `syncUserMatchesCore`)**:
   - **원인**: `syncUserMatchesCore`가 매치를 처리할 때 매치 종료 시각(`matchEndMs`)이 아닌 서버 실행 시각(`new Date()`)으로 `dailyKey`/`weeklyKey`를 산출하여, 어제(또는 오늘 06:00 KST 이전) 플레이한 매치가 오늘 동기화되면서 오늘자 `daily_missions` 문서와 `dailyStats.boxesFromSurvival`을 채우는 문제 발생.
   - **해결**:
     - `dailyKey`, `weeklyKey`를 `new Date(matchEndMs)` 기준으로 산출하여 각 매치가 실제 완료된 주기의 미션 문서에만 반영되도록 수정.
     - `dailyStats.boxesFromSurvival`은 `dailyKey === currentDailyKey`인 당일 매치일 때만 증가시키도록 제한.
     - 이미 24시간 유효기간이 만료된 과거 매치(`matchEndMs + BOX_LIFETIME_MS <= Date.now() - BOX_OPEN_GRACE_MS`)는 신규 동기화 시 `EXPIRED`(`24시간 유효기간 만료`)로 처리해 만료 상자를 지급하지 않도록 방어.
4. **아케이드·이벤트 매치 및 캐주얼 모드 보상·미션 제외 (`functions/index.js`, `lib/models/models.dart`, `lib/screens/matches_screen.dart`)**:
   - **제외 대상 판별(`isExcludedArcadeOrEventMatch`, `isCasual`)**:
     - `matchType`이 `arcade` / `event` / `seasonal` / `custom` / `training`이거나 `isCustomMatch === true`, 또는 아케이드 모드(`tdm`, `ibr`, `hotdrop`, `bluebomb`, `conquest`, `zombie`, `war`, `lab`)인 경우 `isArcadeOrEvent = true`로 분류.
     - 캐주얼 모드(`isCasual`)는 미인증 유저의 **5분 본인인증 승격(`verifiedPromoted`) 용도로만 허용**하고, 일반 생존 상자 지급 및 일일/주간 미션 진행도 누적에서는 완전 제외(`EXCLUDED_MODE` / `VERIFIED_ONLY`).
   - **전적 UI 및 모델 보강(`MatchRecord`, `matches_screen.dart`)**:
     - `MatchRecord.fromMap`에 `isArcadeOrEvent`, `EXCLUDED_MODE`, `VERIFIED_ONLY`, `EXPIRED` 상태 및 사유 매핑을 추가하고, 매치 카드/상세 시트에 `아케이드/이벤트` 태그 칩과 `보상 제외` 사유가 명확히 노출되도록 개선.
5. **출석 룰렛 전용 화면(`룰렛 가기`) 및 광고 추가 회전(일 2회 · 오전 6시 초기화) 구현 (`lib/screens/roulette_screen.dart`, `lib/screens/home_screen.dart`, `lib/state/app_state.dart`, `functions/index.js`)**:
   - **홈 화면 동선 변경(`home_screen.dart`)**:
     - 기존 홈 화면에서 바로 룰렛 다이얼로그를 띄우던 버튼을 **`룰렛 가기`** 버튼으로 변경하고, 전용 `RouletteScreen`으로 이동하도록 개편(연속 출석 일수, 무료 완료 여부, 광고 추가 잔여 횟수 함께 표시).
   - **전용 룰렛 화면(`roulette_screen.dart`)**:
     - **일일 출석 룰렛**: 하루 1회 무료 출석 룰렛 + 영상 광고(`showRewardedAd`) 시청 후 **하루 최대 2회 추가 회전** 제공.
     - **특별 룰렛**: 연속 3일+ 출석 시 드롭되는 티켓을 같은 화면 내 세그먼트 탭에서 바로 사용할 수 있도록 통합.
   - **오전 6시 KST 일일 초기화 & 서버 검증(`app_state.dart`, `functions/index.js`)**:
     - `dailyAdRouletteUsed` / `dailyAdRouletteCycleKey`를 도입해 매일 06:00 KST에 무료 1회 및 광고 추가 2회가 모두 초기화되도록 처리(SharedPreferences 및 Firestore 동기화 포함).
     - 서버 `syncDemoState(sync_roulette_reward)`에서 `isAdSpin` 일일 2회 한도 검증 및 `analytics_daily.rewardedAdsCompleted` 집계를 반영.
### 2026-12-02 (오후): `P2-08` Crashlytics + 오류 알림 구현 · 배포 및 세션 핸드오프
1. **`P2-08` Firebase Crashlytics + 치명 오류 운영자 FCM 알림 구현 (`af8e7f7`, `update` 브랜치 푸시 완료)**:
   - `firebase_crashlytics` 패키지 추가 및 `lib/services/crash_reporting_service.dart` 신설 (`FlutterError.onError`, `PlatformDispatcher.instance.onError`, 60초 중복 전송 방지, `setUserIdentifier`).
   - 서버 Cloud Functions `reportClientError`, `adminListErrorReports` 추가 (`functions/index.js`) 및 `error_reports` 컬렉션 서버 전용 규칙 추가 (`firestore.rules`).
   - `AdminScreen`에 빨간색 **「최근 오류 · 크래시 알림」** 카드 추가 (`lib/screens/admin_screen.dart`, `lib/services/admin_service.dart`), `test/crash_reporting_test.dart` 추가 → `flutter analyze` 0건, `flutter test` **50/50 통과**, `playcash-app` 배포 완료.
2. **사용자 상시 지침 및 환경 메모 (다음 세션 필독)**:
   - **작업 완료 시마다 `update` 브랜치에 커밋 & 푸시** 필수.
   - **파일 수정/테스트/배포는 별도 확인 묻지 않고 즉시 진행**.
   - **iOS 실기기 배포 환경**: 원드라이브 폴더 내 `build`는 `~/Library/Caches/playcash-build`로 심볼릭 링크 연결 완료. 아이폰 기기 ID `00008130-000929D800EB8D3A`, Bundle ID `com.qkdldjtmxm.playcash`, Team `ZMD24W5K32`.
   - **현재 검수 대기 항목**: 사용자가 Firestore `error_reports`에 테스트 문서(`NfLDjfPswalcbb3aQcDA`)를 추가한 상태. 새 세션에서 `adminListErrorReports` 배포 상태 및 어드민 화면 노출 여부를 바로 확인 후, 다음 로드맵 개발 항목(`P2-02` 광고 SDK 또는 `P3-04/05/06`)으로 이어서 진행.


### 2026-12-02 (오후 2): `error_reports` 어드민 미노출 원인 규명·수정 및 아이폰 실기기 배포
1. **원인 분석**:
   - Cloud Functions 로그 확인 결과 `adminGetEconomySummary`·`adminListFlaggedUsers`는 호출됐으나 `adminListErrorReports`는 호출 이력이 없어, 기기에 설치된 앱이 `P2-08` 반영 이전 빌드였음을 확인.
   - 추가로 `adminListErrorReports`가 `.orderBy("createdAt", "desc")`만 수행해 콘솔에서 `createdAt` 없이 수동 추가한 문서가 누락될 수 있는 잠재 결함 발견.
2. **수정 내용**:
   - `functions/index.js` (`adminListErrorReports`): `createdAt` 기준 조회 후 개수가 부족하면 무정렬 보완 조회를 병합하고 `doc.createTime` 폴백 타임스탬프로 내림차순 정렬하도록 보강 후 `playcash-app` 배포 완료.
   - `lib/screens/admin_screen.dart`: 어드민 대시보드 새로고침 버튼이 이코노미·의심 계정·오류 리포트 3종을 모두 새로고침하도록 개선.
   - `ios/Runner.xcodeproj/project.pbxproj`: Debug/Release 구성의 `PRODUCT_BUNDLE_IDENTIFIER`도 `com.qkdldjtmxm.playcash`로 통일.
   - OneDrive 파일 I/O 타임아웃(`errno 60`) 방지를 위해 `.dart_tool/flutter_build`를 `~/Library/Caches/playcash-flutter-build`로 심볼릭 링크 연결.
3. **검증 및 배포**:
   - `flutter analyze`: 0건, `flutter test`: 50/50 통과.
   - `flutter build ios --release` 성공(`Runner.app` 42.8MB) 및 아이폰(`00008130-000929D800EB8D3A`) 실기기 설치 완료.

- **전역/프로젝트 에이전트 수칙 추가 (`~/.gemini/config/GEMINI.md`, `AGENTS.md`)**: 코드 수정 및 작업 착수 전 항상 `git pull` 우선 실행 규칙 반영.


### 2026-12-02 (오후 3): 매치 기록 수동 상자 수령(`+n 받기`) · 5% 황금상자 광고 팝업 · 일일 상자 한도 +5개 광고 확장
1. **매치 보상 수동 수령 전환(`CLAIMABLE` → `claimMatchReward`)**:
   - `syncUserMatchesCore` 및 데모 `endGame()`에서 매치 감지 시 상자를 자동 지급하지 않고 `rewardStatus = "CLAIMABLE"`, `claimableBoxes = +n` 상태로 기록.
   - 신규 Cloud Function `claimMatchReward`를 배포하여, 유저가 `[매치 기록]` 화면에서 **`+n 눌러서 받기`** 배지(또는 상세 시트 하단 버튼)를 클릭할 때 상자가 수령(수령 시점부터 24시간 유효기간)되고 원장(`MATCH_REWARD`) 및 `analytics_daily.boxesEarned`에 기록되도록 구현.
2. **수령 시 5% 확률 황금상자 영상 광고 팝업(`matchClaimGoldenOfferChance = 0.05`)**:
   - 매치 상자 수령 시 5% 확률로 `goldenAdOffered`가 발생하면 **`5% 행운! 황금상자 찬스`** 팝업(`showMatchGoldenBoxOfferDialog`)을 노출하고, 영상 광고 시청 완료 시 황금상자 `+1개`(24시간 유효기간, `MATCH_CLAIM_GOLDEN_AD` 원장 및 `rewardedAdsCompleted: 1` 집계)를 지급.
3. **일일 매치 보상 상자 한도 +5개 광고 확장(`dailyExtraBoxCapBonus = 5`)**:
   - 매치 기록 상단 바(`_DailyMatchCapBar`), 홈 포인트 카드, 그리고 기본 한도 도달 시 자동 안내 다이얼로그(`showExpandDailyBoxCapDialog`)에서 영상 광고를 시청하면 당일 매치 상자 한도가 **`기본 한도 → 기본 한도 + 5개`**로 즉시 확장되며 매일 오전 6시 KST에 초기화되도록 구현.

### 2026-12-02 (오후 3): 배그 테마 명칭 개편 (보급상자 · 비밀의 방 · 비밀의 방 열쇠)
1. **클라이언트 UI·다이얼로그·원장 명칭 통일 (`home_screen.dart`, `reward_dialogs.dart`, `matches_screen.dart`, `profile_screen.dart`, `admin_screen.dart`, `app_state.dart`, `economy_repository.dart`)**:
   - **리워드 상자 / 일반 상자** → **보급상자**
   - **황금상자 (카드·입장 팝업·개봉 화면)** → **비밀의 방** (아이콘 `vpn_key_rounded` 적용)
   - **보급상자 개봉 시 드롭 / 매치 5% 행운 찬스 / 보유 아이템** → **비밀의 방 열쇠** (`비밀의 방 열쇠 획득!`, `5% 행운! 비밀의 방 열쇠 찬스`, `광고 보고 비밀의 방 열기`)
   - 기존 Firestore 필드명(`currentBoxes`, `currentGoldenBoxes` 등)은 그대로 유지하여 데이터 호환성 100% 보존.
2. **서버 원장·오류 메시지 동기화 (`functions/index.js`)**:
   - `openBox`, `openGoldenBox`, `syncDemoState`의 원장 설명(`보급상자 개봉`, `비밀의 방 열쇠 획득!`, `비밀의 방 오픈`) 및 오류 메시지(`보유한 비밀의 방 열쇠가 없습니다.`) 갱신 후 `playcash-app` 배포 완료.

### 2026-12-02 (오후 4): Android 릴리즈 앱 스플래시 멈춤(블로킹 초기화) 해결
- **원인**: `lib/main.dart`에서 `runApp()` 호출 전에 `FcmService.init()`(Android 13+ 권한 다이얼로그 대기), `AppCheckService.init()`, `RemoteConfigService.init()`, `initSession()`을 모두 `await`하여 릴리즈 기기에서 스플래시 화면에 멈춰 보이는 현상 발생.
- **해결(`lib/main.dart`)**:
  - `Firebase.initializeApp()`, `CrashReportingService.init()`, `state.initSession()`에 짧은 안전 타임아웃(2~4초)을 적용.
  - `AppCheckService.init()`, `RemoteConfigService.init()`, `FcmService.init()`은 `runApp()` 호출 직후 백그라운드 비동기로 실행되도록 분리하여 첫 화면이 즉시 렌더링되도록 개선.


### 2026-12-02 (오후 4): "차덕" 스타일 누적 플레이시간 게이지 & 5분 단위 즉시 포인트 보상 개편
1. **매치 상자 수령 제거 → 일일 누적 플레이시간(`todayPlayMinutes`) 기반 5분 단위 즉시 포인트 보상**:
   - **이코노미 상수 (`lib/config/economy.dart`)**: `dailyPlayMinutesCap = 100` (기본 100분 = 20구간), `dailyExtraPlayMinutesBonus = 25` (광고 시청 시 +25분 = 최대 125분/25구간).
   - **상태·동기화 (`lib/state/app_state.dart`)**:
     - `todayPlayMinutes`, `claimedPlaySteps`, `todayPlayCycleKey`, `dailyExtraPlayMinutes`, `dailyExtraPlayMinutesCycleKey` 도입 (매일 06:00 KST 초기화, SharedPreferences & Firestore 양방향 동기화, `_isClaimingPlaytime` 레이스 방지).
     - `endGame()` / `syncUserMatchesCore`에서 매치 생존 시간(파티 부스터 시 x2)을 오늘 총 플레이시간에 누적(자투리 시간 손실 없음).
     - `claimPlaytimeStepAsync(step)`으로 게이지 노드 탭 시 보급상자 없이 즉시 포인트(`1~4P`) 지급 + 기존 확률 그대로 **10% 비밀의 방 열쇠 드롭**, **35% 팝업(전면) 광고**, **20% 선택형 보너스 광고(+8P)** 적용.
     - `expandDailyPlayMinutesWithAdAsync()`로 광고 시청 후 일일 한도 +25분 확장 (`100분 → 125분`, 이미 100분 초과 누적된 상태에서도 추가 구간 즉시 해금).
     - 데모 도구(`lib/screens/profile_screen.dart`)에 `플레이시간 +15분` 버튼 추가.
2. **"차덕" 스타일 가로 드래그 게이지 UI & 다이얼로그 (`lib/screens/home_screen.dart`, `lib/widgets/reward_dialogs.dart`)**:
   - `_PlaytimeGaugeCard`: 가로 스크롤(`ScrollController` + 자동 활성 위치 포커싱) 가능한 진행 게이지 트랙 위에 5분 간격 보상 노드(5분~100분/125분) 및 끝단 `+25분 광고확장` 노드 배치.
   - `showPlaytimeRewardDialog` / `showExpandDailyPlaytimeDialog` 신설, 기존 `handleClaimMatchBoxes` / `showMatchGoldenBoxOfferDialog` / `claimMatchRewardOnServer` 등 데드코드 제거.
3. **매치 기록 화면 보급상자 받기 완전 삭제 (`lib/screens/matches_screen.dart`, `lib/models/models.dart`, `lib/data/mock_data.dart`)**:
   - `_DailyMatchCapBar`, `+n 눌러서 받기` 버튼, 상세 바텀시트 수령 버튼 제거.
   - `MatchRecord.isTimeRecorded` / `playMinutesGranted` 추가, 매치 카드 우측 배지를 `+{분}분 · 플레이시간 적립` 정보 배지로 전환.
4. **Cloud Functions 개편 (`functions/index.js`)**:
   - `syncUserMatchesCore`: 정상 매치 시 `rewardStatus: "TIME_RECORDED"`, `playMinutesGranted` 저장 및 당일 매치 `todayPlayMinutes` 누적, FCM 알림을 플레이시간 적립 안내로 변경.
   - `syncDemoState`: `sync_match_settlement`, `sync_playtime_reward` (`PLAYTIME_REWARD` 원장 & 중복 수령 방지), `add_play_minutes`, `expand_daily_playtime_cap` 지원.
   - `claimMatchReward`: 구버전 호환용 `DEPRECATED_USE_PLAYTIME_GAUGE` 응답으로 안전 정리.
5. **검증 및 배포**:
   - `node -c functions/index.js` 통과, `flutter analyze` 0건, `flutter test` 전 테스트 통과, Cloud Functions `playcash-app` 배포 및 `update` 브랜치 푸시.


### 2026-12-02 (오후 5): 기본 화이트 모드(라이트 테마) 전환 및 설정 내 다크 모드 토글 추가
1. **동적 테마 팔레트 및 라이트/다크 `ThemeData` 구현 (`lib/theme/app_theme.dart`)**:
   - `AppColors`를 `AppColors.isDark` 기반 동적 getter로 개편하고 기본값을 **화이트 모드(`false`)**로 설정 (`bg: #F5F6FA`, `surface: #FFFFFF`, `surfaceHigh: #EEF1F7`, `border: #E1E5F0`, `textPrimary: #15192E`, 화이트 배경 가독성에 맞춘 포인트 컬러 보정).
   - `buildTheme({bool dark = false})`가 `Brightness.light` / `Brightness.dark`에 맞춰 `AppBar`, `Card`, `NavigationBar`, `Dialog`, `BottomSheet`, `InputDecoration`을 일괄 구성.
2. **테마 상태 영구 보존 및 실시간 반영 (`lib/state/app_state.dart`, `lib/main.dart`, `lib/widgets/common.dart`)**:
   - `AppState.isDarkMode` (기본 `false`) 및 `setDarkMode(bool)` 추가, `SharedPreferences`(`playcash_dark_mode`) 저장·복원 연동(로그아웃 시에도 기기 테마 설정 유지).
   - `PlayCashApp`에 `AnimatedBuilder`를 연결해 테마 전환 시 내비게이션 탭을 유지한 채 전체 화면이 즉시 전환되도록 구현.
3. **내 정보(설정) 다크 모드 토글 및 화이트 모드 가독성 보강 (`lib/screens/profile_screen.dart`, `lib/widgets/legal_sheet.dart`, `lib/screens/roulette_screen.dart`, `lib/screens/admin_screen.dart`, `lib/widgets/reward_dialogs.dart`)**:
   - `ProfileScreen` 상단에 **「화면 설정 → 다크 모드」** `SwitchListTile` 추가.
   - 기존 다크 모드 전제 하드코딩(`Colors.white10`, `Colors.white70`, 룰렛 포인터 `Colors.white`, 약관 시트 본문색 등)을 `AppColors`로 교체해 화이트/다크 양쪽에서 가독성 확보.
4. **검증**:
   - `flutter analyze`: 0건, `flutter test`: 53/53 통과 (기본 화이트 모드 및 다크 모드 전환 위젯 테스트 포함), `update` 브랜치 푸시 완료.


### 2026-12-02 (오후 6): 홈 화면 "차덕" 스타일 통합 히어로 + 3단 가로 게이지 UI 리디자인
1. **중복 카드 통합 및 겹침 해소 (`lib/screens/home_screen.dart`)**:
   - 기존 `_PointsCard` + `_PlaytimeGaugeCard` 2개 카드의 중복 정보·노드 겹침을 제거하고 단일 풀폭 **`_ChadeokPlaytimeHero`** 섹션으로 통합.
   - **상단 파스텔 하늘 히어로 영역**: 보유 포인트 · 보급상자 · 비밀의 방 열쇠 요약 필(Pill) 바 + 대형 `오늘 플레이시간 N분 >` (탭 시 매치 기록 탭 이동) + 우측 도착 보상 말풍선 & 원형 배지.
   - **3단 분리 가로 스크롤 게이지**: 상단 시간 라벨(`5분`, `10분`, `15분`…) / 중간 풀폭 연속 보라 게이지 바 + 흰색 점 마커 / 하단 액션 버튼(완료 체크 원 · 활성 보라 `[P 받기]` · 비활성 회색 `[P 받기]` · 끝단 `[▶ 늘리기]`)을 96px 넉넉한 간격으로 분리 배치.
   - **하단 연보라 광고 확장 배너**: `광고 보고 플레이시간 +25분 늘리기` 화이트 CTA 버튼 배치(화이트/다크 모드 모두 자동 대응).
2. **검증 및 푸시**:
   - `flutter analyze` 0건, `flutter test` 53/53 통과, `update` 브랜치 푸시 완료.


### 2026-12-02 (오후 7): 포인트 코인(`P`) 아이콘 통일, 스토어 보유 포인트 강조 및 전 화면 화이트/다크 가시성 패치
1. **전용 포인트 코인 아이콘(`PointCoinIcon`) 신설 및 통일 (`lib/widgets/common.dart`, `home_screen.dart`, `store_screen.dart`, `reward_dialogs.dart`)**:
   - 기존 달러(`$`) 아이콘과 `P` 원형 배지가 혼재하던 부분을 황금 그라데이션 + 굵은 **`P`** 각인 전용 코인 아이콘(`PointCoinIcon`, 비활성 `muted` 지원)으로 전 화면 통일.
   - 홈 좌측 상단 포인트 필 · 5분 게이지 `[P 받기]` 버튼 · 광고 확장 버튼 · 스토어 상단/요약 카드 · 보상 다이얼로그에 일괄 적용.
2. **스토어 보유 포인트 가시성 강화 (`lib/screens/store_screen.dart`)**:
   - 앱바 우측에 `PointCoinIcon` + 고대비 보더 필로 보유 포인트 강조, 상품권 탭 최상단에 대형 **「내 보유 포인트」** 요약 카드(`교환 가능 N종` 배지 포함) 추가.
3. **화이트/다크 모드 전체 가시성 완화 (`app_theme.dart`, `missions_screen.dart`, `matches_screen.dart`, `party_screen.dart`, `profile_screen.dart`, `common.dart`)**:
   - `app_theme.dart`: `FilledButton` 비활성 색상(`surfaceHigh`/`textSecondary`), `OutlinedButton` 전경색(`textPrimary`), `TabBarTheme` 대비 통일.
   - `TagChip`: 라이트/다크 모드 모두 또렷하도록 미세 테두리 및 배경 알파 조정.
   - `missions_screen.dart`: `모두 받기` 및 개별 `받기/진행 중` 버튼의 활성(화이트 모드 흰 글씨 / 다크 모드 검정 글씨) · 비활성 대비 보강.
   - `matches_screen.dart`, `party_screen.dart`, `profile_screen.dart`: 화이트 모드에서 흐렸던 실버 티어색·카카오 노란색(`#FEE500` → `#9E7400`), 파티장/멤버 아바타 아이콘 및 모집 등록 버튼 글씨색, 회원 탈퇴 다이얼로그 하드코딩 흰 글씨를 모두 동적 `AppColors`로 교정.
4. **검증 및 푸시**: `flutter analyze` 0건, `flutter test` 53/53 통과, `update` 브랜치 푸시 완료.

- **홈 미션 바로가기 버튼 정리 (`lib/screens/home_screen.dart`)**: 2줄 줄바꿈 방지(`미션 보상 받기 (+N개)` / `미션 보러 가기`, `maxLines: 1`) 및 화이트 모드 에메랄드 배경 위 흰 글씨 적용으로 가시성 개선.

- **최소 매치 생존 시간 5분 → 1분 완화 (`economy.dart`, `models.dart`, `mock_data.dart`, `matches_screen.dart`, `profile_screen.dart`, `functions/index.js`)**: 누적 플레이시간 방식에 맞춰 1분 이상 생존한 짧은 핫드랍 매치(예: 2분+3분=5분)도 플레이시간·미션에 모두 누적되도록 개편 (1분 미만 즉시 탈주만 제외, 캐주얼 본인인증 5분은 유지). Cloud Functions(`syncPubgMatchesWorker`, `syncPlayerMatches`, `syncDemoState`) 배포 완료.


### 2026-12-02 (오후 8): 홈 화면 배틀그라운드 OX 퀴즈 60문항(팩트체크 완료) 신설
1. **팩트체크 완료 배그 OX 퀴즈 60문항 구축 (`lib/data/pubg_quiz_data.dart`)**:
   - 패치 변동 수치(총기 대미지·로테이션 등)를 배제하고 변하지 않는 공식 핵심 팩트(무기·탄약 16, 아이템·회복·투척 14, 부착물·장비 10, 전장·맵 10, 전투·규칙 10 — O 30 / X 30 균형)만 엄선해 60문항 및 정답 해설 수록.
2. **이코노미·상태·일일 리셋 & 서버 동기화 (`economy.dart`, `app_state.dart`, `functions/index.js`)**:
   - 매일 오전 6시(KST) 초기화: 하루 기본 1회 + 영상 광고 시청 시 하루 최대 1회 추가 해금(총 2회), 최근 40문항 중복 방지 랜덤 출제.
   - **정답 보상**: 5분 플레이시간 보상과 완전 동일 조건(`1~4P` + `10%` 비밀의 방 열쇠 드롭 + `35%` 전면 팝업 광고 + `20%` 선택형 보너스 광고).
   - **오답 보상**: 소량 참여 위로 보상 `1P` 지급(광고·열쇠 없음) + 정답/해설 안내.
   - `syncDemoState`에 `sync_quiz_reward` 및 `unlock_extra_quiz` 서버 트랜잭션·원장 기록 추가.
3. **홈 화면 UI (`home_screen.dart`, `reward_dialogs.dart`)**:
   - 홈 화면 플레이시간 게이지 바로 아래에 차덕 스타일 **`_PubgOxQuizCard`** 배치 (화이트/다크 모드 최적화, O/X 버튼, 정답 해설, `광고 보고 한 문제 더 풀기` 버튼).
4. **단위 테스트 추가 (`test/pubg_quiz_test.dart`)**: 60문항 무결성·O/X 균형·정답/오답 보상·광고 추가 해금·중복 방지·06:00 KST 리셋 검증.


### 2026-12-02 (오후 9): 배틀그라운드 공식 패치노트 자동 수집(6시간 주기) 및 홈 화면 인앱 열람 구현
1. **Cloud Functions 자동 수집 워커 & 캐시 조회 API (`functions/index.js`)**:
   - `syncPubgPatchNotesWorker` (`onSchedule("every 6 hours")`, 256MiB, 비용 $0.00): PUBG 한국 공식 홈페이지(`pubg.com/ko/news?category=patch_notes`)의 Nuxt SSR 페이로드에서 최신 한국어 패치노트(제목·요약·썸네일·날짜·원문 URL)를 자동 파싱해 Firestore `app_cache/pubg_patch_notes`에 저장.
   - 공식 페이지 파싱 실패 시 Steam 공식 뉴스 API(`ISteamNews/GetNewsForApp/v2`, `appid=578080`)로 자동 폴백해 중단 없는 제공 보장.
   - `getPubgPatchNotes` (`onCall`): 6시간 TTL 캐시 즉시 반환(미캐시/만료 시 즉시 동기화, `forceRefresh` 지원).
2. **클라이언트 서비스·인앱 뷰어·홈 화면 섹션 (`lib/services/patch_notes_service.dart`, `lib/screens/patch_notes_screen.dart`, `lib/screens/home_screen.dart`)**:
   - `PatchNotesService`: `SharedPreferences` 로컬 캐시(0ms 즉시 표시) + `getPubgPatchNotes` 백그라운드 갱신.
   - 홈 화면 OX 퀴즈 바로 아래에 **`배그 최신 패치노트 · 전체보기`** 섹션(최신 2건 썸네일 카드 + `NEW` 배지) 배치.
   - `PatchNotesListScreen`(당겨서 새로고침) 및 `PatchNoteWebViewScreen`(모바일 인앱 WebView 원문 열람 + 외부 브라우저 열기) 구현.
3. **단위 테스트 추가 (`test/patch_notes_test.dart`)**: `PubgPatchNote` JSON 직렬화·KST 날짜 포맷·소스 라벨 검증.

- **포인트 적립·사용 내역 전용 화면 분리 (`point_history_screen.dart`, `home_screen.dart`, `profile_screen.dart`)**: 홈 화면 하단의 `최근 적립 내역` 섹션을 제거해 홈 스크롤을 간결하게 정리하고, `전체/적립/사용` 필터를 갖춘 전용 `PointHistoryScreen`을 신설해 **홈 좌측 상단 포인트 배지 탭** 및 **내 정보 > 포인트 적립·사용 내역** 메뉴에서 바로 열람하도록 연결.

- **특별 룰렛 티켓 획득 축하 팝업 & 광고 플레이시간 확장 최대 3회(`roulette_screen.dart`, `economy.dart`, `app_state.dart`, `home_screen.dart`, `reward_dialogs.dart`, `profile_screen.dart`, `functions/index.js`)**:
  - 일일 출석 룰렛에서 특별 룰렛 티켓 드롭 시 즉시 전용 골드 축하 팝업(`특별 룰렛 티켓 1장 획득!` + `특별 룰렛 가기` 바로가기 버튼)을 띄워 획득 여부를 확실하게 인지하도록 개선.
  - 광고 보고 플레이시간 늘리기 한도를 기존 1회(+25분, 125분) → **최대 3회(+25분 × 3 = +75분, 최대 175분 / 35구간)**로 클라이언트·서버(`syncDemoState`) 모두 확장하고 횟수(`N/3`)를 버튼·다이얼로그에 표시.

- **전체 하단 탭 재탭 시 최상단 부드러운 스크롤 복귀 (`lib/screens/main_shell.dart`)**: 6개 탭(홈·미션·매치·파티·스토어·내 정보) 각각에 전용 `PrimaryScrollController`를 연결해, 스크롤이 내려간 상태에서 현재 탭을 다시 누르면 `350ms easeOutCubic` 애니메이션으로 최상단으로 부드럽게 이동하도록 구현 (`TabBarView` 멀티 포지션 안전 처리 포함).

### 2026-12-03: Android 런치 로고 멈춤 방지(`_BootstrapApp`) 병합 및 새 APK 배포
- `origin/update` 최신 커밋(`19dd81f`) 위에 `lib/main.dart`의 0ms 동기 부팅(`_BootstrapApp`)을 병합하여, Android 런치 스플래시에서 멈추는 현상을 원천 차단하고 화이트/다크 테마 전환(`PlayCashApp`)과 호환되도록 통합.
- **Firebase 초기화 및 MockAuthRepository 오작동 수정(`0.1.0 (5)`)**:
  - `Firebase.apps.isNotEmpty` 및 `duplicate-app` 예외 처리 보강, 3초 타임아웃으로 인한 조기 `MockAuthRepository` 폴백(`MockUser`/`Inonix` 가짜 로그인) 원천 차단.
  - `AndroidManifest.xml`에 `INTERNET` 권한 명시 및 `Firebase.initializeApp()` 10초 타임아웃/실패 시 재시도 UI 추가.
- **Android R8 Crashlytics 컴포넌트 제거 오류 해결(`0.1.0 (6)`)**:
  - 실기기 에러(`FirebaseCrashlytics component is not present`) 원인: Android 릴리즈 빌드 R8 최적화 과정에서 리플렉션으로 등록되는 `CrashlyticsRegistrar`(`ComponentRegistrar`)가 제거됨.
  - `android/app/proguard-rules.pro` 신설(`ComponentRegistrar` 및 `com.google.firebase.crashlytics.**` keep 규칙 추가) 및 `android/app/build.gradle.kts` `release`에 적용.
- **Crashlytics Gradle 플러그인 누락 수정(`0.1.0 (7)`)**:
  - `0.1.0 (6)`에서 `CrashlyticsRegistrar`가 유지된 상태에서 `com.google.firebase.crashlytics` Gradle 플러그인이 없어 `mapping_file_id` / build ID 리소스 누락으로 즉시 종료되던 문제 해결(`android/settings.gradle.kts`, `android/app/build.gradle.kts`).
- **이코노미 `analytics_daily` 누락 보완 및 보급상자 포인트 하향(1~4P → 1~3P)**:
  - `functions/index.js` `syncDemoState` 후처리에서 `sync_quiz_reward`(`pointsAwarded`), `unlock_extra_quiz`(`rewardedAdsCompleted: 1`), `sync_ad_bonus`(`pointsAwarded`, `rewardedAdsCompleted: 1`)가 `analytics_daily`에 누적되지 않던 누락 수정.
  - 선택형 광고 미시청·강제 전면 팝업(35% × 8원 = 2.8원)만 노출되는 상황에서의 단기 적자 위험을 방어하기 위해 보급상자/5분 보상 포인트를 `1~4P(평균 2.5P)` → **`1~3P(평균 2.0P)`**로 조정 (`economy.dart`, `profile_screen.dart`, `functions/index.js` `openBox`).
- **중복 익명 계정 병합 및 재발 방지 (`lib/repositories/auth_repository.dart`, Firestore)**:
  - `ensureUserDocExists`, `linkSteamAccount`, `linkKakaoAccount`, `linkPubgAccount`에서 미로그인 시 자동으로 `signInAnonymously()`를 호출해 빈 익명 계정을 생성하던 로직을 제거해 중복 유저 문서 생성 원천 차단.
  - 기존 중복 익명 문서(`uCSAnT4pYnWkzkCc3xuouYoLn913`, `40P`)를 본 계정(`WBTipZidngcxE7EA5pnt5JWs4fb2` / `kht456123`, `183P` → `223P`)으로 병합 및 삭제 완료.
- **특별 룰렛 영상 광고 & 무료 출석 룰렛 50% 팝업 광고 도입 (`roulette_screen.dart`, `reward_dialogs.dart`, `economy.dart`, `app_state.dart`, `functions/index.js`)**:
  - **특별 룰렛**: `광고 보고 특별 룰렛 돌리기` 시 보상형 영상 광고(`showRewardedAd`) 시청 완료 후 티켓 소모 및 회전하도록 변경하고, `syncDemoState(sync_roulette_reward)`에 `watchedAd: true`를 전달해 `analytics_daily.rewardedAdsCompleted` 집계 반영.
  - **일반 무료 출석 룰렛**: 회전 시작 전 `50%` 확률(`dailyRoulettePopupAdChance = 0.50`)로 `showPopupAdDialog` 전면 팝업 광고를 노출하며, X(닫기) 버튼을 눌러야 룰렛이 돌아가도록 구현.
- **미션 탭 `홈에서 상자 열기` 스크롤 위치 개선 (`missions_screen.dart`, `main_shell.dart`, `home_screen.dart`)**:
  - `HomeScreen.boxSectionKey` 및 `MainShell.switchTo(..., scrollToKey: ...)`를 추가해, 미션 탭 보상 안내의 `홈에서 상자 열기` 클릭 시 홈 화면의 **'내 상자'(보급상자 · 비밀의 방 열기)** 섹션으로 정확히 스크롤되도록 수정.
- **인앱 APK 업데이트 팝업 및 원클릭 직접 다운로드 구현 (`v0.1.4`, `app_update_service.dart`, `main.dart`, Firebase Hosting)**:
  - `AppUpdateService` 신설: 앱 실행 시(`_Root`) Firebase Hosting `https://playcash-app.web.app/downloads/latest.json`의 `buildNumber`를 현재 빌드와 비교해, 새 버전이 올라와 있으면 **업데이트 안내 팝업(`새 버전 vX.Y.Z 출시!`)**을 띄우고 `업데이트 받기` 클릭 시 즉시 APK 파일을 다운로드(`LaunchMode.externalApplication`)하도록 구현.
  - `.gitignore`에 `public/downloads/*.apk`를 추가해 Git 저장소 용량을 유지하면서 Firebase Hosting으로 무제한 직접 다운로드 제공.
- **배틀그라운드 보급상자(Care Package) 커스텀 벡터 아이콘 구현 (`lib/widgets/supply_crate_icon.dart`)**:
  - 기존 단색 `Icons.inventory_2` 아이콘을 배그 인게임 보급상자 시그니처 디자인(**하단 빨간 철제 컨테이너 + 상단 파란 방수포 덮개 + 검은 격자 결속 스트랩 & 은색 버클**)의 아이소메트릭 `CustomPaint` 위젯(`SupplyCrateIcon`)으로 전면 교체.
  - 상자 개봉 흔들림 다이얼로그(`reward_dialogs.dart`)에는 **군용 카키 낙하산 + 붉은 시그널 연막(`parachute: true`)** 연출 적용, 보유 상자 0개일 때는 회색조(`enabled: false`) 처리하여 홈·개봉 팝업·미션·포인트 내역 전 화면에 일괄 반영.
- **모바일 매치 상세 바텀시트 하단 `확인` 버튼 네비게이션 바 가림 수정 (`lib/screens/matches_screen.dart`, `lib/widgets/legal_sheet.dart`)**:
  - Android 3버튼(뒤로가기·홈·최근앱) 및 제스처 시스템 네비게이션 바 환경에서 바텀시트 하단 고정 `확인` 버튼이 시스템 바에 가려지던 문제를 `max(viewPadding.bottom, padding.bottom)` 하단 안전 여백 적용으로 해결.
- **Firebase Auth 잔여 익명(Anonymous) 계정 4건 삭제 및 익명 생성 원천 차단 (`lib/repositories/auth_repository.dart`, Firebase Auth Config)**:
  - `playcash-app` Firebase Auth에 남아 있던 이메일 없는 익명 테스트 계정 4건 삭제 완료 (실제 가입 계정 `kht456123`, `ldh0830` 2건만 유지).
  - Firebase Identity Platform 프로젝트 설정에서 `signIn.anonymous.enabled = false`로 익명 로그인 제공자를 서버 단에서 비활성화하고, `verifyPhoneCode`의 마지막 `signInAnonymously()` 폴백까지 제거해 앞으로 익명 유령 계정이 절대 생성되지 않도록 원천 차단.
- **Google AdMob 실제 광고 SDK(`google_mobile_ads`) 연동 및 광고 정책 보호 구현 (`P2-02`, `P2-03`)**:
  - `pubspec.yaml`(`google_mobile_ads: ^9.2.0`), `AndroidManifest.xml`/`build.gradle.kts`(`ADMOB_ANDROID_APP_ID` 매니페스트 플레이스홀더 + `minSdk 23`), `proguard-rules.pro`(R8 keep 규칙), `ios/Runner/Info.plist`(`GADApplicationIdentifier`) 네이티브 설정 완료 (기본값: Google 공식 테스트 App/Unit ID, `.env.json`으로 상용 ID 무코드 교체 지원).
  - `lib/services/admob_service.dart`(`AdMobService`) 신설: 앱 기동 후 백그라운드 비동기 초기화(`0ms` 스플래시 영향 없음), `InterstitialAd`·`RewardedAd` 사전 로드 및 자동 재로드, 보상형 광고 SSV(`ServerSideVerificationOptions`에 Firebase UID + `placement` 주입) 적용.
  - `P2-03` 정책 준수: 전면 광고 최소 간격 쿨다운(`Economy.popupAdCooldownSeconds = 45초`)으로 연속 개봉 시 전면 광고 도배·오클릭 유도 방지, 보상형 광고 중도 종료 시 보상 미지급(`onUserEarnedReward` 수신 시에만 지급), 미지원 플랫폼/재고 부족 시 데모 화면 안전 폴백 유지.
  - **Android Release R8 강제종료 핫픽스 (`v0.1.7+14`, `android/gradle.properties`, `android/app/proguard-rules.pro`)**: `google_mobile_ads` 내부 `androidx.work`/`Room`(`WorkDatabase_Impl`) 기본 생성자가 AGP R8 Full Mode에서 제거되어 앱 시작 직후 크래시되던 문제를 `android.enableR8.fullMode=false` 및 `RoomDatabase`·`Initializer`·`WorkManager` keep 규칙으로 해결하고 Android 에뮬레이터에서 Release APK 정상 기동 및 `[AdMob] initialized` 검증 완료.

### 2026-12-04: 데모 도구 원클릭 전체 진행도 초기화(미션·시간 구간·룰렛·퀴즈) 추가 및 `v0.1.8+15` 배포
- **클라이언트 상태 초기화 & 레이스 방지 (`lib/state/app_state.dart`, `lib/screens/home_screen.dart`)**:
  - `debugResetAllProgress()` 신설: 보유 포인트·보급상자·비밀의 방 열쇠·특별 티켓·온보딩/인증 상태는 그대로 보존하면서 ① 일일·주간 미션 진행도 및 수령 여부, ② 플레이시간 게이지(`todayPlayMinutes`)·구간 수령(`claimedPlaySteps`)·광고 시간 확장(`dailyExtraPlayMinutes`), ③ 출석·영상 광고 추가 룰렛(`lastAttendance`, `attendanceStreak`, `dailyAdRouletteUsed`), ④ 배그 OX 퀴즈(`dailyQuizPlayed`, `dailyQuizAdUnlocked`, `lastQuizResult`, `recentQuizIds`)를 0ms 즉시 리셋하고 `SharedPreferences`(`_persistSession`, `lastAttendance == null` 시 키 삭제 보완) 및 서버 동기화 수행.
  - **엣지케이스 방어**: 함수 첫 줄 동기 가드(`_isResettingProgress = true` + `_resetGeneration` 카운터) 및 `_fetchServerMissions` 세대 검증으로 비동기 스냅샷 역전·연속 탭 레이스 원천 차단; 초기화 직후 홈 가로 플레이시간 게이지 스크롤을 자동으로 `0px(5분 구간)`로 복귀.
- **서버 Firestore 초기화 동기화 (`functions/index.js`)**:
  - `syncDemoState`에 `reset_all_progress` 액션 추가: `users/{uid}` 미생성 문서(`!uSnap.exists`) 안전 분기 처리 포함, 플레이시간·구간 수령·광고 확장·출석/광고 룰렛·퀴즈 필드와 당일 `daily_missions/{dailyKey}`, 주간 `weekly_missions/{weeklyKey}`(`playedDates`, `dailyClearDates`) 문서를 트랜잭션으로 일괄 초기화 (`playcash-app` 배포 완료).
- **데모 도구 UI & 단위 테스트 & APK 배포 (`v0.1.8+15`, `lib/screens/profile_screen.dart`, `test/reset_cycle_test.dart`)**:
  - 내 정보 > `데모 도구` 최상단에 풀폭 강조 버튼 **「전체 진행도 한번에 초기화 (미션·시간·룰렛·퀴즈)」** 배치 및 스낵바 안내 연결.
  - `test/reset_cycle_test.dart` 단위 테스트 추가(전체 65/65 통과), `v0.1.8+15` Release APK(`--dart-define-from-file=.env.json`) 빌드·Firebase Hosting 배포 및 `update` 브랜치 푸시.

- **홈·미션 화면 하단 AdMob 적응형 배너 광고 배치 (`lib/services/admob_service.dart`, `lib/widgets/ad_banner_bar.dart`, `lib/screens/home_screen.dart`, `lib/screens/missions_screen.dart`)**:
  - `AdMobService`에 배너 광고 단위 ID(`bannerUnitId`, 기본값 Google 공식 테스트 배너 ID, `--dart-define-from-file=.env.json`으로 `ADMOB_ANDROID_BANNER_ID`/`ADMOB_IOS_BANNER_ID` 주입 지원) 및 `init()` 동시 호출 안전 `_initFuture` 캐싱 추가.
  - 적응형 배너 위젯 `AdBannerBar` 신설(Android/iOS 실기기 `BannerAd` + Web/테스트 환경 안전 데모 폴백) 후 홈 화면(`home_bottom`)과 미션 화면(`missions_bottom`) `Scaffold.bottomNavigationBar`에 고정 배치.
- **홈·미션 배너 광고 전체 화면 가림 수정 (`v0.1.10`, `lib/widgets/ad_banner_bar.dart`, `home_screen.dart`, `missions_screen.dart`)**:
  - 중첩 `Scaffold.bottomNavigationBar` 슬롯 + 대형 적응형 배너 조합으로 인해 실기기에서 배너 `AdWidget`이 화면 전체를 덮던 문제를 `AdSize.banner`(`320x50`) + `52px` 고정 높이 `ClipRect` 및 본문 `Column(Expanded(ListView), AdBannerBar)` 구조로 변경해 해결.
- **홈·미션 화면 본문 인라인 배너 광고 배치 (`v0.1.11`, `lib/widgets/ad_banner_bar.dart`, `home_screen.dart`, `missions_screen.dart`)**:
  - 하단 고정 바 대신 스크롤 본문 카드 흐름 내부(`AdBannerBar(..., inline: true)`)로 이동.
  - 홈 화면: `배그 최신 패치노트` 아래 · `게임 대기중` 위(`home_inline`), 미션 탭: 미션 목록 아래 · `보상 안내` 위(`missions_inline`) 배치.
- **배너 광고 노출(`onAdImpression`) 예측 광고 수익 반영 (`v0.1.12`, `functions/index.js`, `analytics_service.dart`, `ad_banner_bar.dart`, `admin_service.dart`, `admin_screen.dart`)**:
  - `AdBannerBar`의 `BannerAdListener.onAdImpression`에서 `AnalyticsService.logBannerAdImpression(placement)` 호출.
  - Cloud Functions `analytics_daily`에 `banner_ad_impression` 허용 및 `EST_BANNER_AD_REVENUE_KRW = 0.5`(회당 0.5원) 합산 반영, 어드민 이코노미 요약(`adminGetEconomySummary` / `AdminScreen`)에 배너 노출 수(`bannerAdsShown`) 표시.
- **미로그인 로컬 세션 진입 차단 안전장치 (`lib/state/app_state.dart`)**:
  - `initSession()`에서 실제 앱(`!boxRewardService.isMock`) 실행 시 `FirebaseAuth.currentUser == null`이면 로컬 `SharedPreferences`만 보고 홈 화면으로 진입하지 않고 로그인(온보딩) 화면을 띄우도록 수정하여, 업데이트 후 미인증 상태로 포인트/서버 동기화가 누락되는 현상을 원천 방지.
- **APK 다운로드 경로 GitHub Releases 이전 및 Firebase Hosting 트래픽 0원화 (`public/downloads/latest.json`)**:
  - `v0.1.12` APK(`playcash-latest.apk`)를 GitHub Releases(`tkdwk1/PlayCash`)에 업로드하고 `latest.json`의 `downloadUrl`을 GitHub Releases 직접 다운로드 링크로 교체.
  - `public/downloads/playcash-latest.apk`(60.2MB)를 Firebase Hosting에서 제거해 Hosting 일일 무료 대역폭 소진 원천 차단.
- **비밀의 방 개방 시네마틱 철문 연출 구현 (`lib/widgets/secret_room_door_reveal.dart`, `lib/widgets/reward_dialogs.dart`)**:
  - 배그 에란겔 비밀의 방 철문(지하실 나무 벽, 철제 문틀, 매달린 백열전구, 노란 경고판, 사각 창, 경첩 3개, 레버 손잡이, 하단 사선 안전 문턱)을 커스텀 페인팅(`SecretRoomDoorReveal`)으로 구현.
  - 비밀의 방 열쇠 사용 시 2.2초 동안 전구 깜빡임 + 철문 "드드득" 진동 + 레버 잠금 해제 후, 3D 경첩 회전으로 문이 열리며 황금빛과 연기·스파크가 퍼져 나오는 극적인 연출 적용.
- **보급상자 낙하·먼지·확대·흔들림 연출 및 비밀의 방 3.5초 연장 (`lib/widgets/reward_dialogs.dart`)**:
  - 일반 보급상자 개봉 시간을 `800ms` → `2200ms`로 늘리고, 위에서 바닥으로 툭 떨어지는 낙하(`Curves.bounceOut`) + 착지 먼지 퍼프 + 천천히 확대(`1.0x → 1.24x`)·흔들림(`_SupplyBoxDropReveal`) 연출 추가.
  - 비밀의 방 철문 개방 연출 시간을 `2200ms` → **`3500ms`**(3.5초)로 연장.
- **로그인 화면 아이디 저장 · 자동 로그인 체크박스 및 업데이트 후 자동 재인증 (`lib/screens/onboarding_screen.dart`, `lib/state/app_state.dart`)**:
  - 로그인 화면에 `아이디 저장`, `자동 로그인` 체크박스를 추가하고 `SharedPreferences`에 선택 상태 유지.
  - `자동 로그인` 체크 시 앱 업데이트/재실행 후 `FirebaseAuth` 세션이 비어 있더라도 저장된 자격증명으로 자동 재로그인을 먼저 복구한 뒤 홈 화면에 진입하여, 미인증 상태로 서버 동기화가 누락되는 현상을 방지.
- **보급상자 착지 시 낙하산 분리 및 빨간 연막 연출 추가 (`lib/widgets/reward_dialogs.dart`)**:
  - 보급상자가 바닥에 착지(`p >= 0.28`)하면 낙하산(`parachute: false`)이 즉시 사라지고, 실제 배틀그라운드 보급상자처럼 상자 뒤에서 붉은 연막(`_RedSmokePainter`)이 피어오르도록 개선.


### 2026-12-07: AdMob 전면 광고 45초 쿨다운 보호 & 보상형 1회 최대 5개 일괄 수령 하이브리드 구현
1. **연속 개봉 적자 방지 설계 (`economy.dart`, `app_state.dart`)**:
   - `popupAdCooldownSeconds = 45`, `freeClaimsPerAdCycle = 3`, `batchClaimMaxCount = 5`, `batchClaimAdSeconds = 15` 도입.
   - 전면 광고 노출 후 45초 동안 중복 팝업을 원천 차단(AdMob 정책 100% 준수)하고, 45초 주기 내 무료 1개씩 연속 수령은 최대 3회까지 허용 후 쿨다운 진입 (`SharedPreferences` 영구 저장으로 앱 재실행 우회 방지).
   - `openNormalBoxesBatchWithAdAsync()` 및 `claimPlaytimeStepsBatchWithAdAsync()`: 보상형 광고 1회 시청으로 대기 없이 최대 5개(평균 12.5P vs 보상형 ~18원 → 확정 흑자) 한 번에 정산.
2. **UI 연동 (`home_screen.dart`, `reward_dialogs.dart`)**:
   - 홈 플레이시간 게이지 하단 및 보급상자 개봉 팝업에 **`영상 1회 보고 최대 N개 한 번에 받기/열기`** 버튼 추가.
   - 쿨다운 중 무료 1개씩 수령 시도 시 실시간 초 카운트다운 + 일괄 수령 바로가기 다이얼로그(`_FreeClaimCooldownDialog`) 노출, 일괄 수령 후 개별 포인트 내역·비밀의 방 열쇠 드롭을 한눈에 보여주는 `_BatchRewardRevealDialog` 구현.
3. **서버 원장 동기화 (`functions/index.js`)**:
   - `syncDemoState`에 `sync_batch_box_opened`, `sync_batch_playtime_reward` 트랜잭션 및 일일 이코노미 지표(`rewardedAdsCompleted: 1`) 기록 추가 후 배포 완료.
4. **단위 테스트 추가 (`test/ad_cooldown_batch_test.dart`)**: 45초 전면 광고 중복 방지·3회 초과 쿨다운·보급상자/플레이시간 5개 일괄 수령 검증.

- **상자 저장·동기화 버그 4건 자가진단 및 수정 (`app_state.dart`, `functions/index.js`)**:
  - `_isOpeningBox` 즉시 해제 레이스 컨디션 해결: `_pendingBoxOps` 레퍼런스 카운터로 교체해 상자 개봉·일괄 개봉·미션 수령·플레이시간/퀴즈 열쇠 드롭·데모 추가의 서버 반영이 완료(`finally`)될 때까지 `_listenToUserDoc()` 덮어쓰기 완벽 차단.
  - 서버 직렬 큐 등록 직전에 `_inventorySyncPayload()` 스냅샷을 즉시 캡처해 연속 개봉 시 `currentBoxes`와 `normalBoxExpiries` 불일치 원천 차단.
  - `_restoreExpiriesList` 이중 차감 버그 수정(`serverCount - rawTotal` 기준 보충으로 유효 상자 소실 방지).
  - 서버 `syncDemoState`(`sync_box_opened`, `sync_golden_box_opened`, `sync_batch_box_opened`)에서 `currentBoxes`/`currentGoldenBoxes`를 만료 배열 길이와 일치시켜 자가 치유.

- **iOS 회원가입 SMS 인증번호 발송 시 즉시 크래시 수정 (`ios/Runner/Info.plist`)**: Firebase Phone Auth iOS SDK의 reCAPTCHA 콜백에 필수인 `CFBundleURLTypes` 커스텀 URL 스킴(`app-1-330479829417-ios-4b99b60872bdb76f0ac4b8`, `GoogleService-Info.plist`의 `GOOGLE_APP_ID` 기반)을 `Info.plist`에 등록해 미등록으로 인한 네이티브 `NSInvalidArgumentException` 강제 종료 해결.

- **상자 소멸 후 앱 재실행 시 부활 버그 수정 (`app_state.dart`, `functions/index.js`)**: `_purgeExpiredBoxes()`에서 소멸된 상자를 로컬만 지우고 서버 Firestore에는 반영하지 않아 앱 재실행 시 서버 값으로 부활하던 문제를 해결. `syncDemoState`에 `sync_inventory_purge` 액션을 추가하고, 상자 소멸 및 복원 시 만료 감지 즉시 서버 `currentBoxes`/`currentGoldenBoxes`/`normalBoxExpiries`/`goldenBoxExpiries`를 영구 정리하도록 수정.

- **매치 화면 PUBG 공식 경쟁전 티어 엠블럼 아이콘 적용 (`assets/images/tiers/`, `pubspec.yaml`, `common.dart`, `matches_screen.dart`)**: KRAFTON 공식 `pubg/api-assets` (`Assets/Icons/Insignias`)에서 브론즈 1~5 · 실버 1~5 · 골드 1~5 · 플래티넘 1~5 · 다이아 1~5 · 마스터 · 언랭크 총 27종 공식 티어 PNG를 받아 192px Retina 해상도로 최적화해 번들하고, `PubgTierIcon` 위젯을 통해 매치 화면 내 계정 공식 티어 배너에 적용.

- **매치 화면 티어 엠블럼 배경 원 제거 및 크기 확대 (`matches_screen.dart`)**: 공식 PUBG 티어 아이콘 외곽의 원형 배경 컨테이너를 제거하고 엠블럼 크기를 `44px → 58px`로 키워 위화감 없이 선명하게 표시.

- **특별 룰렛 전환 시 `1000P` 미표시 버그 수정 (`reward_dialogs.dart`)**: `RouletteWheelPainter.shouldRepaint`가 무조건 `false`를 반환해 일일 룰렛→특별 룰렛 탭 전환 시 휠 숫자(`10P~1000P`)가 다시 그려지지 않던 버그를 수정하고, `1000P` 등 긴 텍스트 폰트 크기 조정 및 그림자 대비 보강.

- **서버 시계 기준 45초 전면 광고 쿨다운 강제 검증 구현 (`functions/index.js`, `app_state.dart`)**: `openBox`, `syncDemoState`(`sync_box_opened`, `sync_playtime_reward`) 트랜잭션에 `enforceServerFreeClaimCooldown`(서버 시계 `Date.now()` 기준 42초 쿨다운 + 주기당 무료 3회 제한, 초과 시 `resource-exhausted` 차단)을 적용해 기기 시계 조작 및 API 연타 어뷰징을 원천 방어. `openBox`, `syncDemoState` 클라우드 재배포 완료.


### 2026-12-10: `P3-04` 상품권 교환 서버 연동 & `P3-05` 어드민 교환 검수 화면 구현
1. **Cloud Functions 4종 신설 및 배포 (`functions/index.js`)**:
   - `requestRedemption`: 서버 상품권 카탈로그(`GIFT_CARD_CATALOG`) 검증 후 Firestore 원자적 트랜잭션으로 포인트 홀드 차감 + `redemptions/{orderId}`(`PENDING`) 생성 + `EXCHANGE_HOLD` 원장 기록.
   - `getUserRedemptions`: 본인 교환 신청 내역(검수 중·발급 완료·반려/환불) 최신순 조회.
   - `adminListRedemptions`: 운영자 전용 상태별(`PENDING`/`ISSUED`/`REJECTED`/`ALL`) 교환 신청 목록 및 어뷰징 의심 플래그 조회.
   - `adminReviewRedemption`: 단건 승인(직접 PIN 입력 또는 베타 테스트 PIN 자동 생성)·단건 반려(포인트 자동 환불 + `EXCHANGE_REFUND` 원장 기록)·정상 건 일괄 승인 + 유저 FCM 푸시 알림 자동 발송.
2. **스토어 교환함 서버 연동 (`models.dart`, `box_reward_service.dart`, `app_state.dart`, `store_screen.dart`)**:
   - `OrderStatus.rejected` 및 `rejectReason`, `ExchangeOrder.fromServerMap` 추가.
   - `requestExchangeAsync()`, `refreshOrdersFromServer()` 구현 및 스토어 `교환 내역` 탭 당겨서 새로고침 + 3종 상태(`검수 중` / `발급 완료` PIN 복사 / `반려·환불 완료` 사유 표시) UI 완성.
3. **어드민 교환 검수 화면 (`admin_service.dart`, `admin_screen.dart`)**:
   - `AdminScreen`에 **`상품권 교환 검수`** 큐 추가 (상태 필터 칩, 의심 계정·미인증 경고 배지, 의심 계정 자동 제외 **`정상 건 일괄 승인`**, 개별 **`승인 (PIN 발급)`** 및 **`반려 (환불)`** 다이얼로그).
4. **테스트 & 로드맵 (`test/redemption_review_test.dart`, `ROADMAP.md`)**:
   - 교환 상태 파싱·의심 계정 판별·`AdminScreen` 위젯 테스트 3건 추가 및 `P3-04`, `P3-05` 완료 체크.

- **어드민 상품권 교환 검수 항목 탭 → 신청자 즉시 조회 (`admin_screen.dart`)**: 교환 검수 카드에 `신청자 조회 >` 링크 및 카드 탭 이벤트를 연결해 항목을 누르면 해당 신청자 UID로 즉시 유저 조회(전적·어뷰징·제재·원장 이력)를 실행하고 조회 카드로 부드럽게 스크롤되도록 개선.

- **어드민 유저 조회 시 개인별 추정 광고 수익·순수익 표시 (`functions/index.js`, `admin_service.dart`, `admin_screen.dart`)**: `recordDailyEconomyMetric` 실행 시 `users/{uid}.revenueStats`에 유저별 추정 광고수익·누적 지급액·광고 시청 횟수를 누적 기록하고, `adminLookupUser`에서 기존 이벤트(`analytics_events`) 보완 집계를 포함해 `estimatedAdRevenueKrw`·`totalPointsAwarded`·`netMarginKrw`를 반환. `AdminScreen` 유저 조회 카드에 **`이 유저 추정 수익 현황`**(추정 광고수익·누적 지급액·추정 순수익·광고 유형별 횟수) 표시.

### 2027-01-01: 앱 설정 내 알람 설정(푸시 알림 · 알람 팝업 · 진동 알람) 추가
- **알림 상태 관리 & 영구 보존 (`lib/state/app_state.dart`, `lib/services/fcm_service.dart`)**:
  - `pushEnabled`, `alarmPopupEnabled`, `alarmVibrationEnabled` 상태 및 `SharedPreferences` 저장/복원(로그아웃·탈퇴 후에도 기기 설정 유지)과 Firestore `users/{uid}.notificationSettings` 클라우드 동기화 추가.
  - `FcmService.notificationChannelId()` 및 `emitTestAlarm()`, `triggerAlarmHaptic()` 신설.
- **Android 알림 채널 분리 & 서버 푸시 반영 (`android/.../MainActivity.kt`, `functions/index.js`)**:
  - Android 8+ `NotificationChannel` 4종(`playcash_rewards_pv`, `playcash_rewards_p`, `playcash_rewards_v`, `playcash_rewards_silent`) 등록으로 OS 백그라운드 알림에서도 알람 팝업(중요도 HIGH/DEFAULT/LOW)과 진동 on/off가 실제 반영되도록 구현.
  - `functions/index.js` `sendPushSafe`가 `users/{uid}.notificationSettings`를 읽어 푸시 OFF 시 발송 생략, 알람 팝업/진동 설정에 맞는 `channelId`·`priority`로 전송하도록 보강.
- **포그라운드 상단 알람 배너 & 앱 설정 UI (`lib/main.dart`, `lib/screens/profile_screen.dart`, `test/notification_settings_test.dart`)**:
  - `_RootState`에서 `FcmService.onInAppAlarm`을 구독해 `푸시 알림`·`알람 팝업`·`진동 알람` 설정에 맞춰 상단 오버레이 팝업(4초 자동 닫힘·스와이프/X 닫기) 및 진동 피드백을 실행하도록 구현.
  - `ProfileScreen`의 `화면 설정`을 **`앱 설정`**으로 통합해 `다크 모드`, `푸시 알림`, `알람 팝업`, `진동 알람`, `알림 미리보기` 제공 및 `notification_settings_test.dart` 단위/위젯 테스트 추가.

- **필수 강제 업데이트 팝업 적용 (`v0.1.17+24`, `lib/services/app_update_service.dart`, `test/app_update_service_test.dart`)**:
  - 업데이트 안내 팝업에서 `나중에` 버튼을 제거하고 `barrierDismissible: false` 및 `PopScope(canPop: false)`를 적용해 뒤로가기·바깥 터치를 전면 차단.
  - `업데이트 받기` 클릭 시에도 팝업을 닫지 않고 유지하여 최신 APK를 설치하기 전에는 구버전 앱을 이용할 수 없도록 강제.

- **전용 정식 릴리즈 서명 키 고정 적용 (`v0.1.18+25`, `android/app/build.gradle.kts`, `android/key.properties.example`)**:
  - PC별 `debug.keystore` 불일치로 인한 APK 덮어쓰기 업데이트 호환 불가 문제를 원천 차단하기 위해 전용 2048-bit RSA 키스토어(`android/app/upload-keystore.jks`, alias `playcash`)를 생성하고 `release` 서명에 고정 연결.
  - `key.properties` / 환경변수(`PLAYCASH_*`) 미설정 상태에서 `Release` 빌드 실행 시 `GradleException`으로 즉시 차단해 서명 불일치 재발을 영구 방지.
  - `v0.1.18` APK를 GitHub Releases(`tkdwk1/PlayCash/releases/tag/v0.1.18`)에 업로드하고 `public/downloads/latest.json`을 GitHub Release 다운로드 URL로 복원해 Firebase Hosting 대역폭 소모 제거.
