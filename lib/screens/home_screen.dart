import 'dart:async';
import 'dart:math';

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
import 'roulette_screen.dart';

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
          const _PlaytimeGaugeCard(),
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
    final capMin = s.effectiveDailyPlayMinutesCap;
    final progress =
        capMin > 0 ? (s.cappedTodayPlayMinutes / capMin).clamp(0.0, 1.0) : 0.0;
    final claimableCount = s.claimablePlayRewardCount;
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
                '오늘 총 플레이시간 (5분마다 포인트)',
                style: TextStyle(color: Colors.white70, fontSize: 12),
              ),
              const Spacer(),
              Text(
                '${s.todayPlayMinutes}분 / $capMin분',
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
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text(
                  claimableCount > 0
                      ? '게이지에서 바로 받을 수 있는 보상 $claimableCount개가 대기 중이에요!'
                      : (s.todayPlayMinutes >= capMin
                          ? '오늘 플레이시간 보상 한도($capMin분)를 모두 채웠어요!'
                          : '매치할 때마다 플레이시간이 쌓이고 5분마다 바로 포인트를 받아요'),
                  style: const TextStyle(color: Colors.white, fontSize: 11.5),
                ),
              ),
              if (s.canExpandDailyPlayMinutes)
                TextButton.icon(
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.gold,
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  onPressed: () => showExpandDailyPlaytimeDialog(context),
                  icon: const Icon(Icons.play_circle_outline, size: 15),
                  label: Text(
                    '+${Economy.dailyExtraPlayMinutesBonus}분 늘리기',
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// "차덕" 스타일 가로 드래그 누적 플레이시간 게이지 (5분당 보상 노드 즉시 포인트 수령)
class _PlaytimeGaugeCard extends StatefulWidget {
  const _PlaytimeGaugeCard();

  @override
  State<_PlaytimeGaugeCard> createState() => _PlaytimeGaugeCardState();
}

class _PlaytimeGaugeCardState extends State<_PlaytimeGaugeCard> {
  final ScrollController _scrollCtrl = ScrollController();
  bool _didInitialScroll = false;

  static const double _stepWidth = 68.0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToActiveStep());
  }

  void _scrollToActiveStep() {
    if (!mounted || _didInitialScroll || !_scrollCtrl.hasClients) return;
    _didInitialScroll = true;
    final s = AppScope.read(context);
    var targetStep = 1;
    for (var i = 1; i <= s.totalPlayRewardSteps; i++) {
      if (s.canClaimPlayStep(i)) {
        targetStep = i;
        break;
      }
    }
    if (targetStep == 1 && s.unlockedPlayRewardSteps > 0) {
      targetStep = (s.unlockedPlayRewardSteps + 1)
          .clamp(1, s.totalPlayRewardSteps);
    }
    final offset = ((targetStep - 2) * _stepWidth)
        .clamp(0.0, _scrollCtrl.position.maxScrollExtent);
    if (offset > 0) {
      _scrollCtrl.jumpTo(offset);
    }
  }

  @override
  void dispose() {
    _scrollCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final totalSteps = s.totalPlayRewardSteps;
    final stepMin = Economy.runtimeMinutesPerBox;
    final capMin = s.effectiveDailyPlayMinutesCap;
    final claimable = s.claimablePlayRewardCount;
    final canExpand = s.canExpandDailyPlayMinutes;
    final itemCount = totalSteps + (canExpand ? 1 : 0);
    final trackWidth = max(300.0, itemCount * _stepWidth);
    final gaugeRatio = capMin > 0
        ? (s.cappedTodayPlayMinutes / (itemCount * stepMin)).clamp(0.0, 1.0)
        : 0.0;
    final remainToNext = stepMin - (s.todayPlayMinutes % stepMin);

    return AccentCard(
      color: claimable > 0 ? AppColors.gold : AppColors.teal,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.speed_rounded,
                size: 18,
                color: claimable > 0 ? AppColors.gold : AppColors.teal,
              ),
              const SizedBox(width: 6),
              const Text(
                '오늘 플레이 리워드',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
              ),
              const SizedBox(width: 8),
              TagChip(
                '${s.todayPlayMinutes}분 누적',
                color: s.todayPlayMinutes > 0
                    ? AppColors.teal
                    : AppColors.textSecondary,
              ),
              const Spacer(),
              if (canExpand)
                InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: () => showExpandDailyPlaytimeDialog(context),
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: AppColors.gold.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: AppColors.gold.withValues(alpha: 0.45),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.play_circle_outline,
                          size: 13,
                          color: AppColors.gold,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          '광고 +${Economy.dailyExtraPlayMinutesBonus}분',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: AppColors.gold,
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              else
                TagChip('최대 $capMin분 확장됨', color: AppColors.teal),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            claimable > 0
                ? '받을 수 있는 5분 보상이 $claimable개 있어요! 빛나는 아이콘을 탭해 포인트를 받으세요.'
                : (s.todayPlayMinutes >= capMin
                    ? '오늘 보상 구간($totalSteps회 · $capMin분)에 도달했어요. (오전 ${Economy.dailyResetHour}시 초기화)'
                    : '매치할 때마다 누적! 다음 보상까지 $remainToNext분 남았어요 · 옆으로 드래그'),
            style: TextStyle(
              fontSize: 12,
              color: claimable > 0 ? AppColors.gold : AppColors.textSecondary,
              fontWeight: claimable > 0 ? FontWeight.w700 : FontWeight.normal,
            ),
          ),
          const SizedBox(height: 12),
          SingleChildScrollView(
            controller: _scrollCtrl,
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            child: SizedBox(
              width: trackWidth,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Stack(
                    alignment: Alignment.centerLeft,
                    children: [
                      // 배경 트랙 바
                      Positioned(
                        left: _stepWidth / 2,
                        right: _stepWidth / 2,
                        top: 23,
                        child: Container(
                          height: 6,
                          decoration: BoxDecoration(
                            color: AppColors.surfaceHigh,
                            borderRadius: BorderRadius.circular(3),
                          ),
                        ),
                      ),
                      // 채워진 진행 게이지 바
                      Positioned(
                        left: _stepWidth / 2,
                        top: 23,
                        child: Container(
                          width: max(
                            0.0,
                            (trackWidth - _stepWidth) * gaugeRatio,
                          ),
                          height: 6,
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [AppColors.teal, AppColors.gold],
                            ),
                            borderRadius: BorderRadius.circular(3),
                          ),
                        ),
                      ),
                      // 5분 간격 보상 노드 목록 + 끝단 광고 확장 노드
                      Row(
                        children: [
                          for (var step = 1; step <= totalSteps; step++)
                            _PlaytimeStepNode(
                              width: _stepWidth,
                              minutes: step * stepMin,
                              unlocked: s.isPlayStepUnlocked(step),
                              claimed: s.isPlayStepClaimed(step),
                              onTap: s.canClaimPlayStep(step)
                                  ? () => showPlaytimeRewardDialog(context, step)
                                  : null,
                            ),
                          if (canExpand)
                            _PlaytimeExpandNode(
                              width: _stepWidth,
                              bonusMinutes: Economy.dailyExtraPlayMinutesBonus,
                              onTap: () => showExpandDailyPlaytimeDialog(
                                context,
                                fromCapReached: s.todayPlayMinutes >= capMin,
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PlaytimeStepNode extends StatelessWidget {
  const _PlaytimeStepNode({
    required this.width,
    required this.minutes,
    required this.unlocked,
    required this.claimed,
    this.onTap,
  });

  final double width;
  final int minutes;
  final bool unlocked;
  final bool claimed;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final canClaim = unlocked && !claimed;
    final bgColor = claimed
        ? AppColors.teal.withValues(alpha: 0.18)
        : (canClaim ? AppColors.gold : AppColors.surfaceHigh);
    final borderColor = claimed
        ? AppColors.teal
        : (canClaim ? Colors.white : AppColors.border);
    final iconColor = claimed
        ? AppColors.teal
        : (canClaim ? Colors.black : AppColors.textSecondary);

    return SizedBox(
      width: width,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: bgColor,
                  border: Border.all(
                    color: borderColor,
                    width: canClaim ? 2.2 : 1.3,
                  ),
                  boxShadow: canClaim
                      ? [
                          BoxShadow(
                            color: AppColors.gold.withValues(alpha: 0.45),
                            blurRadius: 10,
                            spreadRadius: 1,
                          ),
                        ]
                      : null,
                ),
                child: Icon(
                  claimed
                      ? Icons.check_rounded
                      : (canClaim
                          ? Icons.monetization_on_rounded
                          : Icons.lock_clock_outlined),
                  size: 22,
                  color: iconColor,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '$minutes분',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight:
                      canClaim || claimed ? FontWeight.w800 : FontWeight.w600,
                  color: canClaim
                      ? AppColors.gold
                      : (claimed ? AppColors.teal : AppColors.textSecondary),
                ),
              ),
              const SizedBox(height: 2),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                decoration: BoxDecoration(
                  color: canClaim
                      ? AppColors.gold.withValues(alpha: 0.2)
                      : (claimed
                          ? AppColors.teal.withValues(alpha: 0.14)
                          : Colors.transparent),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  claimed ? '완료' : (canClaim ? '받기' : '대기'),
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    color: canClaim
                        ? AppColors.gold
                        : (claimed ? AppColors.teal : AppColors.textSecondary),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PlaytimeExpandNode extends StatelessWidget {
  const _PlaytimeExpandNode({
    required this.width,
    required this.bonusMinutes,
    required this.onTap,
  });

  final double width;
  final int bonusMinutes;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.purple.withValues(alpha: 0.22),
                  border: Border.all(
                    color: AppColors.purple,
                    width: 1.8,
                  ),
                ),
                child: const Icon(
                  Icons.play_circle_fill_rounded,
                  size: 24,
                  color: AppColors.purple,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '+$bonusMinutes분',
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                  color: AppColors.purple,
                ),
              ),
              const SizedBox(height: 2),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                decoration: BoxDecoration(
                  color: AppColors.purple.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: const Text(
                  '광고확장',
                  style: TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.purple,
                  ),
                ),
              ),
            ],
          ),
        ),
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
                ? '계정 본인 인증(캐주얼 모드 5분 플레이)을 완료해야 플레이시간 적립이 시작됩니다.'
                : playing
                    ? '생존 ${s.sessionMinutes}분 진행 중 · 종료 시 오늘 총 플레이시간에 합산됩니다.'
                    : '매치할 때마다 오늘 총 플레이시간에 누적되며,\n위 게이지에서 ${Economy.minutesPerBox}분마다 포인트를 바로 받아요!',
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

/// 본인 인증 대기 카드 (캐주얼 모드 5분 플레이 타임어택 30분, 실시간 1초 카운트다운)
class _CasualVerificationCard extends StatefulWidget {
  const _CasualVerificationCard();

  @override
  State<_CasualVerificationCard> createState() => _CasualVerificationCardState();
}

class _CasualVerificationCardState extends State<_CasualVerificationCard> {
  Timer? _countdownTimer;

  @override
  void initState() {
    super.initState();
    // InheritedWidget(AppScope)는 initState 완료 전 조회 불가하므로 
    // didChangeDependencies() 또는 build()에서 안전하게 처리
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _startTimerIfNeeded();
  }

  void _startTimerIfNeeded() {
    final s = AppScope.of(context);
    if (s.isCasualVerifying) {
      if (_countdownTimer == null || !_countdownTimer!.isActive) {
        _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
          if (mounted) setState(() {});
        });
      }
    } else {
      _countdownTimer?.cancel();
      _countdownTimer = null;
    }
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    super.dispose();
  }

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
                label: '보급상자',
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
                label: '비밀의 방',
                count: s.goldenBoxes,
                color: AppColors.gold,
                icon: Icons.vpn_key_rounded,
                hint: '${Economy.goldenBoxMin}~${Economy.goldenBoxMax}P · 열쇠로 입장',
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
  final ScrollController _scrollController = ScrollController();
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
    _scrollController.dispose();
    super.dispose();
  }

  /// 기본 개봉: 소멸이 가장 가까운 상자부터 1개 개봉 후 팝업으로 복귀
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
    final icon = golden ? Icons.vpn_key_rounded : Icons.inventory_2_rounded;
    final label = golden ? '비밀의 방' : '보급상자';
    final expiries = golden ? s.goldenBoxExpiryList : s.normalBoxExpiryList;
    final now = s.now;
    final size = MediaQuery.of(context).size;

    return Dialog(
      backgroundColor: AppColors.surface,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: const BorderSide(color: AppColors.border, width: 1.2),
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 420,
          maxHeight: size.height * 0.78,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // ── 상단: 상자 히어로 & 개봉 버튼 ──
            Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    color.withValues(alpha: 0.12),
                    AppColors.surface,
                  ],
                ),
              ),
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
              child: Stack(
                children: [
                  Positioned(
                    top: -4,
                    right: -8,
                    child: IconButton(
                      tooltip: '닫기',
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(
                        Icons.close_rounded,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const SizedBox(height: 12),
                      Center(
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            Container(
                              width: 92,
                              height: 92,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: color.withValues(alpha: 0.16),
                                border: Border.all(
                                  color: color.withValues(alpha: 0.4),
                                  width: 1.5,
                                ),
                              ),
                              child: Icon(icon, size: 46, color: color),
                            ),
                            if (expiries.isNotEmpty)
                              Positioned(
                                right: -4,
                                top: -2,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 9,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: color,
                                    borderRadius: BorderRadius.circular(999),
                                    border: Border.all(
                                      color: AppColors.surface,
                                      width: 2.5,
                                    ),
                                  ),
                                  child: Text(
                                    '${expiries.length}',
                                    style: const TextStyle(
                                      color: Colors.black,
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w900,
                                      height: 1.1,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        label,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 21,
                          fontWeight: FontWeight.w900,
                          letterSpacing: -0.3,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        alignment: WrapAlignment.center,
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          _PopupMetaChip(
                            icon: Icons.bolt_rounded,
                            text: golden
                                ? '보상 ${Economy.goldenBoxMin}~${Economy.goldenBoxMax}P'
                                : '보상 ${Economy.normalBoxMin}~${Economy.normalBoxMax}P',
                            accent: color,
                          ),
                          _PopupMetaChip(
                            icon: golden
                                ? Icons.vpn_key_rounded
                                : Icons.layers_rounded,
                            text: golden
                                ? '광고 후 입장 · 열쇠 ${expiries.length}개'
                                : '보유 ${expiries.length}개',
                          ),
                        ],
                      ),
                      const SizedBox(height: 18),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: color,
                            foregroundColor: Colors.black,
                            minimumSize: const Size.fromHeight(52),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          onPressed: expiries.isEmpty || _busy
                              ? null
                              : () => _open(expiries.first),
                          icon: Icon(
                            golden
                                ? Icons.play_circle_fill_rounded
                                : Icons.lock_open_rounded,
                            size: 20,
                          ),
                          label: Text(
                            expiries.isEmpty
                                ? (golden ? '보유한 비밀의 방 열쇠가 없어요' : '보유한 보급상자가 없어요')
                                : (golden ? '광고 보고 비밀의 방 열기' : '보급상자 개봉하기'),
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            // ── 하단: 소멸 예정 리스트 (스크롤) ──
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 10),
              child: Row(
                children: [
                  Icon(
                    Icons.hourglass_bottom_rounded,
                    size: 16,
                    color: color,
                  ),
                  const SizedBox(width: 6),
                  const Text(
                    '소멸 예정',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      '소멸 가까운 순 정렬',
                      textAlign: TextAlign.right,
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (expiries.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 36),
                child: Text(
                  golden ? '보유한 비밀의 방 열쇠가 없어요' : '보유한 보급상자가 없어요',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: AppColors.textSecondary),
                ),
              )
            else
              Builder(
                builder: (context) {
                  final sortedExpiries = List<DateTime>.from(expiries)..sort();
                  return Flexible(
                    child: Scrollbar(
                      controller: _scrollController,
                      thumbVisibility: sortedExpiries.length > 3,
                      child: ListView.separated(
                        controller: _scrollController,
                        shrinkWrap: true,
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 18),
                        itemCount: sortedExpiries.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 8),
                        itemBuilder: (_, i) {
                          final exp = sortedExpiries[i];
                          final left = exp.difference(now);
                          final soon = left <= Economy.boxExpiryWarning;
                          final accent = soon ? AppColors.orange : color;
                          return Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceHigh,
                          borderRadius: BorderRadius.circular(13),
                          border: Border.all(
                            color: soon
                                ? AppColors.orange.withValues(alpha: 0.55)
                                : AppColors.border,
                          ),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 38,
                              height: 38,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: accent.withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Icon(icon, color: accent, size: 20),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${ResetCycle.formatRemaining(left)} 남음',
                                    style: TextStyle(
                                      fontSize: 14.5,
                                      fontWeight: FontWeight.w800,
                                      color: soon
                                          ? AppColors.orange
                                          : AppColors.textPrimary,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '소멸 시각 · ${fmtTime(exp)}',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: AppColors.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (soon) ...[
                              const SizedBox(width: 8),
                              const TagChip('곧 소멸', color: AppColors.orange),
                            ],
                          ],
                        ),
                      );
                    },
                  ),
                ),
              );
            },
          ),
      ],
        ),
      ),
    );
  }
}

class _PopupMetaChip extends StatelessWidget {
  const _PopupMetaChip({
    required this.icon,
    required this.text,
    this.accent,
  });

  final IconData icon;
  final String text;
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    final fg = accent ?? AppColors.textSecondary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: AppColors.surfaceHigh,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: accent != null
              ? accent!.withValues(alpha: 0.35)
              : AppColors.border,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: fg),
          const SizedBox(width: 4),
          Text(
            text,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: accent != null ? AppColors.textPrimary : AppColors.textSecondary,
            ),
          ),
        ],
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
                      '연속 ${s.attendanceStreak}일째 · 무료 ${s.attendedToday ? "완료" : "1회"} · 광고추가 ${s.dailyAdRouletteRemaining}/${Economy.dailyAdRouletteCap}회',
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
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const RouletteScreen(),
                  ),
                ),
                child: const Text('룰렛 가기'),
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
                      ? () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) =>
                                  const RouletteScreen(initialSpecial: true),
                            ),
                          )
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
