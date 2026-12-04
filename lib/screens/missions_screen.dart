import 'dart:async';

import 'package:flutter/material.dart';

import '../config/economy.dart';
import '../models/models.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/reset_cycle.dart';
import '../widgets/ad_banner_bar.dart';
import '../widgets/common.dart';
import '../widgets/supply_crate_icon.dart';
import 'home_screen.dart';
import 'main_shell.dart';

/// 미션 & 보상 전용 화면 (홈의 미션 버튼에서 진입)
/// - 오늘 받은 미션 상자 요약
/// - 내부 탭: [일일 미션] (매일 06:00 초기화) / [주간 미션] (매주 수요일 06:00 초기화)
/// - 수령 가능한 상자 일괄 수령
class MissionsScreen extends StatefulWidget {
  const MissionsScreen({super.key});

  /// 수령 가능 → 진행률 높은 순 → 수령 완료 순으로 정렬
  static List<Mission> sortedMissions(List<Mission> source) {
    return List<Mission>.from(source)
      ..sort((a, b) {
        if (a.canClaim != b.canClaim) return a.canClaim ? -1 : 1;
        if (a.claimed != b.claimed) return a.claimed ? 1 : -1;
        return (b.progress / b.target).compareTo(a.progress / a.target);
      });
  }

  @override
  State<MissionsScreen> createState() => _MissionsScreenState();
}

class _MissionsScreenState extends State<MissionsScreen> {
  MissionPeriod _selectedTab = MissionPeriod.daily;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final claimableBoxes = s.claimableMissionBoxes;
    final isDaily = _selectedTab == MissionPeriod.daily;

    return Scaffold(
      appBar: AppBar(title: const Text('미션')),
      body: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
              children: [
          const _RewardSummaryCard(),
          const SizedBox(height: 12),
          SizedBox(
            height: 52,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.teal,
                foregroundColor: AppColors.isDark ? Colors.black : Colors.white,
                disabledBackgroundColor: AppColors.surfaceHigh,
                disabledForegroundColor: AppColors.textSecondary,
                side: claimableBoxes > 0
                    ? BorderSide.none
                    : BorderSide(color: AppColors.border),
              ),
              onPressed: claimableBoxes > 0
                  ? () {
                      final count = s.claimableMissionCount;
                      final granted = claimableBoxes;
                      // 0ms 즉각 반응: 서버 비동기 대기 없이 즉시 스낵바 피드백
                      showSnack(context, '미션 $count건 보상으로 보급상자 +$granted개를 받았어요!');
                      unawaited(s.claimAllMissionsAsync());
                    }
                  : null,
              icon: SupplyCrateIcon(size: 20, enabled: claimableBoxes > 0),
              label: Text(
                claimableBoxes > 0 ? '모두 받기 (보급상자 +$claimableBoxes)' : '받을 수 있는 보상이 없어요',
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
          ),
          const SizedBox(height: 16),
          _MissionPeriodTabs(
            selected: _selectedTab,
            dailyClaimableBoxes: s.claimableBoxesFor(MissionPeriod.daily),
            weeklyClaimableBoxes: s.claimableBoxesFor(MissionPeriod.weekly),
            onChanged: (period) => setState(() => _selectedTab = period),
          ),
          if (isDaily)
            _MissionSection(
              title: '일일 미션',
              missions: s.dailyMissions,
              resetLabel: ResetCycle.dailyLabel,
              remaining: s.timeUntilDailyReset,
            )
          else
            _MissionSection(
              title: '주간 미션',
              missions: s.weeklyMissions,
              resetLabel: ResetCycle.weeklyLabel,
              remaining: s.timeUntilWeeklyReset,
            ),
                const SectionTitle('보상 안내'),
                const _RewardGuideCard(),
              ],
            ),
          ),
          const AdBannerBar(placement: 'missions_bottom'),
        ],
      ),
    );
  }
}

/// 미션 화면 내부 [일일 미션 | 주간 미션] 전환 탭 바
class _MissionPeriodTabs extends StatelessWidget {
  const _MissionPeriodTabs({
    required this.selected,
    required this.dailyClaimableBoxes,
    required this.weeklyClaimableBoxes,
    required this.onChanged,
  });

  final MissionPeriod selected;
  final int dailyClaimableBoxes;
  final int weeklyClaimableBoxes;
  final ValueChanged<MissionPeriod> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          Expanded(
            child: _TabPill(
              label: '일일 미션',
              selected: selected == MissionPeriod.daily,
              claimableBoxes: dailyClaimableBoxes,
              onTap: () => onChanged(MissionPeriod.daily),
            ),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: _TabPill(
              label: '주간 미션',
              selected: selected == MissionPeriod.weekly,
              claimableBoxes: weeklyClaimableBoxes,
              onTap: () => onChanged(MissionPeriod.weekly),
            ),
          ),
        ],
      ),
    );
  }
}

class _TabPill extends StatelessWidget {
  const _TabPill({
    required this.label,
    required this.selected,
    required this.claimableBoxes,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final int claimableBoxes;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? AppColors.blue : Colors.transparent,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 10),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  color: selected ? Colors.white : AppColors.textSecondary,
                ),
              ),
              if (claimableBoxes > 0) ...[
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: AppColors.teal,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '+$claimableBoxes',
                    style: const TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w900,
                      color: Colors.black,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// 미션 섹션 (제목 · 완료 수 · 초기화 남은 시간 · 미션 목록)
class _MissionSection extends StatelessWidget {
  const _MissionSection({
    required this.title,
    required this.missions,
    required this.resetLabel,
    required this.remaining,
  });

  final String title;
  final List<Mission> missions;
  final String resetLabel;
  final Duration remaining;

  @override
  Widget build(BuildContext context) {
    final sorted = MissionsScreen.sortedMissions(missions);
    final done = missions.where((m) => m.isCompleted).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionTitle(
          title,
          trailing: Text(
            '완료 $done / ${missions.length}',
            style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
          child: Row(
            children: [
              Icon(Icons.refresh, size: 14, color: AppColors.orange),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  '$resetLabel 초기화 · ${ResetCycle.formatRemaining(remaining)} 남음',
                  style: TextStyle(fontSize: 12, color: AppColors.orange),
                ),
              ),
            ],
          ),
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(
              children: [
                for (var i = 0; i < sorted.length; i++) ...[
                  if (i > 0) const Divider(height: 1),
                  MissionRow(mission: sorted[i]),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _RewardSummaryCard extends StatelessWidget {
  const _RewardSummaryCard();

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final earned = s.todayMissionBoxesEarned;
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
            '$earned개',
            style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w900, color: Colors.white),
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
            text: '미션 보급상자(일일 ${Economy.dailyMissionTotalBoxes}개 · 주간 ${Economy.weeklyMissionTotalBoxes}개)는 플레이시간 게이지 보상(${Economy.dailyPlayMinutesCap}분)과 별도로 지급돼요.',
          ),
          _GuideLine(
            icon: Icons.refresh,
            text: '일일 미션은 ${ResetCycle.dailyLabel}, 주간 미션은 ${ResetCycle.weeklyLabel}(KST)에 초기화돼요. 받지 않은 보상도 함께 사라지니 잊지 말고 받아주세요.',
          ),
          _GuideLine(
            icon: Icons.hourglass_bottom,
            text: '보유 상자(일반·황금)는 받은 시점부터 ${Economy.boxLifetime.inHours}시간 뒤 1개씩 개별 소멸돼요. 홈의 상자를 탭하면 상자별 소멸 시각을 확인할 수 있고, 소멸이 가까운 순으로 개봉돼요.',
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
                if (!MainShell.switchTo(
                  context,
                  MainShell.homeTab,
                  scrollToKey: HomeScreen.boxSectionKey,
                )) {
                  Navigator.of(context).maybePop();
                }
              },
              icon: const SupplyCrateIcon(size: 18),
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
                style: TextStyle(fontSize: 12.5, height: 1.45, color: AppColors.textSecondary)),
          ),
        ],
      ),
    );
  }
}

/// 미션 한 줄 (아이콘 · 제목 · 보상 · 진행도 · 개별 수령 버튼)
class MissionRow extends StatelessWidget {
  const MissionRow({super.key, required this.mission});

  final Mission mission;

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
                  style: TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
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
                      style: TextStyle(fontSize: 11, color: AppColors.textSecondary),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          FilledButton(
            style: FilledButton.styleFrom(
              minimumSize: const Size(76, 36),
              padding: const EdgeInsets.symmetric(horizontal: 10),
              backgroundColor: AppColors.teal,
              foregroundColor: AppColors.isDark ? Colors.black : Colors.white,
              disabledBackgroundColor: AppColors.surfaceHigh,
              disabledForegroundColor: AppColors.textSecondary,
              side: mission.canClaim
                  ? BorderSide.none
                  : BorderSide(color: AppColors.border),
            ),
            onPressed: mission.canClaim
                ? () {
                    final granted = mission.rewardBoxes;
                    // 0ms 즉각 반응: 서버 비동기 대기 없이 즉시 스낵바 피드백
                    showSnack(context, '${mission.title} 보상으로 보급상자 +$granted개를 받았어요!');
                    unawaited(s.claimMissionAsync(mission));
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
