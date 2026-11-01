import 'package:flutter_test/flutter_test.dart';
import 'package:steamcash/config/economy.dart';
import 'package:steamcash/data/mock_data.dart';
import 'package:steamcash/main.dart';
import 'package:steamcash/state/app_state.dart';

void main() {
  test('일일 상자 한도는 넘지 않는다', () {
    final s = AppState();
    s.debugAddBoxes(Economy.dailyBoxCap + 10);
    expect(s.normalBoxes, Economy.dailyBoxCap);
    expect(s.remainingDailyBoxes, 0);
  });

  test('상자 개봉 시 포인트가 오른다', () {
    final s = AppState()..debugAddBoxes(1);
    final r = s.openNormalBox();
    expect(s.points, r.points);
    expect(s.normalBoxes, 0);
  });

  test('고액권은 포인트 할인이 적용된다', () {
    final s = AppState()..debugAddPoints(100000);
    final card = MockData.giftCards.firstWhere((c) => c.id == 'cul-50k');
    expect(card.pricePoints, 49000);
    expect(s.exchange(card), isTrue);
    expect(s.points, 100000 - 49000);
  });

  testWidgets('온보딩 첫 화면이 뜬다', (tester) async {
    await tester.pumpWidget(SteamCashApp(state: AppState()));
    expect(find.text('스팀캐시'), findsOneWidget);
    expect(find.text('시작하기'), findsOneWidget);
  });
}
