import 'package:flutter/material.dart';

import '../models/models.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import '../widgets/common.dart';
import '../widgets/supply_crate_icon.dart';

enum _HistoryFilter { all, earn, spend }

/// 포인트 적립·사용 내역 전용 화면
/// (홈 좌측 상단 포인트 배지 탭 또는 내 정보 > 포인트 적립·사용 내역에서 진입)
class PointHistoryScreen extends StatefulWidget {
  const PointHistoryScreen({super.key});

  @override
  State<PointHistoryScreen> createState() => _PointHistoryScreenState();
}

class _PointHistoryScreenState extends State<PointHistoryScreen> {
  _HistoryFilter _filter = _HistoryFilter.all;

  @override
  Widget build(BuildContext context) {
    Theme.of(context);
    final s = AppScope.of(context);
    final filtered = s.logs.where((l) {
      return switch (_filter) {
        _HistoryFilter.all => true,
        _HistoryFilter.earn => l.points >= 0,
        _HistoryFilter.spend => l.points < 0,
      };
    }).toList();

    return Scaffold(
      appBar: AppBar(title: const Text('포인트 적립·사용 내역')),
      body: Column(
        children: [
          // 상단 보유 포인트 요약 카드
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.border),
              ),
              child: Row(
                children: [
                  const PointCoinIcon(size: 32),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '현재 보유 포인트',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${fmtNum(s.points)} P',
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w900,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceHigh,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '총 ${s.logs.length}건',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

          // 필터 칩 (전체 · 적립 · 사용)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Row(
              children: [
                _FilterChipBtn(
                  label: '전체',
                  selected: _filter == _HistoryFilter.all,
                  onTap: () => setState(() => _filter = _HistoryFilter.all),
                ),
                const SizedBox(width: 8),
                _FilterChipBtn(
                  label: '적립',
                  selected: _filter == _HistoryFilter.earn,
                  onTap: () => setState(() => _filter = _HistoryFilter.earn),
                ),
                const SizedBox(width: 8),
                _FilterChipBtn(
                  label: '사용',
                  selected: _filter == _HistoryFilter.spend,
                  onTap: () => setState(() => _filter = _HistoryFilter.spend),
                ),
              ],
            ),
          ),

          Expanded(
            child: filtered.isEmpty
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.receipt_long_outlined,
                          size: 44,
                          color: AppColors.textSecondary,
                        ),
                        const SizedBox(height: 10),
                        Text(
                          '표시할 포인트 내역이 없어요',
                          style: TextStyle(
                            fontSize: 14,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
                    itemCount: filtered.length,
                    separatorBuilder: (_, __) => Divider(
                      height: 1,
                      color: AppColors.border,
                    ),
                    itemBuilder: (_, i) => _PointLogTile(log: filtered[i]),
                  ),
          ),
        ],
      ),
    );
  }
}

class _FilterChipBtn extends StatelessWidget {
  const _FilterChipBtn({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = AppColors.isDark;
    return InkWell(
      borderRadius: BorderRadius.circular(999),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? AppColors.textPrimary : AppColors.surface,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: selected ? AppColors.textPrimary : AppColors.border,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color: selected
                ? (isDark ? Colors.black : Colors.white)
                : AppColors.textSecondary,
          ),
        ),
      ),
    );
  }
}

class _PointLogTile extends StatelessWidget {
  const _PointLogTile({required this.log});

  final RewardLog log;

  @override
  Widget build(BuildContext context) {
    final (icon, color) = switch (log.source) {
      RewardSource.box => (Icons.inventory_2, AppColors.blue),
      RewardSource.golden => (Icons.vpn_key_rounded, AppColors.gold),
      RewardSource.ad => (Icons.ondemand_video, AppColors.orange),
      RewardSource.attendance => (Icons.event_available, AppColors.purple),
      RewardSource.roulette => (Icons.casino, AppColors.gold),
      RewardSource.exchange => (Icons.card_giftcard, AppColors.coral),
      RewardSource.party => (Icons.groups, AppColors.teal),
      RewardSource.system => (Icons.celebration, AppColors.teal),
    };
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      leading: CircleAvatar(
        backgroundColor: color.withValues(alpha: 0.15),
        child: log.source == RewardSource.box
            ? const SupplyCrateIcon(size: 24)
            : Icon(icon, color: color, size: 20),
      ),
      title: Text(
        log.title,
        style: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w600,
          color: AppColors.textPrimary,
        ),
      ),
      subtitle: Text(
        timeAgo(log.at),
        style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
      ),
      trailing: PointsText(log.points, signed: true),
    );
  }
}
