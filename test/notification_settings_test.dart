import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:playcash/main.dart';
import 'package:playcash/screens/profile_screen.dart';
import 'package:playcash/services/fcm_service.dart';
import 'package:playcash/state/app_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('앱 알림 설정 (푸시·알람 팝업·진동 알람)', () {
    test('FcmService.notificationChannelId가 팝업/진동 조합에 맞는 채널 ID를 반환한다', () {
      expect(
        FcmService.notificationChannelId(
          popupEnabled: true,
          vibrationEnabled: true,
        ),
        'playcash_rewards_pv',
      );
      expect(
        FcmService.notificationChannelId(
          popupEnabled: true,
          vibrationEnabled: false,
        ),
        'playcash_rewards_p',
      );
      expect(
        FcmService.notificationChannelId(
          popupEnabled: false,
          vibrationEnabled: true,
        ),
        'playcash_rewards_v',
      );
      expect(
        FcmService.notificationChannelId(
          popupEnabled: false,
          vibrationEnabled: false,
        ),
        'playcash_rewards_silent',
      );
    });

    test('알림 설정은 SharedPreferences에 저장·복원되고 로그아웃 후에도 유지된다', () async {
      final s = AppState();
      expect(s.pushEnabled, isTrue);
      expect(s.alarmPopupEnabled, isTrue);
      expect(s.alarmVibrationEnabled, isTrue);

      await s.setAlarmPopupEnabled(false);
      await s.setAlarmVibrationEnabled(false);
      await s.setPushEnabled(false);

      final restored = AppState();
      await restored.initSession();
      expect(restored.pushEnabled, isFalse);
      expect(restored.alarmPopupEnabled, isFalse);
      expect(restored.alarmVibrationEnabled, isFalse);

      await restored.debugLogout();
      expect(restored.pushEnabled, isFalse);
      expect(restored.alarmPopupEnabled, isFalse);
      expect(restored.alarmVibrationEnabled, isFalse);
    });

    testWidgets('내 정보 > 앱 설정에서 푸시 알림, 알람 팝업, 진동 알람을 제어할 수 있다', (tester) async {
      final s = AppState();
      s.debugSkipOnboarding(verified: true);

      await tester.pumpWidget(
        AppScope(
          state: s,
          child: const MaterialApp(home: ProfileScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('앱 설정'), findsOneWidget);
      expect(find.text('푸시 알림'), findsOneWidget);
      expect(find.text('알람 팝업'), findsOneWidget);
      expect(find.text('진동 알람'), findsOneWidget);
      expect(find.text('알림 미리보기'), findsOneWidget);

      final popupFinder = find.widgetWithText(SwitchListTile, '알람 팝업');
      await tester.ensureVisible(popupFinder);
      await tester.pumpAndSettle();
      await tester.tap(popupFinder);
      await tester.pumpAndSettle();
      expect(s.alarmPopupEnabled, isFalse);

      final vibFinder = find.widgetWithText(SwitchListTile, '진동 알람');
      await tester.ensureVisible(vibFinder);
      await tester.pumpAndSettle();
      await tester.tap(vibFinder);
      await tester.pumpAndSettle();
      expect(s.alarmVibrationEnabled, isFalse);

      // 위로 스크롤해 푸시 알림 타일이 AppBar 아래에 가리지 않게 중앙 노출
      await tester.scrollUntilVisible(
        find.widgetWithText(SwitchListTile, '푸시 알림'),
        -120,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      final pushFinder = find.widgetWithText(SwitchListTile, '푸시 알림');
      await tester.tap(pushFinder);
      await tester.pumpAndSettle();
      expect(s.pushEnabled, isFalse);

      // 푸시 알림 OFF 시 서브 스위치는 비활성화됨
      final popupTile = tester.widget<SwitchListTile>(
        find.widgetWithText(SwitchListTile, '알람 팝업'),
      );
      final vibTile = tester.widget<SwitchListTile>(
        find.widgetWithText(SwitchListTile, '진동 알람'),
      );
      expect(popupTile.onChanged, isNull);
      expect(vibTile.onChanged, isNull);
    });

    testWidgets('포그라운드 알람 팝업은 알람 팝업 ON일 때만 상단 배너로 표시된다', (tester) async {
      final s = AppState();
      s.debugSkipOnboarding(verified: true);

      await tester.pumpWidget(PlayCashApp(state: s));
      await tester.pumpAndSettle();

      FcmService.emitTestAlarm(
        title: '테스트 알림 제목',
        body: '테스트 알림 본문',
      );
      await tester.pump();
      await tester.pump();
      expect(find.text('테스트 알림 제목'), findsOneWidget);

      // 4초 자동 닫힘 타이머 완료
      await tester.pump(const Duration(seconds: 5));
      expect(find.text('테스트 알림 제목'), findsNothing);

      // 알람 팝업 끄기 → 배너가 뜨지 않음
      await s.setAlarmPopupEnabled(false);
      FcmService.emitTestAlarm(
        title: '무음 테스트 알림',
        body: '표시되면 안 됨',
      );
      await tester.pump();
      await tester.pump();
      expect(find.text('무음 테스트 알림'), findsNothing);
    });
  });
}
