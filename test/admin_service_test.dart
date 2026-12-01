import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:playcash/screens/admin_screen.dart';
import 'package:playcash/services/admin_service.dart';

void main() {
  group('P1-13 운영자 어드민 최소판 테스트', () {
    test('AdminService.mock(): 유저 조회, 포인트 수동 조정, 제재/해제 및 원장 기록이 정상 동작한다', () async {
      final service = AdminService.mock();

      // 1. PUBG 닉네임으로 유저 조회
      final lookup = await service.lookupUser('TGLTN');
      expect(lookup.found, isTrue);
      expect(lookup.user?.uid, 'mock_uid_001');
      expect(lookup.user?.currentPoints, 1250);
      expect(lookup.user?.isBanned, isFalse);

      // 2. 포인트 수동 지급 (+500P)
      final afterAdd = await service.adjustPoints(
        targetUid: 'mock_uid_001',
        delta: 500,
        reason: 'CS 보상 지급',
      );
      expect(afterAdd, 1750);

      // 3. 포인트 수동 차감 (잔액 하한 0 클램프 확인)
      final afterSub = await service.adjustPoints(
        targetUid: 'mock_uid_001',
        delta: -3000,
        reason: '어뷰징 전액 회수',
      );
      expect(afterSub, 0);

      // 4. 유저 제재 및 해제
      await service.setUserBan(
        targetUid: 'mock_uid_001',
        isBanned: true,
        reason: '매크로 반복 적발',
      );
      final bannedLookup = await service.lookupUser('mock_uid_001');
      expect(bannedLookup.user?.isBanned, isTrue);
      expect(bannedLookup.user?.banReason, '매크로 반복 적발');

      await service.setUserBan(
        targetUid: 'mock_uid_001',
        isBanned: false,
        reason: '소명 확인 완료',
      );
      final unbannedLookup = await service.lookupUser('mock_uid_001');
      expect(unbannedLookup.user?.isBanned, isFalse);
      expect(unbannedLookup.user?.banReason, isNull);

      // 원장 감사 로그 4건 누적 확인
      expect(unbannedLookup.ledger.length, 4);
      expect(unbannedLookup.ledger.first.type, 'ADMIN_UNBAN');
    });

    testWidgets('AdminScreen 위젯에서 유저 검색 시 요약 정보와 제재/포인트 조정 UI가 표시된다', (tester) async {
      final service = AdminService.mock();
      await tester.pumpWidget(
        MaterialApp(
          home: AdminScreen(adminService: service),
        ),
      );

      await tester.pumpAndSettle();
      expect(find.text('이코노미 · 이벤트 지표 (최근 7일)'), findsOneWidget);

      await tester.enterText(find.byType(TextField).first, 'TGLTN');
      await tester.tap(find.text('조회'));
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('UID: mock_uid_001'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('UID: mock_uid_001'), findsOneWidget);
      expect(find.text('1,250P'), findsOneWidget);
      expect(find.text('정상'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('포인트 수동 조정'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('포인트 수동 조정'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('계정 제재 관리'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('계정 제재 관리'), findsOneWidget);
    });
  });
}
