import '../data/mock_data.dart';
import '../models/models.dart';

/// P1-03 / P3-04 상품권 및 스토어 레포지토리 인터페이스
abstract class StoreRepository {
  /// 교환 가능한 상품권 목록 조회
  Future<List<GiftCard>> getGiftCards();

  /// 상품권 교환 신청 (포인트 차감 및 심사 큐 등록)
  Future<ExchangeOrder> requestExchange(GiftCard card);

  /// 나의 교환 내역 조회
  Future<List<ExchangeOrder>> getExchangeOrders();
}

/// 오프라인 프로토타입용 목업 스토어 레포지토리
class MockStoreRepository implements StoreRepository {
  final List<ExchangeOrder> _orders = [];

  @override
  Future<List<GiftCard>> getGiftCards() async {
    await Future<void>.delayed(const Duration(milliseconds: 200));
    return MockData.giftCards;
  }

  @override
  Future<ExchangeOrder> requestExchange(GiftCard card) async {
    await Future<void>.delayed(const Duration(milliseconds: 400));
    final order = ExchangeOrder(
      id: 'order-${DateTime.now().millisecondsSinceEpoch}',
      card: card,
      at: DateTime.now(),
    );
    _orders.insert(0, order);

    // 모의 발급 딜레이 (데모)
    Future<void>.delayed(const Duration(seconds: 3), () {
      order.status = OrderStatus.issued;
      order.pin = '1234-5678-9012-3456';
    });

    return order;
  }

  @override
  Future<List<ExchangeOrder>> getExchangeOrders() async {
    await Future<void>.delayed(const Duration(milliseconds: 200));
    return List.unmodifiable(_orders);
  }
}
