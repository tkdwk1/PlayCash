/// 기획서의 "n" 값들을 한 곳에 모아둔 이코노미 파라미터.
/// [플레이시간 누적 게이지 개편 - 목표 마진율 ~15% (유저 환원율 ~85%)]
///  - 매치 누적 플레이시간 5분마다 즉시 포인트 보상 1회 (일일 기본 100분 = 20구간, 광고 확장 시 +25분 = 125분/25구간)
///  - 일일 미션함 8종 (12보급상자) + 주간 미션 7종 (20보급상자)는 별도 지급
///  - 5분 플레이 보상 & 보급상자: 1~4P (평균 2.5P), 팝업(전면) 광고 35%
///  - 비밀의 방 열쇠: 10% 드롭, 8~22P (평균 15.0P, 보상형 광고 필수)
///  - 선택형 보너스 광고: 매 개봉/수령 시 20% 제안, +8P (보상형 광고 필수)
///  - 일일 출석 룰렛: 최대 300P (가중평균 4.46P)
///  - 특별 룰렛 (연속 3일+ 출석 시 25% 드롭): 최대 1,000P (티켓당 가중평균 19.64P, 일할 4.91P)
///
/// ■ 하루 최대치(32상자 + 출석/특별룰렛) 달성 시 일일 수지타산 (1P = 1원)
///   - 기대 지급액: 일반(80.0P) + 황금(48.0P) + 선택형광고(25.6P) + 출석룰렛(4.46P) + 특별룰렛(4.91P) = 162.97 P
///   - 기대 광고수익: 팝업전면 11.2회(78.4원) + 황금보상형 3.2회(57.6원) + 선택형보상형 3.2회(57.6원) = 193.60 원
///   → 일일 순마진 +30.63원 (목표 광고 마진율 약 15.8% 달성)
///
/// ■ [상자 유효기간 · 주간 미션] (Step 16)
///   - 보유 상자(일반·황금)는 받은 시점부터 24시간 뒤 개별 소멸 → 며칠·몇 주씩 쌓아두기 불가
///   - 일일 미션은 매일 06:00, 주간 미션 7종(총 20상자)은 매주 수요일 06:00(KST) 초기화
///   - 상자 1개당 기대 지급 4.8P vs 기대 광고수익 6.05원(선택형 광고 50% 시청 가정) → 상자 추가 지급은 마진 +
class Economy {
  Economy._();

  // ── P1-10: Remote Config 런타임 오버라이드 값 (초기값 = 아래 기본 상수) ──
  static int runtimeDailyBoxCap = dailyBoxCap;
  static int runtimeMinutesPerBox = minutesPerBox;
  static int runtimeNormalBoxMin = normalBoxMin;
  static int runtimeNormalBoxMax = normalBoxMax;
  static double runtimeGoldenDropRate = goldenDropRate;
  static int runtimeGoldenBoxMin = goldenBoxMin;
  static int runtimeGoldenBoxMax = goldenBoxMax;
  static double runtimePopupAdChance = popupAdChance;
  static double runtimeAdOfferChance = adOfferChance;
  static int runtimeAdOfferReward = adOfferReward;
  static int runtimePartyBoosterMultiplier = partyBoosterMultiplier;

  /// Firebase Remote Config에서 받아온 유효한 이코노미 파라미터를 반영
  static void applyRemoteOverrides({
    int? dailyBoxCap,
    int? minutesPerBox,
    int? normalBoxMin,
    int? normalBoxMax,
    double? goldenDropRate,
    int? goldenBoxMin,
    int? goldenBoxMax,
    double? popupAdChance,
    double? adOfferChance,
    int? adOfferReward,
    int? partyBoosterMultiplier,
  }) {
    if (dailyBoxCap != null && dailyBoxCap > 0) runtimeDailyBoxCap = dailyBoxCap;
    if (minutesPerBox != null && minutesPerBox > 0) runtimeMinutesPerBox = minutesPerBox;
    if (normalBoxMin != null && normalBoxMin > 0) runtimeNormalBoxMin = normalBoxMin;
    if (normalBoxMax != null && normalBoxMax >= runtimeNormalBoxMin) {
      runtimeNormalBoxMax = normalBoxMax;
    }
    if (goldenDropRate != null && goldenDropRate >= 0 && goldenDropRate <= 1) {
      runtimeGoldenDropRate = goldenDropRate;
    }
    if (goldenBoxMin != null && goldenBoxMin > 0) runtimeGoldenBoxMin = goldenBoxMin;
    if (goldenBoxMax != null && goldenBoxMax >= runtimeGoldenBoxMin) {
      runtimeGoldenBoxMax = goldenBoxMax;
    }
    if (popupAdChance != null && popupAdChance >= 0 && popupAdChance <= 1) {
      runtimePopupAdChance = popupAdChance;
    }
    if (adOfferChance != null && adOfferChance >= 0 && adOfferChance <= 1) {
      runtimeAdOfferChance = adOfferChance;
    }
    if (adOfferReward != null && adOfferReward >= 0) runtimeAdOfferReward = adOfferReward;
    if (partyBoosterMultiplier != null && partyBoosterMultiplier >= 1) {
      runtimePartyBoosterMultiplier = partyBoosterMultiplier;
    }
  }

  // ── 3.1 일일 획득 리워드 ──
  /// 매치 생존 5분당 받는 시간 보상(게이지 구간)의 일일 기본 최대 개수 (20구간 = 100분)
  static const int dailyBoxCap = 20;

  /// 일일 누적 플레이시간 보상 기본 최대 한도(분) — 기본 100분 (5분 x 20구간)
  static const int dailyPlayMinutesCap = 100;

  /// 런타임 기준 일일 누적 플레이시간 보상 기본 최대 한도(분)
  static int get runtimeDailyPlayMinutesCap =>
      runtimeDailyBoxCap * runtimeMinutesPerBox;

  /// 영상 광고 시청 시 일일 매치 보상 한도 추가 확장 개수 (5구간 = +25분, 매일 오전 6시 KST 초기화)
  static const int dailyExtraBoxCapBonus = 5;

  /// 영상 광고 시청 시 일일 누적 플레이시간 보상 한도 확장(분) — 1회당 +25분
  static const int dailyExtraPlayMinutesBonus = 25;

  /// 영상 광고로 일일 플레이시간 한도를 늘릴 수 있는 최대 횟수 (최대 3회 → +75분, 총 175분)
  static const int dailyExtraPlayMinutesMaxCount = 3;

  /// 영상 광고로 늘릴 수 있는 최대 추가 플레이시간(분) (25분 × 3회 = 75분)
  static int get dailyExtraPlayMinutesMaxTotal =>
      dailyExtraPlayMinutesBonus * dailyExtraPlayMinutesMaxCount;

  /// 일일 미션함 8종 총 상자 수
  static const int dailyMissionTotalBoxes = 12;

  /// 주간 미션 7종 총 상자 수 (일일 한도와 별도 지급, 주 1회 초기화)
  static const int weeklyMissionTotalBoxes = 20;

  // ── 상자 유효기간 · 초기화(리셋) 주기 (KST 기준) ──
  /// 상자 유효기간: 받은 시점부터 24시간 뒤 소멸 (상자 1개마다 개별 적용, 일반·황금 공통)
  static const Duration boxLifetime = Duration(hours: 24);

  /// 소멸 임박 경고 기준: 남은 유효기간이 이 시간 이하인 상자가 있으면 홈에 "곧 소멸돼요" 표시
  static const Duration boxExpiryWarning = Duration(hours: 3);

  /// 일일 초기화 시각(시). 이 시각에 일일 미션 진행도·일일 상자 한도·출석 룰렛이 초기화됩니다.
  static const int dailyResetHour = 6;

  /// 주간 미션 초기화 요일 (DateTime.monday=1 … DateTime.sunday=7). 해당 요일 [dailyResetHour]시에 초기화
  static const int weeklyResetWeekday = DateTime.wednesday;

  /// 리셋 판정 기준 시간대 (KST = UTC+9)
  static const Duration resetTimeZoneOffset = Duration(hours: 9);

  /// 시간 보상: 생존 5분당 기본 상자 1개 지급
  static const int minutesPerBox = 5;

  /// 일반 상자 포인트 범위 (1~3P, 평균 2.0P)
  static const int normalBoxMin = 1;
  static const int normalBoxMax = 3;

  // ── 3.2 희귀 황금상자 ──
  /// 일반 상자 개봉 시 황금상자 추가 드롭 확률 (10%)
  static const double goldenDropRate = 0.10;

  /// 황금상자 개봉용 보상형 광고 길이(초) - 기획: 15~30초
  static const int goldenAdSeconds = 15;

  /// 황금상자 포인트 범위 (8~22P, 평균 15.0P)
  static const int goldenBoxMin = 8;
  static const int goldenBoxMax = 22;

  // ── 팝업(전면) 광고 (일반 상자 개봉마다 확률 노출) ──
  /// 일반 상자 개봉마다 팝업 광고가 뜰 확률 (35%)
  static const double popupAdChance = 0.35;

  /// 팝업 광고 닫기(X) 버튼이 활성화되기까지의 시간(초)
  static const int popupAdCloseDelaySeconds = 3;

  /// 전면 광고 45초 쿨다운 주기당 허용되는 무료 1개씩 연속 수령/개봉 최대 횟수 (3회 초과 시 대기 또는 5개 일괄 광고 수령)
  static const int freeClaimsPerAdCycle = 3;

  /// 보상형 광고 1회 시청으로 대기 없이 한 번에 수령/개봉할 수 있는 최대 개수 (5개)
  static const int batchClaimMaxCount = 5;

  /// 최대 5개 일괄 수령/개봉용 보상형 광고 길이(초)
  static const int batchClaimAdSeconds = 15;

  /// P2-03 AdMob 정책 보호: 전면(팝업) 광고 연속 노출 최소 간격(초)
  /// - 상자 연속 개봉 등에서 전면 광고가 연달아 뜨며 오클릭을 유도하는 현상을 원천 방지
  static const int popupAdCooldownSeconds = 45;

  // ── 3.4 추가 보너스: 매회 개봉마다 확률 제안되는 선택형 광고 ──
  /// 일반 상자 매 개봉 시 선택형 보너스 광고가 제안될 확률 (20%)
  static const double adOfferChance = 0.20;

  /// 선택형 보너스 광고 시청 시 확정 지급 포인트 (+8P)
  static const int adOfferReward = 8;
  static const int bonusAdSeconds = 10;

  // ── 3.4 출석 룰렛 & 연속 3일+ 확률형 특별 룰렛 (만분율 합계 10,000 기준) ──
  /// 일일 출석 룰렛 보상 테이블 (최대 300P, 가중 평균 4.46P)
  /// 확률: 2P(66.00%), 5P(22.00%), 10P(9.14%), 30P(2.50%), 100P(0.35%), 300P(0.01%)
  static const List<int> dailyRouletteRewards = [2, 5, 10, 30, 100, 300];
  static const List<int> dailyRouletteWeights = [6600, 2200, 914, 250, 35, 1];

  /// 일일 출석 룰렛 영상 광고 시청 추가 회전 가능 횟수 (매일 오전 6시 KST 초기화)
  static const int dailyAdRouletteCap = 2;

  /// 일일 무료 출석 룰렛 회전 전 전면 팝업 광고 노출 확률 (50%)
  static const double dailyRoulettePopupAdChance = 0.50;

  // ── 일일 배그 OX 퀴즈 ──
  /// 하루 기본 퀴즈 횟수 (매일 오전 6시 KST 초기화)
  static const int dailyQuizFreeCap = 1;

  /// 광고 시청 시 하루 추가 퀴즈 횟수 (최대 1회 → 하루 최대 총 2문제)
  static const int dailyQuizAdExtraCap = 1;

  /// 퀴즈 오답 시 지급되는 소량 참여 위로 보상(P)
  static const int quizWrongConsolationPoints = 1;

  /// 퀴즈 추가 문제 해금용 보상형 광고 길이(초)
  static const int quizExtraAdSeconds = 10;

  /// 특별(고단가) 룰렛 티켓이 확률 드롭되기 시작하는 최소 연속 출석 일수 (3일 이상)
  static const int minStreakForSpecialTicket = 3;

  /// 연속 3일 이상 출석 시 매일 출석마다 특별 룰렛 티켓이 드롭될 확률 (25%)
  static const double specialTicketDropRate = 0.25;

  /// 특별 룰렛 보상 테이블 (최대 1,000P, 티켓 1장당 가중 평균 19.64P / 일할 기대값 4.91P)
  /// 확률: 10P(68.44%), 25P(21.00%), 50P(9.00%), 150P(1.30%), 400P(0.25%), 1000P(0.01%)
  static const List<int> specialRouletteRewards = [10, 25, 50, 150, 400, 1000];
  static const List<int> specialRouletteWeights = [6844, 2100, 900, 130, 25, 1];

  // ── 5.2 파티 부스터 ──
  /// 파티 구성 후 동일 매치 참여 시 시간 보상 적립 속도 배수
  static const int partyBoosterMultiplier = 2;

  // ── 7. 어뷰징 방지 ──
  /// 최소 생존 시간(분) — 1분 미만 초단기 즉시 탈주만 제외하고 모두 누적 플레이시간·미션에 반영 (본인인증 캐주얼은 5분 유지)
  static const int minMatchMinutes = 1;

  /// 보상율. 1단계 폐쇄 알파에서는 0.1~0.5로 운영 가능 (기획서 8장)
  static const double rewardRate = 1.0;

  // ── 프로토타입 데모용 ──
  /// 시뮬레이션에서 "1분"에 해당하는 실제 시간
  static const Duration demoMinute = Duration(seconds: 1);

  /// 상품권 교환 수동 검수 소요 시간(데모)
  static const Duration demoReviewDelay = Duration(seconds: 5);
}
