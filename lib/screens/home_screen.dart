import 'package:flutter/material.dart';

import '../config/economy.dart';
import '../models/models.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import '../widgets/common.dart';
import '../widgets/reward_dialogs.dart';
import 'main_shell.dart';
import 'missions_screen.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('PlayCash'),
        actions: [
          IconButton(
            tooltip: '일일 미션',
            onPressed: () => openMissions(context),
            icon: Badge(
              isLabelVisible: s.claimableMissionCount > 0,
              label: Text('${s.claimableMissionCount}'),
              backgroundColor: AppColors.teal,
              textColor: Colors.black,
              child: const Icon(Icons.assignment_outlined),
            ),
          ),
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
          const SectionTitle('일일 미션'),
          const _MissionShortcutCard(),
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
                : '매치 생존 ${Economy.minutesPerBox}분당 기본 상자 1개가 지급되고,\n매치 기록에 따라 [일일 미션] 진행도가 자동으로 채워져요.',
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

/// 미션 탭으로 전환 (MainShell 내부면 미션 탭으로 이동, 단독 화면이면 페이지 푸시)
void openMissions(BuildContext context) {
  if (MainShell.switchTo(context, MainShell.missionsTab)) return;
  Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => const MissionsScreen()),
  );
}

/// 홈 → 미션 보상 탭 바로가기 카드 & 버튼
class _MissionShortcutCard extends StatelessWidget {
  const _MissionShortcutCard();

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final done = s.dailyMissions.where((m) => m.isCompleted).length;
    final total = s.dailyMissions.length;
    final claimable = s.claimableMissionCount;
    final hasReward = claimable > 0;
    return AccentCard(
      color: hasReward ? AppColors.teal : AppColors.orange,
      onTap: () => openMissions(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.assignment_turned_in,
                  color: hasReward ? AppColors.teal : AppColors.orange),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '일일 미션 완료 $done / $total',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
              if (hasReward)
                TagChip('받을 상자 +${s.claimableMissionBoxes}', color: AppColors.teal),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: total == 0 ? 0 : done / total,
              minHeight: 6,
              color: hasReward ? AppColors.teal : AppColors.orange,
              backgroundColor: AppColors.surfaceHigh,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '오늘 미션 상자 ${s.todayMissionBoxesEarned} / ${Economy.dailyMissionTotalBoxes}개 수령 (시간 보상 한도와 별도 지급)',
            style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: hasReward ? AppColors.teal : AppColors.blue,
                foregroundColor: hasReward ? Colors.black : Colors.white,
              ),
              onPressed: () => openMissions(context),
              icon: Icon(hasReward ? Icons.inventory_2 : Icons.assignment),
              label: Text(
                hasReward
                    ? '미션 보상 탭으로 이동 (상자 +${s.claimableMissionBoxes} 수령 가능)'
                    : '미션 보상 탭으로 이동',
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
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
