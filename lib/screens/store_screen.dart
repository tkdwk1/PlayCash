import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/mock_data.dart';
import '../models/models.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import '../widgets/common.dart';

class StoreScreen extends StatelessWidget {
  const StoreScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('스토어'),
          actions: [
            Padding(
              padding: const EdgeInsets.only(right: 14),
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                  decoration: BoxDecoration(
                    color: AppColors.gold.withValues(alpha: AppColors.isDark ? 0.18 : 0.14),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: AppColors.gold.withValues(alpha: AppColors.isDark ? 0.45 : 0.4),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const PointCoinIcon(size: 18),
                      const SizedBox(width: 6),
                      Text(
                        '${fmtNum(s.points)} P',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w900,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
          bottom: TabBar(
            tabs: [
              const Tab(text: '상품권'),
              Tab(text: '교환 내역 (${s.orders.length})'),
            ],
          ),
        ),
        body: const TabBarView(children: [_CatalogTab(), _OrdersTab()]),
      ),
    );
  }
}

class _CatalogTab extends StatelessWidget {
  const _CatalogTab();

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final exchangeableCount =
        MockData.giftCards.where((c) => s.points >= c.pricePoints).length;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // 내 보유 포인트 요약 카드 (화이트/다크 모두 높은 가시성)
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: AppColors.gold.withValues(alpha: AppColors.isDark ? 0.4 : 0.45),
              width: 1.2,
            ),
            boxShadow: AppColors.isDark
                ? null
                : [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.04),
                      blurRadius: 8,
                      offset: const Offset(0, 3),
                    ),
                  ],
          ),
          child: Row(
            children: [
              const PointCoinIcon(size: 38),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '내 보유 포인트',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${fmtNum(s.points)} P',
                      style: TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.w900,
                        letterSpacing: -0.5,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ],
                ),
              ),
              TagChip(
                exchangeableCount > 0
                    ? '교환 가능 $exchangeableCount종'
                    : '포인트 적립 중',
                color: exchangeableCount > 0 ? AppColors.teal : AppColors.blue,
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        AccentCard(
          color: AppColors.gold,
          child: Text(
            '고액권일수록 포인트 할인! 10,000원권 1%, 50,000원권 2% 할인',
            style: TextStyle(fontSize: 13, color: AppColors.textPrimary),
          ),
        ),
        const SizedBox(height: 12),
        ...MockData.giftCards.map((c) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _GiftCardTile(card: c),
            )),
      ],
    );
  }
}

class _GiftCardTile extends StatelessWidget {
  const _GiftCardTile({required this.card});

  final GiftCard card;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final affordable = s.points >= card.pricePoints;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: card.color.withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(card.icon, color: card.color),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(card.brand,
                      style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                  Text(fmtWon(card.faceValue),
                      style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      if (card.discountRate > 0) ...[
                        Text('${fmtNum(card.faceValue)}P',
                            style: TextStyle(
                              fontSize: 12,
                              color: AppColors.textSecondary,
                              decoration: TextDecoration.lineThrough,
                            )),
                        const SizedBox(width: 6),
                      ],
                      Text('${fmtNum(card.pricePoints)}P',
                          style: TextStyle(fontWeight: FontWeight.w800, color: AppColors.teal)),
                      if (card.discountRate > 0) ...[
                        const SizedBox(width: 6),
                        TagChip('${(card.discountRate * 100).round()}% 할인', color: AppColors.gold),
                      ],
                    ],
                  ),
                ],
              ),
            ),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(64, 40)),
              onPressed: affordable ? () => _confirm(context) : null,
              child: const Text('교환'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirm(BuildContext context) async {
    final s = AppScope.read(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: Text(card.title),
        content: Text(
          '${fmtNum(card.pricePoints)}P를 사용해 교환할까요?\n'
          '교환 후 ${fmtNum(s.points - card.pricePoints)}P가 남아요.\n\n'
          '베타 기간에는 수동 검수 후 발급됩니다.',
          style: const TextStyle(height: 1.5),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('취소')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('교환하기')),
        ],
      ),
    );
    if (ok == true && s.exchange(card) && context.mounted) {
      showSnack(context, '교환 신청 완료! 검수 후 교환 내역에서 PIN을 확인하세요.');
    }
  }
}

class _OrdersTab extends StatelessWidget {
  const _OrdersTab();

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    if (s.orders.isEmpty) {
      return Center(
        child: Text('교환 내역이 없어요', style: TextStyle(color: AppColors.textSecondary)),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: s.orders.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (context, i) {
        final o = s.orders[i];
        final issued = o.status == OrderStatus.issued;
        return AccentCard(
          color: issued ? AppColors.teal : AppColors.orange,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(o.card.title,
                        style: const TextStyle(fontWeight: FontWeight.w800)),
                  ),
                  TagChip(issued ? '발급 완료' : '검수 중',
                      color: issued ? AppColors.teal : AppColors.orange),
                ],
              ),
              const SizedBox(height: 4),
              Text('${fmtTime(o.at)} · ${fmtNum(o.card.pricePoints)}P 사용',
                  style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
              if (issued) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceHigh,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(o.pin!,
                            style: const TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 1)),
                      ),
                      IconButton(
                        icon: const Icon(Icons.copy, size: 18),
                        onPressed: () {
                          Clipboard.setData(ClipboardData(text: o.pin!));
                          showSnack(context, 'PIN 번호를 복사했어요');
                        },
                      ),
                    ],
                  ),
                ),
              ] else ...[
                const SizedBox(height: 10),
                LinearProgressIndicator(color: AppColors.orange),
              ],
            ],
          ),
        );
      },
    );
  }
}
