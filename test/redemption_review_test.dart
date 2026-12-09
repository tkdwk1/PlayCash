import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:playcash/data/mock_data.dart';
import 'package:playcash/models/models.dart';
import 'package:playcash/screens/admin_screen.dart';
import 'package:playcash/services/admin_service.dart';

void main() {
  group('P3-04 · P3-05 상품권 교환 및 어드민 검수 테스트', () {
    test('ExchangeOrder.fromServerMap이 PENDING/ISSUED/REJECTED 상태를 정확히 파싱한다', () {
      final pending = ExchangeOrder.fromServerMap(
        {
          'id': 'ord_1',
          'cardId': 'cul-5k',
          'brand': '문화상품권',
          'faceValue': 5000,
          'pricePoints': 5000,
          'status': 'PENDING',
          'createdAt': '2026-12-10T01:00:00.000Z',
        },
        MockData.giftCards,
      );
      expect(pending.status, OrderStatus.reviewing);
      expect(pending.card.id, 'cul-5k');

      final issued = ExchangeOrder.fromServerMap(
        {
          'id': 'ord_2',
          'cardId': 'gp-10k',
          'brand': '구글플레이 기프트코드',
          'faceValue': 10000,
          'pricePoints': 9900,
          'status': 'ISSUED',
          'pin': 'PLAY-ABCD-1234-EFGH',
          'createdAt': '2026-12-10T01:00:00.000Z',
        },
        MockData.giftCards,
      );
      expect(issued.status, OrderStatus.issued);
      expect(issued.pin, 'PLAY-ABCD-1234-EFGH');

      final rejected = ExchangeOrder.fromServerMap(
        {
          'id': 'ord_3',
          'cardId': 'cvs-3k',
          'brand': '편의점 모바일상품권',
          'faceValue': 3000,
          'pricePoints': 3000,
          'status': 'REJECTED',
          'rejectReason': '어뷰징 의심 계정',
          'createdAt': '2026-12-10T01:00:00.000Z',
        },
        MockData.giftCards,
      );
      expect(rejected.status, OrderStatus.rejected);
      expect(rejected.rejectReason, '어뷰징 의심 계정');
    });

    test('AdminRedemptionItem.isSuspicious가 의심 계정·미인증 계정을 정확히 판별한다', () {
      final safe = AdminRedemptionItem.fromJson({
        'id': 'r1',
        'uid': 'u1',
        'cardId': 'cul-5k',
        'brand': '문화상품권',
        'faceValue': 5000,
        'pricePoints': 5000,
        'title': '문화상품권 5,000원',
        'status': 'PENDING',
        'ownershipVerified': true,
        'isFlaggedAbuse': false,
        'abuseScore': 0,
      });
      expect(safe.isSuspicious, isFalse);

      final flagged = AdminRedemptionItem.fromJson({
        'id': 'r2',
        'uid': 'u2',
        'cardId': 'cul-5k',
        'brand': '문화상품권',
        'faceValue': 5000,
        'pricePoints': 5000,
        'title': '문화상품권 5,000원',
        'status': 'PENDING',
        'ownershipVerified': true,
        'isFlaggedAbuse': true,
        'abuseScore': 45,
        'abuseFlags': ['SUICIDE_ZERO_ACTIVITY'],
      });
      expect(flagged.isSuspicious, isTrue);
    });

    testWidgets('AdminScreen에 상품권 교환 검수 큐와 정상 건 일괄 승인 버튼이 노출된다', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: AdminScreen(adminService: AdminService.mock()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('상품권 교환 검수'), findsOneWidget);
      expect(find.text('정상 건 일괄 승인'), findsOneWidget);
      expect(find.textContaining('의심 계정'), findsWidgets);

      // 교환 항목 탭 시 해당 신청자 즉시 조회 검증
      await tester.ensureVisible(find.textContaining('문화상품권 5,000원').first);
      await tester.tap(find.textContaining('문화상품권 5,000원').first);
      await tester.pumpAndSettle();
      await tester.drag(find.byType(ListView), const Offset(0, -600));
      await tester.pumpAndSettle();
      expect(find.textContaining('mock_uid_001'), findsWidgets);
      expect(find.text('이 유저 추정 수익 현황'), findsOneWidget);
      expect(find.text('+650원'), findsOneWidget);
    });
  });
}
