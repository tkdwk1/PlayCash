import 'dart:async';

import 'package:flutter/material.dart';

import '../config/economy.dart';
import '../models/models.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import '../utils/reset_cycle.dart';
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
          if (!s.ownershipVerified) ...[
            const SizedBox(height: 12),
            const _CasualVerificationCard(),
          ],
          const SizedBox(height: 12),
          const _GameSessionCard(),
          const SectionTitle('내 상자'),
          const _BoxInventory(),
          const SectionTitle('미션'),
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
            !s.ownershipVerified
                ? '계정 본인 인증(캐주얼 모드 5분 플레이)을 완료해야 상자 적립이 시작됩니다.'
                : playing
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
            child: !s.ownershipVerified
                ? OutlinedButton.icon(
                    onPressed: () {
                      if (!s.isCasualVerifying) {
                        s.startCasualVerification();
                      }
                      showSnack(context, '상단 인증 카드를 확인하고 캐주얼 모드 5분을 플레이해 주세요.');
                    },
                    icon: const Icon(Icons.lock, size: 18),
                    label: const Text('본인 인증 필요 (캐주얼 5분 플레이)'),
                  )
                : playing
                    ? FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.coral,
                        ),
                        // 실사용: 매치 종료 시 정산창 없이 상자·미션·포인트만 조용히 갱신
                        onPressed: () => s.endGame(),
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

/// 본인 인증 대기 카드 (캐주얼 모드 5분 플레이 타임어택 30분)
class _CasualVerificationCard extends StatelessWidget {
  const _CasualVerificationCard();

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final verifying = s.isCasualVerifying;
    final left = s.casualVerificationTimeLeft;
    final min = left.inMinutes;
    final sec = left.inSeconds % 60;

    return AccentCard(
      color: AppColors.orange,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(verifying ? Icons.timer : Icons.lock_outline, color: AppColors.orange),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  verifying
                      ? '본인 인증 진행 중 (${min.toString().padLeft(2, '0')}:${sec.toString().padLeft(2, '0')} 남음)'
                      : '계정 본인 인증이 필요해요',
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5),
                ),
              ),
              TagChip(verifying ? '인증 진행 중' : '미인증', color: AppColors.orange),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            verifying
                ? '지금 PC 배그에서 [캐주얼 모드]를 5분 이상 생존해 주세요.\n매치가 끝나면 자동으로 본인 인증이 완료되고 모든 기능이 활성화됩니다.'
                : '타인 닉네임 도용 방지를 위해 본인 확인이 필요합니다.\n[인증 시작]을 누르고 30분 이내에 PC 배그에서 캐주얼 모드를 5분 이상 플레이해 주세요.',
            style: const TextStyle(fontSize: 12.5, height: 1.45, color: AppColors.textSecondary),
          ),
          const SizedBox(height: 12),
          if (verifying) ...[
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.teal,
                      foregroundColor: Colors.black,
                    ),
                    onPressed: () {
                      s.debugSimulateCasualMatchPass();
                      showSnack(context, '🎉 본인 인증 완료! 가입 축하 포인트 +30P가 지급되었어요.');
                    },
                    icon: const Icon(Icons.flash_on, size: 18),
                    label: const Text('⚡ 데모: 캐주얼 5분 매치 감지 완료',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton(
                  onPressed: s.cancelCasualVerification,
                  child: const Text('취소', style: TextStyle(fontSize: 12)),
                ),
              ],
            ),
          ] else ...[
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.orange,
                  foregroundColor: Colors.white,
                ),
                onPressed: s.startCasualVerification,
                icon: const Icon(Icons.play_circle_outline, size: 18),
                label: const Text('인증 시작 (30분 타이머 가동)',
                    style: TextStyle(fontWeight: FontWeight.w800)),
              ),
            ),
          ],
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

class _BoxInventory extends StatefulWidget {
  const _BoxInventory();

  @override
  State<_BoxInventory> createState() => _BoxInventoryState();
}

class _BoxInventoryState extends State<_BoxInventory> {
  // 소멸 임박(3시간) 경계를 넘는 순간도 화면에 반영되도록 주기적으로 갱신
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final soon = s.boxesExpiringSoon;
    final warn = soon > 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
          child: Row(
            children: [
              Icon(warn ? Icons.hourglass_bottom : Icons.info_outline,
                  size: 14, color: warn ? AppColors.orange : AppColors.textSecondary),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  warn
                      ? '상자 $soon개가 곧 소멸돼요 · 탭해서 지금 열어보세요'
                      : '상자는 받은 후 ${Economy.boxLifetime.inHours}시간 동안 유효해요 · 탭해서 상자별 소멸 시각 확인',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: warn ? FontWeight.w700 : FontWeight.normal,
                    color: warn ? AppColors.orange : AppColors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
        ),
        Row(
          children: [
            Expanded(
              child: _BoxTile(
                label: '리워드 상자',
                count: s.normalBoxes,
                color: AppColors.blue,
                icon: Icons.inventory_2,
                hint: '${Economy.normalBoxMin}~${Economy.normalBoxMax}P · 탭해서 보기',
                onOpen: s.normalBoxes > 0
                    ? () => showBoxOpenPopup(context, golden: false)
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
                    ? () => showBoxOpenPopup(context, golden: true)
                    : null,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// 상자 탭 → 큰 개봉 팝업 (상단: 기본 개봉 / 하단: 상자별 소멸 시각 리스트, 스크롤)
Future<void> showBoxOpenPopup(BuildContext context, {required bool golden}) {
  return showDialog<void>(
    context: context,
    builder: (_) => _BoxOpenPopup(golden: golden),
  );
}

class _BoxOpenPopup extends StatefulWidget {
  const _BoxOpenPopup({required this.golden});

  final bool golden;

  @override
  State<_BoxOpenPopup> createState() => _BoxOpenPopupState();
}

class _BoxOpenPopupState extends State<_BoxOpenPopup> {
  Timer? _ticker;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  /// 기본 개봉: 가장 먼저 소멸하는 상자부터 1개 개봉 후 팝업으로 복귀
  Future<void> _open(DateTime oldest) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await showBoxOpenDialog(context, golden: widget.golden, expiry: oldest);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final golden = widget.golden;
    final color = golden ? AppColors.gold : AppColors.blue;
    final icon = golden ? Icons.star : Icons.inventory_2;
    final label = golden ? '황금상자' : '리워드 상자';
    final expiries = golden ? s.goldenBoxExpiryList : s.normalBoxExpiryList;
    final now = s.now;
    final size = MediaQuery.of(context).size;

    return Dialog(
      backgroundColor: AppColors.surface,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 32),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      child: SizedBox(
        width: double.infinity,
        height: size.height * 0.78,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // ── 상단: 기본 상자 개봉 ──
            Align(
              alignment: Alignment.topRight,
              child: IconButton(
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close, color: AppColors.textSecondary),
              ),
            ),
            Badge(
              isLabelVisible: expiries.isNotEmpty,
              label: Text('${expiries.length}'),
              backgroundColor: color,
              textColor: Colors.black,
              alignment: const AlignmentDirectional(0.35, -0.9),
              child: Container(
                width: 110,
                height: 110,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: color.withValues(alpha: 0.15),
                ),
                child: Icon(icon, size: 64, color: color),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              label,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 4),
            Text(
              golden
                  ? '${Economy.goldenBoxMin}~${Economy.goldenBoxMax}P · 광고 시청 후 개봉'
                  : '${Economy.normalBoxMin}~${Economy.normalBoxMax}P · 보유 ${expiries.length}개',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13, color: AppColors.textSecondary),
            ),
            const SizedBox(height: 18),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: color,
                  foregroundColor: Colors.black,
                  minimumSize: const Size.fromHeight(52),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                onPressed: expiries.isEmpty || _busy ? null : () => _open(expiries.first),
                icon: Icon(golden ? Icons.ondemand_video : Icons.lock_open),
                label: Text(
                  expiries.isEmpty
                      ? '보유한 상자가 없어요'
                      : (golden ? '광고 보고 개봉' : '상자 개봉'),
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                ),
              ),
            ),
            const SizedBox(height: 20),
            const Divider(height: 1),
            // ── 하단: 소멸 리스트 (스크롤) ──
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 14, 20, 6),
              child: Row(
                children: [
                  Icon(Icons.hourglass_bottom, size: 16, color: AppColors.textSecondary),
                  SizedBox(width: 6),
                  Text('소멸 예정', style: TextStyle(fontWeight: FontWeight.w800)),
                  Spacer(),
                  Text('소멸이 빠른 순',
                      style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                ],
              ),
            ),
            Expanded(
              child: expiries.isEmpty
                  ? const Center(
                      child: Text('보유한 상자가 없어요',
                          style: TextStyle(color: AppColors.textSecondary)),
                    )
                  : Scrollbar(
                      child: ListView.separated(
                        padding: const EdgeInsets.fromLTRB(0, 0, 0, 12),
                        itemCount: expiries.length,
                        separatorBuilder: (_, __) =>
                            const Divider(height: 1, indent: 20, endIndent: 20),
                        itemBuilder: (_, i) {
                          final exp = expiries[i];
                          final left = exp.difference(now);
                          final soon = left <= Economy.boxExpiryWarning;
                          return ListTile(
                            contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                            leading: CircleAvatar(
                              backgroundColor: color.withValues(alpha: 0.15),
                              child: Icon(icon, color: color, size: 20),
                            ),
                            title: Row(
                              children: [
                                Text(
                                  '소멸 ${fmtTime(exp)}',
                                  style: const TextStyle(
                                      fontSize: 14, fontWeight: FontWeight.w700),
                                ),
                                if (soon) ...[
                                  const SizedBox(width: 6),
                                  const TagChip('곧 소멸', color: AppColors.orange),
                                ],
                              ],
                            ),
                            subtitle: Text(
                              '${ResetCycle.formatRemaining(left)} 남음',
                              style: TextStyle(
                                fontSize: 12,
                                color: soon ? AppColors.orange : AppColors.textSecondary,
                              ),
                            ),
                          );
                        },
                      ),
                    ),
            ),
          ],
        ),
      ),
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
            '오늘 받은 미션 상자 ${s.todayMissionBoxesEarned}개 (시간 보상 한도와 별도 지급)',
            style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
          ),
          const SizedBox(height: 4),
          Text(
            '주간 미션 완료 ${s.weeklyMissions.where((m) => m.isCompleted).length} / ${s.weeklyMissions.length} · ${ResetCycle.weeklyLabel} 초기화',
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
