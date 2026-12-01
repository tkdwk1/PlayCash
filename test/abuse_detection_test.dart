import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:playcash/models/models.dart';
import 'package:playcash/screens/admin_screen.dart';
import 'package:playcash/services/admin_service.dart';

void main() {
  group('P2-09 어뷰징 1차 탐지 및 의심 계정 표시 테스트', () {
    test('MatchRecord.fromMap이 ABUSE_FLAGGED 및 BANNED 상태를 올바르게 파싱한다', () {
      final flagged = MatchRecord.fromMap({
        'matchId': 'abuse-1',
        'mapName': 'Baltic_Main',
        'gameMode': 'squad',
        'winPlace': 25,
        'kills': 0,
        'damage': 0,
        'timeSurvivedSec': 400,
        'rewardStatus': 'ABUSE_FLAGGED',
        'boxesGranted': 0,
      });
      expect(flagged.isRewarded, isFalse);
      expect(flagged.rejectReason, '비정상 플레이 감지 (보상 보류)');

      final banned = MatchRecord.fromMap({
        'matchId': 'banned-1',
        'mapName': 'Baltic_Main',
        'gameMode': 'squad',
        'winPlace': 10,
        'kills': 2,
        'damage': 210,
        'timeSurvivedSec': 600,
        'rewardStatus': 'BANNED',
        'boxesGranted': 0,
      });
      expect(banned.isRewarded, isFalse);
      expect(banned.rejectReason, '제재된 계정');
    });

    test('AdminService.mock().listFlaggedUsers()가 어뷰징 의심 계정과 플래그를 반환한다', () async {
      final service = AdminService.mock();
      final list = await service.listFlaggedUsers();
      expect(list.length, 1);
      expect(list.first.isFlaggedAbuse, isTrue);
      expect(list.first.abuseScore, 45);
      expect(list.first.abuseFlags, contains('SUICIDE_ZERO_ACTIVITY'));
    });

    testWidgets('AdminScreen에 어뷰징 의심 계정 카드가 노출된다', (tester) async {
      final service = AdminService.mock();
      await tester.pumpWidget(
        MaterialApp(
          home: AdminScreen(adminService: service),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('어뷰징 의심 계정 (1명)'), findsOneWidget);
      expect(find.text('AFK_Bot_99 (위험도 45)'), findsOneWidget);
    });
  });
}
