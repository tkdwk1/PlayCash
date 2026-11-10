import 'package:flutter/material.dart';

import '../config/economy.dart';
import '../models/models.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import '../widgets/common.dart';
import '../widgets/reward_dialogs.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('PlayCash'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Center(
              child: TagChip(
                'PUBG · ${s.pubgNickname}',
                color: AppColors.orange,
              ),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          const _PointsCard(),
          const SizedBox(height: 12),
          const _GameSessionCard(),
          const SectionTitle('내 상자'),
          const _BoxInventory(),
          SectionTitle(
            '일일 미션함',
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (s.claimableMissionCount > 0) ...[
                  TagChip(
                    '수령 가능 ${s.claimableMissionCount}건',
                    color: AppColors.teal,
                  ),
                  const SizedBox(width: 8),
                ],
                Text(
                  '오늘 받은 상자 총 ${s.totalBoxesEarnedToday}개',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          const _DailyMissionBoxCard(),
          const SectionTitle('일일 출석 룰렛 & 특별 룰렛'),
          const _AttendanceCard(),
          SectionTitle(
            '최근 적립 내역',
            trailing: Text(
              '${s.logs.length}건',
              style: const TextStyle(
                color: AppColors.textSecondary,
                fontSize: 12,
              ),
            ),
          ),
          ...s.logs.take(6).map((l) => _LogTile(log: l)),
          if (s.logs.isEmpty)
            const Padding(
              padding: EdgeInsets.all(20),
              child: Text(
                '아직 내역이 없어요',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.textSecondary),
              ),
            ),
        ],
      ),
    );
  }
}

class _PointsCard extends StatelessWidget {
  const _PointsCard();

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final progress = s.todayBoxesEarned / Economy.dailyBoxCap;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF3A4BA8), Color(0xFF6B47B8)],
        ),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('보유 포인트', style: TextStyle(color: Colors.white70)),
          const SizedBox(height: 4),
          TweenAnimationBuilder<int>(
            tween: IntTween(begin: 0, end: s.points),
            duration: const Duration(milliseconds: 700),
            builder: (_, v, __) => Text(
              '${fmtNum(v)} P',
              style: const TextStyle(
                fontSize: 34,
                fontWeight: FontWeight.w900,
                color: Colors.white,
              ),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              const Text(
                '오늘 시간 보상 상자 (생존 5분당 1개)',
                style: TextStyle(color: Colors.white70, fontSize: 12),
              ),
              const Spacer(),
              Text(
                '${s.todayBoxesEarned} / ${Economy.dailyBoxCap}',
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                  fontSize: 12,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 8,
              color: AppColors.gold,
              backgroundColor: Colors.white24,
            ),
          ),
          if (s.remainingDailyBoxes == 0)
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text(
                '오늘 시간 보상 상자 한도를 모두 채웠어요!',
                style: TextStyle(color: Colors.white, fontSize: 12),
              ),
            ),
        ],
      ),
    );
  }
}

/// 서버의 매치 감지를 시뮬레이션하는 카드
class _GameSessionCard extends StatelessWidget {
  const _GameSessionCard();

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final playing = s.isPlaying;
    return AccentCard(
      color: playing ? AppColors.teal : AppColors.orange,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _PulseDot(active: playing),
              const SizedBox(width: 8),
              Text(
                playing ? '배틀그라운드 플레이 중' : '게임 대기 중',
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
              const Spacer(),
              if (s.boosterActive)
                TagChip(
                  'x${Economy.partyBoosterMultiplier} 파티 부스터',
                  color: AppColors.teal,
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            playing
                ? '생존 ${s.sessionMinutes}분 · 시간 보상 상자 ${s.queuedTimeBoxes}개 적립 중\n매치 종료 시 상자가 지급되고 일일 미션 진행도가 올라갑니다.'
                : '매치 생존 ${Economy.minutesPerBox}분당 기본 상자 1개가 지급되고,\n매치 기록에 따라 아래 [일일 미션함]이 자동으로 채워져요.',
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 13,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: playing
                ? FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.coral,
                    ),
                    onPressed: () async {
                      final st = s.endGame();
                      await showSettlementSheet(context, st);
                    },
                    icon: const Icon(Icons.stop_circle_outlined),
                    label: const Text('게임 종료 감지 (데모)'),
                  )
                : FilledButton.icon(
                    onPressed: s.startGame,
                    icon: const Icon(Icons.play_arrow),
                    label: const Text('게임 시작 감지 (데모)'),
                  ),
          ),
          const SizedBox(height: 6),
          Text(
            '[데모] 1초 = 생존 1분. 최소 ${Economy.minMatchMinutes}분 이상 생존 시 인정됩니다.',
            style: TextStyle(
              fontSize: 11,
              color: AppColors.textSecondary.withValues(alpha: 0.8),
            ),
          ),
        ],
      ),
    );
  }
}

class _PulseDot extends StatefulWidget {
  const _PulseDot({required this.active});

  final bool active;

  @override
  State<_PulseDot> createState() => _PulseDotState();
}

class _PulseDotState extends State<_PulseDot>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.active) {
      return const Icon(Icons.circle, size: 10, color: AppColors.textSecondary);
    }
    return FadeTransition(
      opacity: Tween<double>(begin: 0.3, end: 1).animate(_c),
      child: const Icon(Icons.circle, size: 10, color: AppColors.teal),
    );
  }
}

class _BoxInventory extends StatelessWidget {
  const _BoxInventory();

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    return Row(
      children: [
        Expanded(
          child: _BoxTile(
            label: '리워드 상자',
            count: s.normalBoxes,
            color: AppColors.blue,
            icon: Icons.inventory_2,
            hint: '${Economy.normalBoxMin}~${Economy.normalBoxMax}P · 탭해서 열기',
            onOpen: s.normalBoxes > 0
                ? () => showBoxOpenDialog(context, golden: false)
                : null,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _BoxTile(
            label: '황금상자',
            count: s.goldenBoxes,
            color: AppColors.gold,
            icon: Icons.star,
            hint: '${Economy.goldenBoxMin}~${Economy.goldenBoxMax}P · 광고 후 개봉',
            onOpen: s.goldenBoxes > 0
                ? () => showBoxOpenDialog(context, golden: true)
                : null,
          ),
        ),
      ],
    );
  }
}

class _BoxTile extends StatelessWidget {
  const _BoxTile({
    required this.label,
    required this.count,
    required this.color,
    required this.icon,
    required this.hint,
    required this.onOpen,
  });

  final String label;
  final int count;
  final Color color;
  final IconData icon;
  final String hint;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final enabled = onOpen != null;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              Badge(
                isLabelVisible: count > 0,
                label: Text('$count'),
                backgroundColor: color,
                textColor: Colors.black,
                child: Icon(
                  icon,
                  size: 44,
                  color: enabled ? color : AppColors.border,
                ),
              ),
              const SizedBox(height: 10),
              Text(label, style: const TextStyle(fontWeight: FontWeight.w800)),
              const SizedBox(height: 2),
              Text(
                enabled ? hint : '보유 없음',
                style: const TextStyle(
                  fontSize: 11,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 앱 내 [일일 미션함] 카드
class _DailyMissionBoxCard extends StatelessWidget {
  const _DailyMissionBoxCard();

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    // 완료된(수령 완료된) 미션을 아래로 내리고, 받을 수 있는 미션을 상단으로 정렬
    final sortedMissions = List<DailyMission>.from(s.dailyMissions)
      ..sort((a, b) {
        // 1. 수령 가능한 미션(달성 완료 & 상자 미수령) 최우선 상단
        final aClaimable = a.canClaim ? 1 : 0;
        final bClaimable = b.canClaim ? 1 : 0;
        if (aClaimable != bClaimable) return bClaimable.compareTo(aClaimable);

        // 2. 이미 보상 수령까지 완료된 미션은 맨 아래로 내리기
        final aClaimed = a.claimed ? 1 : 0;
        final bClaimed = b.claimed ? 1 : 0;
        if (aClaimed != bClaimed) return aClaimed.compareTo(bClaimed);

        // 3. 진행 중인 미션은 진행률 순서
        final aRatio = a.progress / a.target;
        final bRatio = b.progress / b.target;
        return bRatio.compareTo(aRatio);
      });

    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          children: [
            for (var i = 0; i < sortedMissions.length; i++) ...[
              if (i > 0) const Divider(height: 1),
              _MissionRow(mission: sortedMissions[i]),
            ],
          ],
        ),
      ),
    );
  }
}

class _MissionRow extends StatelessWidget {
  const _MissionRow({required this.mission});

  final DailyMission mission;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.read(context);
    final ratio = (mission.progress / mission.target).clamp(0.0, 1.0);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: (mission.isCompleted ? AppColors.teal : AppColors.orange)
                  .withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              mission.icon,
              size: 20,
              color: mission.isCompleted ? AppColors.teal : AppColors.orange,
            ),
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
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 13.5,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    TagChip('+${mission.rewardBoxes}', color: AppColors.blue),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  mission.subtitle,
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: AppColors.textSecondary,
                  ),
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
                          color: mission.isCompleted
                              ? AppColors.teal
                              : AppColors.orange,
                          backgroundColor: AppColors.surfaceHigh,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '${mission.progress}/${mission.target}',
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppColors.textSecondary,
                      ),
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
                    showSnack(
                      context,
                      '${mission.title} 보상으로 상자 +$granted개를 받았어요!',
                    );
                  }
                : null,
            child: Text(
              mission.claimed
                  ? '수령완료'
                  : (mission.isCompleted ? '상자 받기' : '진행 중'),
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}

/// 일일 출석 룰렛 + 연속 3일 이상 확률형 특별 룰렛 카드
class _AttendanceCard extends StatelessWidget {
  const _AttendanceCard();

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final nextStreak = s.attendedToday
        ? s.attendanceStreak
        : s.attendanceStreak + 1;
    final bonusEligible = nextStreak >= Economy.minStreakForSpecialTicket;
    return AccentCard(
      color: AppColors.purple,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.casino, color: AppColors.purple),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      '일일 출석 룰렛',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '연속 ${s.attendanceStreak}일째 · 최대 ${fmtNum(Economy.dailyRouletteRewards.last)}P',
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 38),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                ),
                onPressed: s.attendedToday
                    ? null
                    : () => showDailyAttendanceRouletteDialog(context),
                child: Text(s.attendedToday ? '출석완료' : '룰렛 돌리기'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.surfaceHigh,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.confirmation_number,
                  size: 20,
                  color: bonusEligible
                      ? AppColors.gold
                      : AppColors.textSecondary,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          const Text(
                            '특별 룰렛',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                            ),
                          ),
                          TagChip(
                            bonusEligible
                                ? '드롭 활성'
                                : '${Economy.minStreakForSpecialTicket}일 연속부터',
                            color: bonusEligible
                                ? AppColors.gold
                                : AppColors.textSecondary,
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '출석 시 ${(Economy.specialTicketDropRate * 100).round()}% 확률 티켓 · 최대 ${fmtNum(Economy.specialRouletteRewards.last)}P',
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton.tonalIcon(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 36),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                  ),
                  onPressed: s.rouletteTickets > 0
                      ? () => showSpecialRouletteDialog(context)
                      : null,
                  icon: const Icon(Icons.stars, size: 16),
                  label: Text('티켓 ${s.rouletteTickets}장'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _LogTile extends StatelessWidget {
  const _LogTile({required this.log});

  final RewardLog log;

  @override
  Widget build(BuildContext context) {
    final (icon, color) = switch (log.source) {
      RewardSource.box => (Icons.inventory_2, AppColors.blue),
      RewardSource.golden => (Icons.star, AppColors.gold),
      RewardSource.ad => (Icons.ondemand_video, AppColors.orange),
      RewardSource.attendance => (Icons.event_available, AppColors.purple),
      RewardSource.roulette => (Icons.casino, AppColors.gold),
      RewardSource.exchange => (Icons.card_giftcard, AppColors.coral),
      RewardSource.party => (Icons.groups, AppColors.teal),
      RewardSource.system => (Icons.celebration, AppColors.teal),
    };
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 4),
      leading: CircleAvatar(
        backgroundColor: color.withValues(alpha: 0.15),
        child: Icon(icon, color: color, size: 20),
      ),
      title: Text(log.title, style: const TextStyle(fontSize: 14)),
      subtitle: Text(
        timeAgo(log.at),
        style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
      ),
      trailing: PointsText(log.points, signed: true),
    );
  }
}
