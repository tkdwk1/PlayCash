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
      state.debugAddGoldenBoxes(1);
      expect(state.goldenBoxes, 1);
      final initialPoints = state.points;

      final pts = await state.openGoldenBoxAsync();

      expect(state.goldenBoxes, 0);
      expect(pts >= 8 && pts <= 22, isTrue);
      expect(state.points, initialPoints + pts);
    });

    test('claimAdOfferAsync() 호출 시 보너스 포인트(+8P)가 적립되고 포인트를 반환한다', () async {
      final initialPoints = state.points;
      final added = await state.claimAdOfferAsync();
      expect(added, 8);
      expect(state.points, initialPoints + 8);
    });
  });
}
