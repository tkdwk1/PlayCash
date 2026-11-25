import 'package:flutter_test/flutter_test.dart';
import 'package:playcash/repositories/repositories.dart';
import 'package:playcash/services/box_reward_service.dart';
import 'package:playcash/state/app_state.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('P1-08 시간 보상 & 일일/주간 미션 8종/7종 서버 보상 연동 테스트', () {
    late AppState state;

    setUp(() {
      state = AppState(
        authRepository: MockAuthRepository(),
        boxRewardService: BoxRewardService.mock(),
      );
    });

    test('미달성 미션 수령 시도 시 상자가 지급되지 않는다', () async {
      final mission = state.dailyMissions.first;
      expect(mission.isCompleted, isFalse);
      expect(mission.canClaim, isFalse);

      final initialBoxes = state.normalBoxes;
      final granted = await state.claimMissionAsync(mission);

      expect(granted, 0);
      expect(state.normalBoxes, initialBoxes);
      expect(mission.claimed, isFalse);
    });

    test('완료된 일일 미션 claimMissionAsync() 호출 시 상자가 지급되고 claimed=true가 된다', () async {
      final mission = state.dailyMissions.first;
      mission.progress = mission.target; // 달성 상태로 변경
      expect(mission.canClaim, isTrue);

      final initialBoxes = state.normalBoxes;
      final reward = mission.rewardBoxes;
      final granted = await state.claimMissionAsync(mission);

      expect(granted, reward);
      expect(state.normalBoxes, initialBoxes + reward);
      expect(mission.claimed, isTrue);
      expect(mission.canClaim, isFalse);
    });

    test('claimAllMissionsAsync() 호출 시 수령 가능한 모든 미션이 일괄 지급된다', () async {
      // 모든 일일 미션을 완료 상태로 전환
      state.debugCompleteAllMissions();
      expect(state.claimableMissionCount, greaterThan(0));

      final claimableCount = state.claimableMissionCount;
      expect(claimableCount, 8);
      final claimableBoxes = state.claimableMissionBoxes;
      final initialBoxes = state.normalBoxes;

      final totalGranted = await state.claimAllMissionsAsync();

      expect(totalGranted, claimableBoxes);
      expect(state.normalBoxes, initialBoxes + claimableBoxes);
      expect(state.claimableMissionCount, 0);
    });
  });
}
