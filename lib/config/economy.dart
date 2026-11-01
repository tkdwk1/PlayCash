/// 기획서의 "n" 값들을 한 곳에 모아둔 이코노미 파라미터.
/// 0단계 "보상 단가(n 값) 가정표"가 확정되면 여기만 수정하면 됩니다.
class Economy {
  Economy._();

  // ── 3.1 일일 획득 리워드 ──
  /// 하루 최대 획득 가능한 기본 리워드 상자 수
  static const int dailyBoxCap = 20;

  /// 시간 보상: n분당 1개
  static const int minutesPerBox = 10;

  /// 일반 상자 포인트 범위
  static const int normalBoxMin = 3;
  static const int normalBoxMax = 15;

  // ── 3.2 황금상자 ──
  /// 일반 상자 개봉 시 황금상자 드롭 확률
  static const double goldenDropRate = 0.15;

  /// 황금상자 개봉용 보상형 광고 길이(초) - 기획: 15~30초
  static const int goldenAdSeconds = 15;
  static const int goldenBoxMin = 50;
  static const int goldenBoxMax = 200;

  // ── 팝업 광고 (일반 상자 개봉 시 확률 노출) ──
  /// 일반 상자 개봉마다 팝업 광고가 뜰 확률
  static const double popupAdChance = 0.2;

  /// 팝업 광고 닫기(X) 버튼이 활성화되기까지의 시간(초)
  static const int popupAdCloseDelaySeconds = 3;

  // ── 3.4 추가 보너스 ──
  /// n회 개봉마다 선택형 고단가 광고 제안
  static const int adOfferEvery = 5;
  static const double adOfferChance = 0.6;
  static const int adOfferReward = 30;
  static const int bonusAdSeconds = 10;

  /// 출석 보상 및 연속 출석 룰렛 티켓
  static const int attendancePoints = 10;
  static const int streakForRouletteTicket = 7;
  static const List<int> rouletteRewards = [10, 30, 50, 100, 300, 1000];
  static const List<int> rouletteWeights = [55, 25, 10, 3, 2, 1];

  // ── 5.2 파티 부스터 ──
  static const int partyBoosterMultiplier = 2;

  // ── 7. 어뷰징 방지 ──
  /// 최소 플레이 시간(분) 미달 매치는 미션 보상 제외
  static const int minMatchMinutes = 5;

  /// 보상율. 1단계 폐쇄 알파에서는 0.1~0.5로 운영 (기획서 8장)
  static const double rewardRate = 1.0;

  // ── 프로토타입 데모용 ──
  /// 시뮬레이션에서 "1분"에 해당하는 실제 시간
  static const Duration demoMinute = Duration(seconds: 1);

  /// 상품권 교환 수동 검수 소요 시간(데모)
  static const Duration demoReviewDelay = Duration(seconds: 5);

  /// 매치 미션 상자 계산 규칙
  static int missionBoxes({required int rank, required int kills}) {
    var boxes = 1; // 완주 기본 1개
    if (rank == 1) {
      boxes += 2; // 치킨
    } else if (rank <= 10) {
      boxes += 1; // TOP 10
    }
    if (kills >= 3) boxes += 1;
    return boxes;
  }
}
