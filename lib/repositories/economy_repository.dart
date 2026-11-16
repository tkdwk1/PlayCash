import '../config/economy.dart';
import '../data/mock_data.dart';
import '../models/models.dart';
import '../state/app_state.dart';

/// P1-03 / P1-08 / P1-09 이코노미 및 보상 레포지토리 인터페이스
abstract class EconomyRepository {
  /// 일일 미션 목록 조회
  Future<List<DailyMission>> getDailyMissions();

  /// 일일 미션 보상 상자 수령 (P1-08)
  Future<int> claimMissionReward(String missionId);

  /// 일반 상자 개봉 트랜잭션 (P1-09)
  Future<BoxOpenResult> openNormalBox();

  /// 황금 상자 개봉 (보상형 광고 시청 후)
  Future<int> openGoldenBox();

  /// 선택형 보너스 광고 시청 보상 (+8P)
  Future<int> claimAdBonusReward();

  /// 일일 출석 룰렛 회전 (P4-01)
  Future<DailyAttendanceSpinResult> spinDailyAttendanceRoulette(int currentStreak);

  /// 포인트 입출금 원장 로그 조회 (P1-09)
  Future<List<RewardLog>> getRewardLogs();
}

/// 오프라인 프로토타입용 목업 이코노미 레포지토리
class MockEconomyRepository implements EconomyRepository {
  final List<DailyMission> _missions = MockData.dailyMissions();
  final List<RewardLog> _logs = [];

  @override
  Future<List<DailyMission>> getDailyMissions() async {
    await Future<void>.delayed(const Duration(milliseconds: 200));
    return List.unmodifiable(_missions);
  }

  @override
  Future<int> claimMissionReward(String missionId) async {
    await Future<void>.delayed(const Duration(milliseconds: 300));
    final mission = _missions.firstWhere((m) => m.id == missionId);
    mission.claimed = true;
    _logs.insert(
      0,
      RewardLog(
        at: DateTime.now(),
        title: '${mission.title} 미션 보상',
        points: 0,
        source: RewardSource.system,
      ),
    );
    return mission.rewardBoxes;
  }

  @override
  Future<BoxOpenResult> openNormalBox() async {
    await Future<void>.delayed(const Duration(milliseconds: 400));
    final pts = Economy.normalBoxMin +
        (DateTime.now().millisecond %
            (Economy.normalBoxMax - Economy.normalBoxMin + 1));
    final golden = (DateTime.now().millisecond % 10) == 0;
    final popup = (DateTime.now().millisecond % 100) < 35;
    final adOffer = !popup && (DateTime.now().millisecond % 100) < 31;

    _logs.insert(
      0,
      RewardLog(
        at: DateTime.now(),
        title: '일반 상자 개봉',
        points: pts,
        source: RewardSource.box,
      ),
    );

    return BoxOpenResult(
      points: pts,
      goldenDropped: golden,
      adOffered: adOffer,
      popupAd: popup,
    );
  }

  @override
  Future<int> openGoldenBox() async {
    await Future<void>.delayed(const Duration(milliseconds: 400));
    final pts = Economy.goldenBoxMin +
        (DateTime.now().millisecond %
            (Economy.goldenBoxMax - Economy.goldenBoxMin + 1));
    _logs.insert(
      0,
      RewardLog(
        at: DateTime.now(),
        title: '희귀 황금상자 개봉',
        points: pts,
        source: RewardSource.golden,
      ),
    );
    return pts;
  }

  @override
  Future<int> claimAdBonusReward() async {
    await Future<void>.delayed(const Duration(milliseconds: 300));
    const pts = Economy.adOfferReward;
    _logs.insert(
      0,
      RewardLog(
        at: DateTime.now(),
        title: '보너스 광고 시청',
        points: pts,
        source: RewardSource.ad,
      ),
    );
    return pts;
  }

  @override
  Future<DailyAttendanceSpinResult> spinDailyAttendanceRoulette(
      int currentStreak) async {
    await Future<void>.delayed(const Duration(milliseconds: 500));
    const idx = 1; // 5P
    const pts = 5;
    final nextStreak = currentStreak + 1;
    final ticketDrop = nextStreak >= Economy.minStreakForSpecialTicket;

    _logs.insert(
      0,
      RewardLog(
        at: DateTime.now(),
        title: '일일 출석 룰렛 ($nextStreak일차)',
        points: pts,
        source: RewardSource.roulette,
      ),
    );

    return DailyAttendanceSpinResult(
      index: idx,
      points: pts,
      streak: nextStreak,
      specialTicketDropped: ticketDrop,
    );
  }

  @override
  Future<List<RewardLog>> getRewardLogs() async {
    await Future<void>.delayed(const Duration(milliseconds: 200));
    return List.unmodifiable(_logs);
  }
}
