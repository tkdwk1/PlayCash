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
        title: const Text('스팀캐시'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Center(child: TagChip('PUBG · ${s.pubgNickname}', color: AppColors.orange)),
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
          const SectionTitle('오늘의 보너스'),
          const _AttendanceCard(),
          SectionTitle('최근 적립 내역',
              trailing: Text('${s.logs.length}건',
                  style: const TextStyle(color: AppColors.textSecondary, fontSize: 12))),
          ...s.logs.take(6).map((l) => _LogTile(log: l)),
          if (s.logs.isEmpty)
            const Padding(
              padding: EdgeInsets.all(20),
              child: Text('아직 내역이 없어요', textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.textSecondary)),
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
            builder: (_, v, __) => Text('${fmtNum(v)} P',
                style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w900, color: Colors.white)),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              const Text('오늘 획득 상자', style: TextStyle(color: Colors.white70, fontSize: 12)),
              const Spacer(),
              Text('${s.todayBoxesEarned} / ${Economy.dailyBoxCap}',
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 12)),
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
              child: Text('오늘 상자 한도를 모두 채웠어요! 내일 다시 만나요',
                  style: TextStyle(color: Colors.white, fontSize: 12)),
            ),
        ],
      ),
    );
  }
}

/// 서버의 매치 감지(또는 데스크톱 컴패니언)를 시뮬레이션하는 카드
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
              Text(playing ? '배틀그라운드 플레이 중' : '게임 대기 중',
                  style: const TextStyle(fontWeight: FontWeight.w800)),
              const Spacer(),
              if (s.boosterActive)
                TagChip('x${Economy.partyBoosterMultiplier} 파티 부스터', color: AppColors.teal),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            playing
                ? '플레이 ${s.sessionMinutes}분 · 큐 적립 상자 ${s.queuedTimeBoxes}개\n게임이 끝나면 한 번에 정산해 드려요.'
                : '게임을 시작하면 ${Economy.minutesPerBox}분마다 상자가 쌓이고,\n매치 성적에 따라 미션 상자를 받아요.',
            style: const TextStyle(color: AppColors.textSecondary, fontSize: 13, height: 1.5),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: playing
                ? FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: AppColors.coral),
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
          Text('[데모] 1초 = 게임 1분. 실제로는 PUBG API 매치 조회로 자동 처리됩니다.',
              style: TextStyle(fontSize: 11, color: AppColors.textSecondary.withValues(alpha: 0.8))),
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

class _PulseDotState extends State<_PulseDot> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))
    ..repeat(reverse: true);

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
            hint: '탭해서 열기',
            onOpen: s.normalBoxes > 0 ? () => showBoxOpenDialog(context, golden: false) : null,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _BoxTile(
            label: '황금상자',
            count: s.goldenBoxes,
            color: AppColors.gold,
            icon: Icons.star,
            hint: '광고 보고 열기',
            onOpen: s.goldenBoxes > 0 ? () => showBoxOpenDialog(context, golden: true) : null,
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
                child: Icon(icon, size: 44, color: enabled ? color : AppColors.border),
              ),
              const SizedBox(height: 10),
              Text(label, style: const TextStyle(fontWeight: FontWeight.w800)),
              const SizedBox(height: 2),
              Text(enabled ? hint : '보유 없음',
                  style: const TextStyle(fontSize: 11, color: AppColors.textSecondary)),
            ],
          ),
        ),
      ),
    );
  }
}

class _AttendanceCard extends StatelessWidget {
  const _AttendanceCard();

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    const goal = Economy.streakForRouletteTicket;
    final inCycle = s.attendanceStreak == 0 ? 0 : ((s.attendanceStreak - 1) % goal) + 1;
    return AccentCard(
      color: AppColors.purple,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.event_available, color: AppColors.purple),
              const SizedBox(width: 8),
              Text('출석 체크 · 연속 ${s.attendanceStreak}일',
                  style: const TextStyle(fontWeight: FontWeight.w800)),
              const Spacer(),
              FilledButton.tonal(
                style: FilledButton.styleFrom(minimumSize: const Size(0, 36)),
                onPressed: s.attendedToday ? null : s.attend,
                child: Text(s.attendedToday ? '완료' : '+${Economy.attendancePoints}P'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: List.generate(goal, (i) {
              final done = i < inCycle;
              final last = i == goal - 1;
              return Expanded(
                child: Container(
                  margin: EdgeInsets.only(right: last ? 0 : 4),
                  height: 32,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: done ? AppColors.purple.withValues(alpha: 0.35) : AppColors.surfaceHigh,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: last
                      ? const Icon(Icons.casino, size: 16, color: AppColors.gold)
                      : Text('${i + 1}', style: const TextStyle(fontSize: 12)),
                ),
              );
            }),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Text('$goal일 연속 출석 시 특별 룰렛 티켓',
                  style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
              const Spacer(),
              TextButton.icon(
                onPressed: s.rouletteTickets > 0 ? () => showRouletteDialog(context) : null,
                icon: const Icon(Icons.casino, size: 18),
                label: Text('룰렛 ${s.rouletteTickets}장'),
              ),
            ],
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
      subtitle: Text(timeAgo(log.at),
          style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
      trailing: PointsText(log.points, signed: true),
    );
  }
}
