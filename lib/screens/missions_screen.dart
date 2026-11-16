import 'package:flutter/material.dart';

import '../config/economy.dart';
import '../models/models.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import 'main_shell.dart';

/// 일일 미션 & 보상 전용 화면 (홈의 미션 버튼에서 진입)
/// - 오늘의 미션 보상 요약
/// - 미션 8종 진행도 (수령 가능 → 진행 중 → 수령 완료 순 정렬)
/// - 수령 가능한 상자 일괄 수령
class MissionsScreen extends StatelessWidget {
  const MissionsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final missions = sortedMissions(s.dailyMissions);
    final claimableBoxes = s.claimableMissionBoxes;

    return Scaffold(
      appBar: AppBar(title: const Text('일일 미션')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          const _RewardSummaryCard(),
          const SizedBox(height: 12),
          SizedBox(
            height: 52,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.teal,
                foregroundColor: Colors.black,
              ),
              onPressed: claimableBoxes > 0
                  ? () {
                      final count = s.claimableMissionCount;
                      final granted = s.claimAllMissions();
                      showSnack(context, '미션 $count건 보상으로 상자 +$granted개를 받았어요!');
                    }
                  : null,
              icon: const Icon(Icons.inventory_2),
              label: Text(
                claimableBoxes > 0 ? '모두 받기 (상자 +$claimableBoxes)' : '받을 수 있는 보상이 없어요',
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
          ),
          SectionTitle(
            '오늘의 미션',
            trailing: Text(
              '완료 ${s.dailyMissions.where((m) => m.isCompleted).length} / ${s.dailyMissions.length}',
              style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
            ),
          ),
          Card(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Column(
                children: [
                  for (var i = 0; i < missions.length; i++) ...[
                    if (i > 0) const Divider(height: 1),
                    MissionRow(mission: missions[i]),
                  ],
                ],
              ),
            ),
          ),
          const SectionTitle('보상 안내'),
          const _RewardGuideCard(),
        ],
      ),
    );
  }

  /// 수령 가능 → 진행률 높은 순 → 수령 완료 순으로 정렬
  static List<DailyMission> sortedMissions(List<DailyMission> source) {
    return List<DailyMission>.from(source)
      ..sort((a, b) {
        if (a.canClaim != b.canClaim) return a.canClaim ? -1 : 1;
        if (a.claimed != b.claimed) return a.claimed ? 1 : -1;
        return (b.progress / b.target).compareTo(a.progress / a.target);
      });
  }
}

class _RewardSummaryCard extends StatelessWidget {
  const _RewardSummaryCard();

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final earned = s.todayMissionBoxesEarned;
    const total = Economy.dailyMissionTotalBoxes;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF1F6F5C), Color(0xFF3A4BA8)],
        ),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('오늘 받은 미션 상자', style: TextStyle(color: Colors.white70)),
          const SizedBox(height: 4),
          Text(
            '$earned / $total개',
            style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w900, color: Colors.white),
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: (earned / total).clamp(0.0, 1.0),
              minHeight: 8,
              color: AppColors.gold,
              backgroundColor: Colors.white24,
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              _SummaryStat(label: '수령 가능', value: '${s.claimableMissionCount}건'),
              _SummaryStat(label: '받을 상자', value: '+${s.claimableMissionBoxes}'),
              _SummaryStat(label: '보유 상자', value: '${s.normalBoxes}개'),
            ],
          ),
        ],
      ),
    );
  }
}

class _SummaryStat extends StatelessWidget {
  const _SummaryStat({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontSize: 11, color: Colors.white70)),
          const SizedBox(height: 2),
          Text(value,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Colors.white)),
        ],
      ),
    );
  }
}

class _RewardGuideCard extends StatelessWidget {
  const _RewardGuideCard();

  @override
  Widget build(BuildContext context) {
    return AccentCard(
      color: AppColors.blue,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _GuideLine(
            icon: Icons.add_box,
            text: '미션 상자 ${Economy.dailyMissionTotalBoxes}개는 시간 보상 한도(${Economy.dailyBoxCap}개)와 별도로 지급돼요.',
          ),
          const _GuideLine(
            icon: Icons.refresh,
            text: '미션 진행도는 매일 자정(KST)에 초기화돼요. 받지 않은 보상도 함께 사라지니 잊지 말고 받아주세요.',
          ),
          const _GuideLine(
            icon: Icons.sports_esports,
            text: '진행도는 매치가 끝나면 자동으로 올라가요. 생존 ${Economy.minMatchMinutes}분 미만 매치는 집계되지 않아요.',
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: () {
                if (!MainShell.switchTo(context, MainShell.homeTab)) {
                  Navigator.of(context).maybePop();
                }
              },
              icon: const Icon(Icons.inventory_2, size: 18),
              label: const Text('홈에서 상자 열기'),
            ),
          ),
        ],
      ),
    );
  }
}

class _GuideLine extends StatelessWidget {
  const _GuideLine({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: AppColors.blue),
          const SizedBox(width: 8),
          Expanded(
            child: Text(text,
                style: const TextStyle(fontSize: 12.5, height: 1.45, color: AppColors.textSecondary)),
          ),
        ],
      ),
    );
  }
}

/// 미션 한 줄 (아이콘 · 제목 · 보상 · 진행도 · 개별 수령 버튼)
class MissionRow extends StatelessWidget {
  const MissionRow({super.key, required this.mission});

  final DailyMission mission;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.read(context);
    final ratio = (mission.progress / mission.target).clamp(0.0, 1.0);
    final color = mission.isCompleted ? AppColors.teal : AppColors.orange;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(mission.icon, size: 20, color: color),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        mission.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                      ),
                    ),
                    const SizedBox(width: 6),
                    TagChip('+${mission.rewardBoxes}', color: AppColors.blue),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  mission.subtitle,
                  style: const TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: ratio,
                          minHeight: 5,
                          color: color,
                          backgroundColor: AppColors.surfaceHigh,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '${mission.progress}/${mission.target}',
                      style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          FilledButton.tonal(
            style: FilledButton.styleFrom(
              minimumSize: const Size(76, 36),
              padding: const EdgeInsets.symmetric(horizontal: 10),
            ),
            onPressed: mission.canClaim
                ? () {
                    final granted = s.claimMission(mission);
                    showSnack(context, '${mission.title} 보상으로 상자 +$granted개를 받았어요!');
                  }
                : null,
            child: Text(
              mission.claimed ? '수령완료' : (mission.isCompleted ? '받기' : '진행 중'),
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}
