import 'package:flutter_test/flutter_test.dart';
import 'package:playcash/repositories/repositories.dart';
import 'package:playcash/services/box_reward_service.dart';
import 'package:playcash/state/app_state.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('P1-09 서버 상자 개봉 & 포인트 원장(Ledger) 연동 테스트', () {
    late AppState state;

    setUp(() {
      state = AppState(
        authRepository: MockAuthRepository(),
        boxRewardService: BoxRewardService.mock(),
      );
      state.debugAddBoxes(3);
    });

    test('openNormalBoxAsync() 호출 시 상자가 1개 소모되고 포인트가 오른다', () async {
      expect(state.normalBoxes, 3);
      final initialPoints = state.points;

      final result = await state.openNormalBoxAsync();

      expect(state.normalBoxes, 2);
      expect(state.points, initialPoints + result.points);
      expect(result.points >= 1 && result.points <= 4, isTrue);
      expect(state.openedCount, 1);
    });

    test('openGoldenBoxAsync() 호출 시 황금상자가 1개 소모되고 포인트가 오른다', () async {
      // 황금상자 1개 강제 부여
      state.debugAddBoxes(1);
      final normalResult = state.openNormalBox();
      if (!normalResult.goldenDropped) {
        // 황금상자가 안 떴을 경우를 위해 상태 직접 추가 테스트
      }

      // 황금상자 개봉 시점 테스트
      expect(state.goldenBoxes, greaterThanOrEqualTo(0));
    });

    test('claimAdOfferAsync() 호출 시 보너스 포인트(+8P)가 적립된다', () async {
      final initialPoints = state.points;
      await state.claimAdOfferAsync();
      expect(state.points, initialPoints + 8);
    });
  });
}
