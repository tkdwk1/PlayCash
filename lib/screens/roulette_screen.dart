import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../config/economy.dart';
import '../services/analytics_service.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import '../widgets/common.dart';
import '../widgets/reward_dialogs.dart';

/// 출석 룰렛 & 특별 룰렛 전용 화면
/// - 일일 출석 룰렛: 하루 1회 무료 + 영상 광고 시청 시 하루 최대 2회 추가 (매일 오전 6시 KST 초기화)
/// - 특별 룰렛: 연속 3일 이상 출석 시 25% 확률로 획득한 티켓 사용
class RouletteScreen extends StatefulWidget {
  const RouletteScreen({super.key, this.initialSpecial = false});

  final bool initialSpecial;

  @override
  State<RouletteScreen> createState() => _RouletteScreenState();
}

class _RouletteScreenState extends State<RouletteScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 4),
  );
  Animation<double>? _angle;
  late bool _isSpecial = widget.initialSpecial;
  bool _spinning = false;
  bool _showingAd = false;
  int? _resultIndex;
  bool _lastSpinWasAd = false;
  DailyAttendanceSpinResult? _attendanceResult;

  List<Color> get _colors => [
        AppColors.blue,
        AppColors.purple,
        AppColors.teal,
        AppColors.orange,
        AppColors.coral,
        AppColors.gold,
      ];

  List<int> get _rewards => _isSpecial
      ? Economy.specialRouletteRewards
      : Economy.dailyRouletteRewards;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _runWheelAnimation({
    required int idx,
    required VoidCallback onCompleted,
  }) {
    final n = _rewards.length;
    final seg = 2 * pi / n;
    final target = 2 * pi * 6 - (idx * seg + seg / 2);
    _angle = Tween<double>(
      begin: 0,
      end: target,
    ).animate(CurvedAnimation(parent: _c, curve: Curves.easeOutCubic));
    setState(() {
      _spinning = true;
      _resultIndex = null;
      _attendanceResult = null;
    });
    _c.forward(from: 0).then((_) {
      onCompleted();
      if (!mounted) return;
      setState(() {
        _resultIndex = idx;
        _spinning = false;
      });
    });
  }

  Future<void> _spinFreeDaily() async {
    final s = AppScope.read(context);
    if (_spinning || _showingAd || !s.canSpinFreeDailyRoulette) return;

    // 무료 출석 룰렛도 50% 확률로 전면 팝업 광고 노출 (X 버튼을 눌러 닫아야 룰렛 회전)
    if (Random().nextDouble() < Economy.dailyRoulettePopupAdChance) {
      setState(() => _showingAd = true);
      try {
        await showPopupAdDialog(context, placement: 'daily_roulette');
      } finally {
        if (mounted) setState(() => _showingAd = false);
      }
      if (!mounted || !s.canSpinFreeDailyRoulette) return;
    }

    final attRes = s.spinDailyAttendanceRoulette();
    _lastSpinWasAd = false;
    _runWheelAnimation(
      idx: attRes.index,
      onCompleted: () {
        s.applyDailyAttendanceResult(attRes);
        if (mounted) {
          setState(() => _attendanceResult = attRes);
          if (attRes.specialTicketDropped) {
            unawaited(_showSpecialTicketObtainedDialog(attRes.streak));
          }
        }
      },
    );
  }

  /// 특별 룰렛 티켓 획득 시 확실하게 인지할 수 있는 전용 축하 팝업
  Future<void> _showSpecialTicketObtainedDialog(int streak) async {
    final goSpecial = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        final isDark = AppColors.isDark;
        return Dialog(
          backgroundColor: AppColors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(22),
            side: BorderSide(
              color: AppColors.gold.withValues(alpha: 0.65),
              width: 1.5,
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(22, 24, 22, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 72,
                  height: 72,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        AppColors.gold.withValues(alpha: isDark ? 0.32 : 0.24),
                        AppColors.orange.withValues(alpha: isDark ? 0.18 : 0.14),
                      ],
                    ),
                    border: Border.all(
                      color: AppColors.gold.withValues(alpha: 0.7),
                      width: 1.5,
                    ),
                  ),
                  child: Icon(
                    Icons.confirmation_number_rounded,
                    color: AppColors.gold,
                    size: 38,
                  ),
                ),
                const SizedBox(height: 14),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                  decoration: BoxDecoration(
                    color: AppColors.gold.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '연속 $streak일 출석 보너스',
                    style: TextStyle(
                      color: AppColors.gold,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  '특별 룰렛 티켓 1장 획득!',
                  style: TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w900,
                    color: AppColors.textPrimary,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                Text(
                  '최대 ${fmtNum(Economy.specialRouletteRewards.last)}P가 걸린 특별 룰렛을\n지금 바로 돌려보실 수 있어요!',
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.45,
                    color: AppColors.textSecondary,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => Navigator.of(ctx).pop(false),
                        child: const Text('나중에'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 2,
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.gold,
                          foregroundColor: Colors.black,
                        ),
                        onPressed: () => Navigator.of(ctx).pop(true),
                        icon: const Icon(Icons.stars_rounded, size: 18),
                        label: const Text(
                          '특별 룰렛 가기',
                          style: TextStyle(fontWeight: FontWeight.w900),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
    if (goSpecial == true && mounted) {
      setState(() {
        _isSpecial = true;
        _resultIndex = null;
        _attendanceResult = null;
        _angle = null;
        _c.reset();
      });
    }
  }

  Future<void> _spinAdDaily() async {
    final s = AppScope.read(context);
    if (_spinning || s.dailyAdRouletteRemaining <= 0) return;

    unawaited(AnalyticsService.logRewardedAdShown(placement: 'roulette_extra'));
    final watched = await showRewardedAd(
      context,
      seconds: Economy.bonusAdSeconds,
      title: '출석 룰렛 추가 기회',
      placement: 'roulette_extra',
    );
    if (!watched || !mounted) return;

    final adRes = s.spinAdDailyRoulette();
    unawaited(
      AnalyticsService.logRewardedAdCompleted(
        placement: 'roulette_extra',
        rewardPoints: adRes.points,
      ),
    );
    _lastSpinWasAd = true;
    _runWheelAnimation(
      idx: adRes.index,
      onCompleted: () => s.applyAdDailyRouletteResult(adRes),
    );
  }

  Future<void> _spinSpecial() async {
    final s = AppScope.read(context);
    if (_spinning || _showingAd || s.rouletteTickets <= 0) return;

    setState(() => _showingAd = true);
    bool watched = false;
    try {
      unawaited(
        AnalyticsService.logRewardedAdShown(placement: 'special_roulette'),
      );
      watched = await showRewardedAd(
        context,
        seconds: Economy.bonusAdSeconds,
        title: '특별 룰렛 돌리기',
        placement: 'special_roulette',
      );
    } finally {
      if (mounted) setState(() => _showingAd = false);
    }
    if (!watched || !mounted || s.rouletteTickets <= 0) return;

    final idx = s.spinSpecialRoulette();
    unawaited(
      AnalyticsService.logRewardedAdCompleted(
        placement: 'special_roulette',
        rewardPoints: Economy.specialRouletteRewards[idx],
      ),
    );
    _lastSpinWasAd = false;
    _runWheelAnimation(
      idx: idx,
      onCompleted: () => s.applySpecialRouletteReward(idx),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final adRemain = s.dailyAdRouletteRemaining;
    final canFree = s.canSpinFreeDailyRoulette;

    return Scaffold(
      appBar: AppBar(
        title: const Text('행운 룰렛'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: AppColors.gold.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: AppColors.gold.withValues(alpha: 0.4),
                  ),
                ),
                child: Text(
                  '${fmtNum(s.points)} P',
                  style: TextStyle(
                    color: AppColors.gold,
                    fontWeight: FontWeight.w800,
                    fontSize: 13,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
        children: [
          // 1. 일일 룰렛 / 특별 룰렛 전환 탭
          SegmentedButton<bool>(
            segments: [
              const ButtonSegment<bool>(
                value: false,
                icon: Icon(Icons.casino_outlined),
                label: Text('일일 출석 룰렛'),
              ),
              ButtonSegment<bool>(
                value: true,
                icon: const Icon(Icons.stars_outlined),
                label: Text('특별 룰렛 (${s.rouletteTickets})'),
              ),
            ],
            selected: {_isSpecial},
            onSelectionChanged: _spinning
                ? null
                : (sel) {
                    setState(() {
                      _isSpecial = sel.first;
                      _resultIndex = null;
                      _attendanceResult = null;
                      _angle = null;
                      _c.reset();
                    });
                  },
          ),
          const SizedBox(height: 16),

          // 2. 상태 요약 카드
          AccentCard(
            color: _isSpecial ? AppColors.gold : AppColors.purple,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _isSpecial
                      ? '특별 룰렛 (최대 ${fmtNum(Economy.specialRouletteRewards.last)}P)'
                      : '일일 출석 룰렛 (최대 ${fmtNum(Economy.dailyRouletteRewards.last)}P)',
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  _isSpecial
                      ? '연속 ${Economy.minStreakForSpecialTicket}일 이상 출석 시 ${(Economy.specialTicketDropRate * 100).round()}% 확률로 드롭되는 특별 티켓으로 돌릴 수 있어요.'
                      : '하루 1회 무료 출석 + 영상 광고 시청으로 하루 ${Economy.dailyAdRouletteCap}회 추가 회전! (매일 오전 ${Economy.dailyResetHour}시 초기화)',
                  style: TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: _isSpecial
                      ? [
                          TagChip(
                            '보유 티켓 ${s.rouletteTickets}장',
                            color: s.rouletteTickets > 0
                                ? AppColors.gold
                                : AppColors.textSecondary,
                          ),
                          TagChip(
                            '연속 출석 ${s.attendanceStreak}일',
                            color: AppColors.teal,
                          ),
                        ]
                      : [
                          TagChip(
                            canFree ? '무료 1회 가능' : '오늘 무료 출석 완료',
                            color: canFree ? AppColors.teal : AppColors.textSecondary,
                          ),
                          TagChip(
                            '광고 추가 $adRemain/${Economy.dailyAdRouletteCap}회',
                            color: adRemain > 0
                                ? AppColors.gold
                                : AppColors.textSecondary,
                          ),
                          TagChip(
                            '연속 ${s.attendanceStreak}일째',
                            color: AppColors.purple,
                          ),
                        ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),

          // 3. 룰렛 휠 + 포인터
          Center(
            child: SizedBox(
              width: 260,
              height: 282,
              child: Stack(
                alignment: Alignment.topCenter,
                children: [
                  Positioned(
                    top: 22,
                    child: AnimatedBuilder(
                      animation: _c,
                      builder: (_, __) => Transform.rotate(
                        angle: _angle?.value ?? 0,
                        child: CustomPaint(
                          size: const Size(256, 256),
                          painter: RouletteWheelPainter(_rewards, _colors),
                        ),
                      ),
                    ),
                  ),
                  Icon(
                    Icons.arrow_drop_down,
                    size: 52,
                    color: AppColors.textPrimary,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),

          // 4. 당첨 결과 배너
          if (_resultIndex != null) ...[
            AccentCard(
              color: AppColors.gold,
              child: Column(
                children: [
                  Text(
                    '+${fmtNum(_rewards[_resultIndex!])} P 당첨!',
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w900,
                      color: AppColors.gold,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _isSpecial
                        ? '특별 룰렛 보상이 적립되었습니다.'
                        : (_lastSpinWasAd
                            ? '영상 광고 추가 룰렛 보상이 적립되었습니다.'
                            : '연속 ${_attendanceResult?.streak ?? s.attendanceStreak}일 출석 달성!'),
                    style: TextStyle(
                      fontSize: 12.5,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  if (_attendanceResult?.specialTicketDropped == true) ...[
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.gold.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.confirmation_number,
                            color: AppColors.gold,
                            size: 16,
                          ),
                          SizedBox(width: 6),
                          Text(
                            '보너스! 특별 룰렛 티켓 1장 획득!',
                            style: TextStyle(
                              color: AppColors.gold,
                              fontWeight: FontWeight.w800,
                              fontSize: 12.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextButton.icon(
                      onPressed: () => setState(() {
                        _isSpecial = true;
                        _resultIndex = null;
                        _attendanceResult = null;
                        _angle = null;
                        _c.reset();
                      }),
                      icon: Icon(Icons.stars_rounded,
                          size: 16, color: AppColors.gold),
                      label: Text(
                        '특별 룰렛 탭으로 이동하기',
                        style: TextStyle(
                          color: AppColors.gold,
                          fontWeight: FontWeight.w800,
                          fontSize: 12.5,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 14),
          ],

          // 5. 액션 버튼 영역
          if (_isSpecial)
            FilledButton.icon(
              onPressed: (_spinning || _showingAd || s.rouletteTickets <= 0)
                  ? null
                  : _spinSpecial,
              icon: Icon(
                s.rouletteTickets > 0 ? Icons.play_circle_outline : Icons.stars,
              ),
              label: Text(
                _spinning
                    ? '돌아가는 중...'
                    : (s.rouletteTickets > 0
                        ? '광고 보고 특별 룰렛 돌리기 (티켓 1장 · 보유 ${s.rouletteTickets}장)'
                        : '보유한 특별 티켓이 없습니다'),
              ),
            )
          else ...[
            // 하루 1회 무료 출석 룰렛
            FilledButton.icon(
              onPressed: (_spinning || !canFree) ? null : _spinFreeDaily,
              icon: Icon(canFree ? Icons.casino : Icons.check_circle_outline),
              label: Text(
                _spinning
                    ? '돌아가는 중...'
                    : (canFree ? '무료 출석 룰렛 돌리기 (1일 1회)' : '오늘 무료 출석 룰렛 완료'),
              ),
            ),
            const SizedBox(height: 10),
            // 영상 광고 보고 한번 더 돌리기 (하루 2회, 매일 오전 6시 초기화)
            FilledButton.tonalIcon(
              style: FilledButton.styleFrom(
                foregroundColor: adRemain > 0 ? AppColors.gold : null,
              ),
              onPressed: (_spinning || adRemain <= 0) ? null : _spinAdDaily,
              icon: const Icon(Icons.play_circle_outline),
              label: Text(
                adRemain > 0
                    ? '영상 광고 보고 한번 더 돌리기 ($adRemain/${Economy.dailyAdRouletteCap}회 남음)'
                    : '광고 추가 회전 모두 사용 (오전 ${Economy.dailyResetHour}시 초기화)',
              ),
            ),
          ],
        ],
      ),
    );
  }
}
