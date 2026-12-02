import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:playcash/screens/admin_screen.dart';
import 'package:playcash/services/admin_service.dart';
import 'package:playcash/services/crash_reporting_service.dart';

void main() {
  group('P2-08 Crashlytics + 오류 알림 테스트', () {
    setUp(() {
      CrashReportingService.mockMode = true;
      CrashReportingService.clearRecentErrors();
    });

    tearDown(() {
      CrashReportingService.mockMode = false;
      CrashReportingService.clearRecentErrors();
    });

    test('치명/비치명 오류가 CrashReportingService 버퍼에 정확히 기록된다', () async {
      await CrashReportingService.recordError(
        StateError('Test non-fatal error'),
        StackTrace.current,
        fatal: false,
        reason: 'unit_test',
      );
      await CrashReportingService.recordError(
        Exception('Test fatal crash'),
        StackTrace.current,
        fatal: true,
        reason: 'unit_test_fatal',
      );

      final list = CrashReportingService.recentErrors;
      expect(list.length, 2);
      expect(list.first.fatal, isTrue);
      expect(list.first.message, contains('Test fatal crash'));
      expect(list.last.fatal, isFalse);
    });

    test('AdminErrorReport.fromJson이 서버 오류 리포트 필드를 올바르게 파싱한다', () {
      final report = AdminErrorReport.fromJson({
        'id': 'rep_1',
        'uid': 'uid_123',
        'message': 'Null check operator used on a null value',
        'platform': 'iOS',
        'appVersion': '0.1.0',
        'fatal': true,
        'context': 'FlutterError',
        'createdAt': '2026-12-02T04:00:00.000Z',
      });

      expect(report.id, 'rep_1');
      expect(report.fatal, isTrue);
      expect(report.platform, 'iOS');
      expect(report.createdAt, isNotNull);
    });

    testWidgets('AdminScreen에 최근 오류·크래시 알림 카드가 노출된다', (tester) async {
      final service = AdminService.mock();
      await tester.pumpWidget(
        MaterialApp(
          home: AdminScreen(adminService: service),
        ),
      );
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('최근 오류 · 크래시 알림 (1건)'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('최근 오류 · 크래시 알림 (1건)'), findsOneWidget);
      expect(find.text('SocketException: PUBG API timeout'), findsOneWidget);
    });
  });
}
