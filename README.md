# 스팀캐시 (SteamCash) – Flutter 프로토타입

게이머를 위한 실시간 보상형 컴패니언 앱의 **모바일 프로토타입**입니다.
백엔드/PUBG API 없이 목업 데이터로 전체 흐름을 체험할 수 있습니다.

## 프로젝트 문서
| 문서 | 내용 |
|---|---|
| [ROADMAP.md](ROADMAP.md) | 1인 개발 로드맵 (단계별 작업·완료 기준·진행률) |
| [docs/roadmap.html](docs/roadmap.html) | 로드맵 대시보드 (브라우저로 열기) |
| [docs/PLAN_REVIEW.md](docs/PLAN_REVIEW.md) | 기획서 검토 결과 (리스크·보완점) |
| [docs/EXTERNAL.md](docs/EXTERNAL.md) | 외부 준비물 (키·계정·계약·상담) 목록 |
| [docs/WORK_LOG.md](docs/WORK_LOG.md) | 프로토타입 구현 및 기획·이코노미 고도화 상세 작업 기록 |

작업 완료 시: `powershell -File tool/roadmap.ps1 -Done P0-03` → 진행률과 대시보드 자동 갱신

## 실행 방법

```bash
# 1) 플랫폼 폴더(android/ios/web 등) 생성 - 기존 lib/ 코드는 덮어쓰지 않음
flutter create . --project-name steamcash --org com.steamcash

# 2) 패키지 설치 & 실행
flutter pub get
flutter run            # 에뮬레이터/실기기
flutter run -d chrome  # 브라우저로 빠르게 확인
```

> Flutter 3.27 이상 필요. 외부 패키지 의존성 없음.

## 데모 시나리오

1. **온보딩**: 본인인증(인증번호 `123456`) → Steam 로그인(목업) → PUBG 닉네임 입력/소유 검증
2. **홈**: `게임 시작 감지` → 몇 초 대기(1초 = 1분) → `게임 종료 감지` → 정산(몰아보기) 시트
3. **상자 개봉**: 리워드 상자 → 포인트, 확률로 황금상자 드롭 → 광고(목업) 시청 후 개봉
4. **출석/룰렛**: 출석 체크, 7일 연속 시 룰렛 티켓 (내 정보 > 데모 도구에서 티켓 지급 가능)
5. **파티**: 파티 참가 요청(내 전적 전송) 또는 직접 모집 → 요청 수락 → 부스터 활성화 후 게임 시작
6. **스토어**: 상품권 교환 → 검수 중 → 5초 후 PIN 발급

## 구조

```
lib/
├─ main.dart                 # 앱 진입점, 온보딩/메인 분기
├─ config/economy.dart       # 기획서의 n 값(보상 단가·확률·한도) 모음  ← 0단계 가정표
├─ models/models.dart        # 매치, 상품권, 파티, 적립 내역 모델
├─ data/mock_data.dart       # 목업 데이터 (추후 API 클라이언트로 교체)
├─ state/app_state.dart      # ChangeNotifier 기반 전역 상태 + 비즈니스 로직
├─ theme/app_theme.dart      # 로드맵 문서 톤의 다크 테마
├─ widgets/                  # 공통 위젯, 상자/광고/룰렛/정산 연출
└─ screens/                  # 온보딩, 홈, 매치, 파티, 스토어, 내 정보
```

## 실서비스 전환 시 교체 포인트

| 프로토타입 | 실서비스 |
|---|---|
| `AppState` 내부 보상 계산 | **서버에서 계산** 후 결과만 내려받기 (클라 조작 방지) |
| `linkSteam()` 목업 | Steam OpenID 2.0 (웹뷰/외부 브라우저 + 딥링크) |
| `verifyPubgNickname()` | PUBG API 플레이어 조회 + Steam 보유게임/플레이시간 대조 (서버) |
| `verifyPhone()` | KCB/PASS 본인인증 모듈 |
| `_FakeAdPage` | `google_mobile_ads` RewardedAd (서버 사이드 검증 콜백 사용) |
| `startGame/endGame` 버튼 | 서버가 PUBG `/players` → `/matches` 폴링으로 자동 감지, FCM 푸시 |
| 상품권 PIN 목업 | 상품권 발급사 API (베타: 수동 검수) |
| `AppScope` (InheritedNotifier) | 규모가 커지면 Riverpod 등으로 이전 |

> PUBG API 키는 반드시 서버에만 두고 앱 코드에 넣지 마세요.
