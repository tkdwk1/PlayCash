import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../config/economy.dart';
import '../services/admob_service.dart';
import '../services/analytics_service.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import 'common.dart';
import 'secret_room_door_reveal.dart';
import 'supply_crate_icon.dart';

// ════════════════════════════════════════
// 상자 개봉 연출
// ════════════════════════════════════════

/// 일반 보급상자 낙하(툭) → 바닥 먼지 → 천천히 확대 & 흔들림 연출 위젯
class _SupplyBoxDropReveal extends StatelessWidget {
  const _SupplyBoxDropReveal({required this.progress});

  final double progress;

  @override
  Widget build(BuildContext context) {
    final p = progress.clamp(0.0, 1.0);
    // 0.00 ~ 0.24: 위에서 바닥으로 툭 떨어짐 (낙하산 착용)
    final dropT = (p / 0.24).clamp(0.0, 1.0);
    final dropOffsetY = -54.0 * (1.0 - Curves.bounceOut.transform(dropT));
    final landed = p >= 0.24;

    // 0.20 ~ 0.48: 착지 먼지 퍼프
    final dustT = ((p - 0.20) / 0.28).clamp(0.0, 1.0);

    // 0.24 ~ 0.82: 착지 후 낙하산 소멸 + 배그 빨간 연막 피어오름
    final redSmokeT = ((p - 0.24) / 0.58).clamp(0.0, 1.0);

    // 0.28 ~ 0.82: 천천히 확대되면서 점점 강하게 흔들림
    final growT = Curves.easeInOut.transform(((p - 0.28) / 0.54).clamp(0.0, 1.0));
    final scale = 1.0 + 0.24 * growT;
    final shakeAngle =
        p >= 0.28 ? sin((p - 0.28) * 85) * (0.04 + 0.12 * growT) : 0.0;

    return SizedBox(
      width: 180,
      height: 140,
      child: Stack(
        alignment: Alignment.center,
        clipBehavior: Clip.none,
        children: [
          if (redSmokeT > 0.0)
            Positioned.fill(
              child: CustomPaint(
                painter: _RedSmokePainter(t: redSmokeT),
              ),
            ),
          if (dustT > 0.0 && dustT < 1.0)
            Positioned(
              bottom: 6,
              child: Opacity(
                opacity: (1.0 - dustT) * 0.75,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Transform.translate(
                      offset: Offset(-22 * dustT, -6 * dustT),
                      child: Container(
                        width: 24 + 14 * dustT,
                        height: 12 + 6 * dustT,
                        decoration: BoxDecoration(
                          color: const Color(0xFFD7CCC8),
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                    const SizedBox(width: 28),
                    Transform.translate(
                      offset: Offset(22 * dustT, -6 * dustT),
                      child: Container(
                        width: 24 + 14 * dustT,
                        height: 12 + 6 * dustT,
                        decoration: BoxDecoration(
                          color: const Color(0xFFD7CCC8),
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          Transform.translate(
            offset: Offset(0, dropOffsetY),
            child: Transform.scale(
              scale: scale,
              child: Transform.rotate(
                angle: shakeAngle,
                child: SupplyCrateIcon(size: 104, parachute: !landed),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RedSmokePainter extends CustomPainter {
  const _RedSmokePainter({required this.t});

  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final ease = Curves.easeOut.transform(t);
    final puffs = <Offset>[
      Offset(w * 0.58 + 18 * ease, h * 0.44 - 24 * ease),
      Offset(w * 0.46 - 14 * ease, h * 0.38 - 32 * ease),
      Offset(w * 0.64 + 26 * ease, h * 0.30 - 38 * ease),
      Offset(w * 0.52 + 6 * ease, h * 0.24 - 44 * ease),
      Offset(w * 0.38 - 22 * ease, h * 0.48 - 20 * ease),
    ];

    for (var i = 0; i < puffs.length; i++) {
      final radius = (14.0 + (i % 3) * 6.0) + 18.0 * ease;
      final alpha = (0.48 - i * 0.05) * (0.4 + 0.6 * ease);
      canvas.drawCircle(
        puffs[i],
        radius,
        Paint()
          ..color = (i.isEven
                  ? const Color(0xFFD32F2F)
                  : const Color(0xFFB71C1C))
              .withValues(alpha: alpha.clamp(0.0, 1.0)),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _RedSmokePainter oldDelegate) =>
      oldDelegate.t != t;
}

class _BoxDialogDismissResult {
  const _BoxDialogDismissResult({
    required this.openMore,
    this.popupAd = false,
    this.adOffered = false,
  });

  final bool openMore;
  final bool popupAd;
  final bool adOffered;
}

Future<void> showBoxOpenDialog(
  BuildContext context, {
  required bool golden,
  DateTime? expiry,
}) async {
  final s = AppScope.read(context);
  // expiry 지정 = 상자 목록 시트에서 특정 상자 1개 개봉 (개봉 후 목록으로 복귀)
  final single = expiry != null;
  if (golden) {
    unawaited(AnalyticsService.logRewardedAdShown(placement: 'golden_box'));
    final watched = await showRewardedAd(
      context,
      seconds: Economy.goldenAdSeconds,
      title: '비밀의 방 입장 광고',
      placement: 'golden_box',
    );
    if (!watched || !context.mounted) return;

    // 광고 시청 직후 딜레이 없이 0ms로 다이얼로그 즉시 오픈 + 병렬 비동기 서버 개봉
    final goldenFuture = s.openGoldenBoxAsync(expiry: expiry);
    unawaited(
      goldenFuture.then(
        (pts) => AnalyticsService.logRewardedAdCompleted(
          placement: 'golden_box',
          rewardPoints: pts,
        ),
      ),
    );
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _BoxRevealDialog(
        golden: true,
        goldenFuture: goldenFuture,
      ),
    );
    return;
  }

  while (context.mounted && s.normalBoxes > 0) {
    if (s.isFreeClaimOnCooldown) {
      await showFreeClaimCooldownDialog(context, isPlaytime: false);
      break;
    }

    // 0ms 즉각 다이얼로그 오픈: 네트워크 호출 완료를 멍하니 기다리지 않고
    // 애니메이션이 시작되는 동시에 병렬로 서버 비동기 개봉 실행!
    final openFuture = s.openNormalBoxAsync(expiry: expiry);
    final remainingAfterThis = max(0, s.normalBoxes - 1);

    final res = await showDialog<_BoxDialogDismissResult>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _BoxRevealDialog(
        golden: false,
        openFuture: openFuture,
        remainingBoxes: remainingAfterThis,
        allowOpenMore: !single,
      ),
    );

    if (!context.mounted) return;

    if (res?.popupAd == true) {
      await showPopupAdDialog(context, placement: 'box_open');
      if (!context.mounted) return;
    }

    if (res?.adOffered == true) {
      await _showAdOffer(context);
      if (!context.mounted) return;
    }

    if (single || res?.openMore != true) break;
  }
}

/// 누적 플레이시간 5분 단위 보상 즉시 수령 다이얼로그 (포인트 적립 + 확률적 열쇠 드롭 + 광고 노출)
Future<void> showPlaytimeRewardDialog(BuildContext context, int step) async {
  final s = AppScope.read(context);
  if (s.isFreeClaimOnCooldown) {
    await showFreeClaimCooldownDialog(context, isPlaytime: true);
    return;
  }
  final result = await s.claimPlaytimeStepAsync(step);
  if (result == null || !context.mounted) return;

  final minuteLabel = step * Economy.runtimeMinutesPerBox;
  final res = await showDialog<_BoxDialogDismissResult>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _BoxRevealDialog(
      golden: false,
      openFuture: Future.value(result),
      allowOpenMore: false,
      customTitle: '$minuteLabel분 플레이 보상',
      isPlaytimeReward: true,
    ),
  );

  if (!context.mounted) return;
  if (res?.popupAd == true) {
    await showPopupAdDialog(context, placement: 'playtime_reward');
    if (!context.mounted) return;
  }
  if (res?.adOffered == true) {
    await _showAdOffer(context);
  }
}

/// AdMob 전면 광고 45초 쿨다운 중 무료 1개씩 연속 수령 시 안내 다이얼로그
/// → 실시간 카운트다운 표시 + 대기 없이 광고 1회로 최대 5개 일괄 수령 제안
Future<void> showFreeClaimCooldownDialog(
  BuildContext context, {
  required bool isPlaytime,
}) async {
  final wantBatch = await showDialog<bool>(
    context: context,
    builder: (_) => _FreeClaimCooldownDialog(isPlaytime: isPlaytime),
  );
  if (wantBatch == true && context.mounted) {
    if (isPlaytime) {
      await showBatchPlaytimeRewardDialog(context);
    } else {
      await showBatchBoxOpenDialog(context);
    }
  }
}

class _FreeClaimCooldownDialog extends StatefulWidget {
  const _FreeClaimCooldownDialog({required this.isPlaytime});

  final bool isPlaytime;

  @override
  State<_FreeClaimCooldownDialog> createState() =>
      _FreeClaimCooldownDialogState();
}

class _FreeClaimCooldownDialogState extends State<_FreeClaimCooldownDialog> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      final s = AppScope.read(context);
      if (!s.isFreeClaimOnCooldown) {
        Navigator.of(context).pop(false);
        return;
      }
      setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final sec = s.freeClaimCooldownSeconds;
    final batchCnt =
        widget.isPlaytime ? s.nextBatchPlayStepCount : s.nextBatchBoxCount;
    final noun = widget.isPlaytime ? '플레이 보상' : '보급상자';

    return Dialog(
      backgroundColor: AppColors.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 24, 22, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 58,
              height: 58,
              decoration: BoxDecoration(
                color: AppColors.purple.withValues(alpha: 0.14),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.hourglass_top_rounded,
                color: AppColors.purple,
                size: 30,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              '잠시 후 무료로 받을 수 있어요',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w900,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              '연속 수령 보호를 위해 다음 무료 1개 수령까지\n약 $sec초 남았어요.\n기다리기 싫다면 짧은 영상 1회로 바로 받아보세요!',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                height: 1.45,
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 18),
            if (batchCnt > 0)
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.gold,
                    foregroundColor: Colors.black,
                    minimumSize: const Size.fromHeight(48),
                  ),
                  onPressed: () => Navigator.of(context).pop(true),
                  icon: const Icon(Icons.play_circle_fill_rounded, size: 20),
                  label: Text(
                    '영상 1회 보고 $noun $batchCnt개 바로 받기',
                    style: const TextStyle(fontWeight: FontWeight.w900),
                  ),
                ),
              ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: Text('$sec초 기다릴게요'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 보상형 광고 1회 시청 후 보급상자 최대 5개 한 번에 개봉
Future<void> showBatchBoxOpenDialog(BuildContext context) async {
  final s = AppScope.read(context);
  final cnt = s.nextBatchBoxCount;
  if (cnt <= 0) return;

  unawaited(AnalyticsService.logRewardedAdShown(placement: 'batch_box_open'));
  final watched = await showRewardedAd(
    context,
    seconds: Economy.batchClaimAdSeconds,
    title: '보급상자 $cnt개 한 번에 열기',
  );
  if (!watched || !context.mounted) return;

  final result = await s.openNormalBoxesBatchWithAdAsync();
  if (result == null || !context.mounted) return;
  unawaited(
    AnalyticsService.logRewardedAdCompleted(
      placement: 'batch_box_open',
      rewardPoints: result.totalPoints,
    ),
  );
  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _BatchRewardRevealDialog(
      title: '보급상자 ${result.count}개 일괄 개봉!',
      result: result,
    ),
  );
}

/// 보상형 광고 1회 시청 후 해금된 5분 플레이 보상 최대 5개 한 번에 수령
Future<void> showBatchPlaytimeRewardDialog(BuildContext context) async {
  final s = AppScope.read(context);
  final cnt = s.nextBatchPlayStepCount;
  if (cnt <= 0) return;

  unawaited(
    AnalyticsService.logRewardedAdShown(placement: 'batch_playtime_claim'),
  );
  final watched = await showRewardedAd(
    context,
    seconds: Economy.batchClaimAdSeconds,
    title: '플레이 보상 $cnt개 한 번에 받기',
  );
  if (!watched || !context.mounted) return;

  final result = await s.claimPlaytimeStepsBatchWithAdAsync();
  if (result == null || !context.mounted) return;
  unawaited(
    AnalyticsService.logRewardedAdCompleted(
      placement: 'batch_playtime_claim',
      rewardPoints: result.totalPoints,
    ),
  );
  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _BatchRewardRevealDialog(
      title: '플레이 보상 ${result.count}개 일괄 수령!',
      result: result,
    ),
  );
}

class _BatchRewardRevealDialog extends StatelessWidget {
  const _BatchRewardRevealDialog({
    required this.title,
    required this.result,
  });

  final String title;
  final BatchRewardResult result;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: AppColors.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 26, 24, 22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              title,
              style: TextStyle(
                color: AppColors.teal,
                fontSize: 15,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 16),
            const PointCoinIcon(size: 64),
            const SizedBox(height: 12),
            Text(
              '+${fmtNum(result.totalPoints)} P',
              style: TextStyle(
                fontSize: 36,
                fontWeight: FontWeight.w900,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 6,
              runSpacing: 6,
              children: [
                for (var i = 0; i < result.perItemPoints.length; i++)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceHigh,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Text(
                      '#${i + 1} +${result.perItemPoints[i]}P',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
              ],
            ),
            if (result.goldenDroppedCount > 0) ...[
              const SizedBox(height: 12),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: AppColors.gold.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.vpn_key_rounded,
                        color: AppColors.gold, size: 18),
                    const SizedBox(width: 6),
                    Text(
                      '비밀의 방 열쇠 +${result.goldenDroppedCount}개 획득!',
                      style: TextStyle(
                        color: AppColors.gold,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('확인'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 일일 배그 OX 퀴즈 결과 & 보상 다이얼로그
/// - 정답: 플레이시간 5분 보상과 완전 동일한 연출 + 열쇠 드롭 + 전면/선택형 광고 흐름
/// - 오답: 정답·해설 안내 + 소량 참여 보상(1P) 지급
Future<void> showQuizRewardDialog(
  BuildContext context,
  QuizAnswerResult result,
) async {
  if (result.isCorrect) {
    final res = await showDialog<_BoxDialogDismissResult>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _BoxRevealDialog(
        golden: false,
        openFuture: Future.value(result.toBoxOpenResult()),
        allowOpenMore: false,
        customTitle: '배그 OX 퀴즈 정답!',
        isPlaytimeReward: true,
      ),
    );
    if (!context.mounted) return;
    if (res?.popupAd == true) {
      await showPopupAdDialog(context, placement: 'quiz_reward');
      if (!context.mounted) return;
    }
    if (res?.adOffered == true) {
      await _showAdOffer(context);
    }
    return;
  }

  final ansLabel = result.question.answer ? 'O' : 'X';
  await showDialog<void>(
    context: context,
    builder: (ctx) => Dialog(
      backgroundColor: AppColors.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: AppColors.orange.withValues(alpha: 0.14),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.lightbulb_outline_rounded,
                color: AppColors.orange,
                size: 30,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              '아쉬워요! 정답은 $ansLabel예요',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.surfaceHigh,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.border),
              ),
              child: Text(
                result.question.explanation,
                style: TextStyle(
                  fontSize: 13,
                  height: 1.45,
                  color: AppColors.textSecondary,
                ),
                textAlign: TextAlign.center,
              ),
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.gold.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const PointCoinIcon(size: 18),
                  const SizedBox(width: 6),
                  Text(
                    '참여 보상 +${result.points}P 지급 완료',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('확인'),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _BoxRevealDialog extends StatefulWidget {
  const _BoxRevealDialog({
    required this.golden,
    this.openFuture,
    this.goldenFuture,
    this.remainingBoxes = 0,
    this.allowOpenMore = true,
    this.customTitle,
    this.isPlaytimeReward = false,
  });

  final bool golden;
  final Future<BoxOpenResult>? openFuture;
  final Future<int>? goldenFuture;
  final int remainingBoxes;
  final bool allowOpenMore;
  final String? customTitle;
  final bool isPlaytimeReward;

  @override
  State<_BoxRevealDialog> createState() => _BoxRevealDialogState();
}

class _BoxRevealDialogState extends State<_BoxRevealDialog>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c;
  int _points = 0;
  bool _goldenDropped = false;
  bool _popupAd = false;
  bool _adOffered = false;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    // 비밀의 방 3500ms / 일반 보급상자 2800ms / 5분·퀴즈 보상 800ms
    final isSupplyBox = !widget.golden && !widget.isPlaytimeReward;
    _c = AnimationController(
      vsync: this,
      duration: Duration(
        milliseconds: widget.golden ? 3500 : (isSupplyBox ? 2800 : 800),
      ),
    );

    if (widget.openFuture != null) {
      widget.openFuture!.then((r) {
        if (!mounted) return;
        setState(() {
          _points = r.points;
          _goldenDropped = r.goldenDropped;
          _popupAd = r.popupAd;
          _adOffered = r.adOffered;
          _loaded = true;
        });
        if (_c.value >= 0.45 && !_c.isAnimating && !_c.isCompleted) {
          _c.forward();
        }
      }).catchError((_) {
        if (!mounted) return;
        setState(() => _loaded = true);
        if (!_c.isCompleted) _c.forward();
      });
    } else if (widget.goldenFuture != null) {
      widget.goldenFuture!.then((pts) {
        if (!mounted) return;
        setState(() {
          _points = pts;
          _loaded = true;
        });
        if (_c.value >= 0.45 && !_c.isAnimating && !_c.isCompleted) {
          _c.forward();
        }
      }).catchError((_) {
        if (!mounted) return;
        setState(() => _loaded = true);
        if (!_c.isCompleted) _c.forward();
      });
    } else {
      _loaded = true;
    }

    _c.forward();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.golden
        ? AppColors.gold
        : (widget.isPlaytimeReward ? AppColors.teal : AppColors.blue);
    return Dialog(
      backgroundColor: AppColors.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: AnimatedBuilder(
          animation: _c,
          builder: (context, _) {
            final isSupplyBox = !widget.golden && !widget.isPlaytimeReward;
            final shake = _c.value < 0.5
                ? sin(_c.value * 60) * 0.12 * (1 - _c.value * 2)
                : 0.0;
            final openThreshold = widget.golden ? 0.84 : (isSupplyBox ? 0.82 : 0.50);
            final opened = _c.value >= openThreshold;
            final t = ((_c.value - openThreshold) / (1.0 - openThreshold))
                .clamp(0.0, 1.0);
            final count = (_points * Curves.easeOut.transform(t)).round();
            final ready = _c.isCompleted && _loaded;
            final canOpenMore = !widget.golden && widget.remainingBoxes > 0;
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  widget.customTitle ??
                      (widget.golden ? '비밀의 방' : '보급상자'),
                  style: TextStyle(color: color, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 20),
                SizedBox(
                  height: widget.golden ? 160 : (isSupplyBox ? 140 : 120),
                  child: widget.golden
                      ? SecretRoomDoorReveal(progress: _c.value, size: 160)
                      : (!opened && isSupplyBox)
                          ? _SupplyBoxDropReveal(progress: _c.value)
                          : Stack(
                              alignment: Alignment.center,
                              children: [
                                if (opened)
                                  Container(
                                    width: 120 * t + 20,
                                    height: 120 * t + 20,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: color.withValues(
                                        alpha: 0.25 * (1 - t) + 0.05,
                                      ),
                                    ),
                                  ),
                                Transform.rotate(
                                  angle: shake,
                                  child: !opened && widget.isPlaytimeReward
                                      ? const PointCoinIcon(size: 76)
                                      : Icon(
                                          Icons.auto_awesome,
                                          size: 64 + 12 * t,
                                          color: color,
                                        ),
                                ),
                              ],
                            ),
                ),
                const SizedBox(height: 12),
                Opacity(
                  opacity: opened ? 1 : 0,
                  child: Text(
                    '+${fmtNum(count)} P',
                    style: const TextStyle(
                      fontSize: 36,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
                if (_goldenDropped && ready) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.gold.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.vpn_key_rounded, color: AppColors.gold, size: 18),
                        SizedBox(width: 6),
                        Text(
                          '비밀의 방 열쇠 획득!',
                          style: TextStyle(
                            color: AppColors.gold,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                if (!widget.golden && !widget.isPlaytimeReward) ...[
                  const SizedBox(height: 8),
                  Text(
                    '남은 보급상자 ${widget.remainingBoxes}개',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
                const SizedBox(height: 18),
                if (widget.golden || !widget.allowOpenMore)
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: ready
                          ? () => Navigator.pop(
                                context,
                                _BoxDialogDismissResult(
                                  openMore: false,
                                  popupAd: _popupAd,
                                  adOffered: _adOffered,
                                ),
                              )
                          : null,
                      child: Text(widget.golden ? '닫기' : '확인'),
                    ),
                  )
                else
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: ready
                              ? () => Navigator.pop(
                                    context,
                                    _BoxDialogDismissResult(
                                      openMore: false,
                                      popupAd: _popupAd,
                                      adOffered: _adOffered,
                                    ),
                                  )
                              : null,
                          child: const Text('닫기'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 2,
                        child: FilledButton.icon(
                          onPressed: ready && canOpenMore
                              ? () => Navigator.pop(
                                    context,
                                    _BoxDialogDismissResult(
                                      openMore: true,
                                      popupAd: _popupAd,
                                      adOffered: _adOffered,
                                    ),
                                  )
                              : null,
                          icon: SupplyCrateIcon(size: 18, enabled: canOpenMore),
                          label: Text(
                            canOpenMore
                                ? '하나 더 개봉 (${widget.remainingBoxes})'
                                : '남은 상자 없음',
                          ),
                        ),
                      ),
                    ],
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// 일반 상자 개봉·무료 룰렛 시 확률적으로 노출되는 팝업(전면) 광고
/// - Android/iOS 실기기에서는 AdMob `InterstitialAd`를 우선 노출하며, 최소 간격 쿨다운(P2-03) 준수
/// - Web/테스트 환경 또는 광고 미로드 시 데모 팝업 다이얼로그로 안전 폴백
Future<void> showPopupAdDialog(
  BuildContext context, {
  String placement = 'box_open',
}) async {
  final status = await AdMobService.showInterstitial();
  if (status == InterstitialShowStatus.skippedCooldown) {
    return;
  }
  if (status == InterstitialShowStatus.shown) {
    unawaited(AnalyticsService.logPopupAdShown(placement: placement));
    return;
  }
  if (!AdMobService.fallbackToDemoOnNoFill || !context.mounted) {
    return;
  }
  AdMobService.markInterstitialShown();
  unawaited(AnalyticsService.logPopupAdShown(placement: placement));
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const _PopupAdDialog(),
  );
}

class _PopupAdDialog extends StatefulWidget {
  const _PopupAdDialog();

  @override
  State<_PopupAdDialog> createState() => _PopupAdDialogState();
}

class _PopupAdDialogState extends State<_PopupAdDialog> {
  int _remain = Economy.popupAdCloseDelaySeconds;
  Timer? _t;

  List<(String, String, IconData, Color)> get _samples => [
        (
          '게이밍 기어 특가전',
          '마우스·키보드·헤드셋 최대 40% 할인',
          Icons.headset_mic,
          AppColors.purple,
        ),
        ('스팀 시즌 세일', '인기 FPS 타이틀 주말 한정 할인', Icons.sports_esports, AppColors.blue),
        ('에너지 드링크 제로', '밤샘 스쿼드를 위한 무설탕 부스트', Icons.bolt, AppColors.teal),
      ];

  late final _ad = _samples[DateTime.now().millisecond % _samples.length];

  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(seconds: 1), (t) {
      if (_remain <= 1) t.cancel();
      setState(() => _remain--);
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final canClose = _remain <= 0;
    final (title, sub, icon, color) = _ad;
    return Dialog(
      backgroundColor: AppColors.surface,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            height: 200,
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [color.withValues(alpha: 0.7), AppColors.surfaceHigh],
              ),
            ),
            child: Stack(
              children: [
                Positioned(
                  top: 0,
                  left: 0,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black45,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: const Text(
                      'AD · 팝업 광고',
                      style: TextStyle(fontSize: 10, color: Colors.white70),
                    ),
                  ),
                ),
                Positioned(
                  top: 0,
                  right: 0,
                  child: canClose
                      ? IconButton.filled(
                          style: IconButton.styleFrom(
                            backgroundColor: Colors.black54,
                          ),
                          icon: const Icon(
                            Icons.close,
                            color: Colors.white,
                            size: 18,
                          ),
                          onPressed: () => Navigator.pop(context),
                        )
                      : Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black54,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Text(
                            '$_remain초',
                            style: const TextStyle(
                              fontSize: 12,
                              color: Colors.white,
                            ),
                          ),
                        ),
                ),
                Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const SizedBox(height: 16),
                      Icon(icon, size: 54, color: Colors.white),
                      const SizedBox(height: 12),
                      Text(
                        title,
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w900,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        sub,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 13,
                          color: Colors.white70,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    '[데모] 보급상자 개봉 시 확률 노출되는 팝업 광고',
                    style: TextStyle(
                      fontSize: 11,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: canClose ? () => Navigator.pop(context) : null,
                  child: Text(canClose ? '닫기' : '$_remain초 후 닫기'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

Future<void> _showAdOffer(BuildContext context) async {
  final accept = await showModalBottomSheet<bool>(
    context: context,
    useSafeArea: true,
    backgroundColor: AppColors.surface,
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Icon(
              Icons.local_fire_department,
              color: AppColors.orange,
              size: 40,
            ),
            const SizedBox(height: 12),
            Text(
              '보너스 찬스! 광고 보고 +${Economy.adOfferReward}P',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            Text(
              '원하실 때만 시청하세요. 건너뛰어도 불이익은 없어요.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.textSecondary),
            ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('광고 보기'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('다음에'),
            ),
          ],
        ),
      ),
    ),
  );
  if (accept != true || !context.mounted) return;
  final s = AppScope.read(context);
  unawaited(AnalyticsService.logRewardedAdShown(placement: 'ad_offer_bonus'));
  final ok = await showRewardedAd(
    context,
    seconds: Economy.bonusAdSeconds,
    title: '보너스 광고',
    placement: 'ad_offer_bonus',
  );
  if (!ok || !context.mounted) return;

  final bonusFuture = s.claimAdOfferAsync();
  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _AdBonusRewardDialog(bonusFuture: bonusFuture),
  );
}

/// 영상 광고를 시청하고 오늘 플레이시간 보상 한도를 +25분 확장 (최대 3회 = +75분, 최대 175분, 오전 6시 초기화)
Future<bool> showExpandDailyPlaytimeDialog(
  BuildContext context, {
  bool fromCapReached = false,
}) async {
  final s = AppScope.read(context);
  if (!s.canExpandDailyPlayMinutes) return false;
  final curCap = s.effectiveDailyPlayMinutesCap;
  final nextCap = curCap + Economy.dailyExtraPlayMinutesBonus;
  final nextCount = s.dailyExtraPlayExpandUsed + 1;
  final maxCount = Economy.dailyExtraPlayMinutesMaxCount;

  final accept = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: AppColors.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: Row(
        children: [
          Icon(Icons.more_time_rounded, color: AppColors.gold),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              fromCapReached
                  ? '일일 플레이시간 한도 도달!'
                  : '플레이시간 +${Economy.dailyExtraPlayMinutesBonus}분 늘리기 ($nextCount/$maxCount)',
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900),
            ),
          ),
        ],
      ),
      content: Text(
        fromCapReached
            ? '현재 플레이시간 보상 한도($curCap분)에 도달했어요.\n영상 광고를 시청하면 오늘 한도가 $curCap분 → $nextCap분으로 늘어나 추가 5분 보상을 바로 받을 수 있어요! (하루 최대 $maxCount회 · 오전 ${Economy.dailyResetHour}시 초기화)'
            : '영상 광고를 시청하면 오늘 보상을 받을 수 있는 누적 플레이시간 한도가 $curCap분 → $nextCap분으로 늘어납니다.\n(하루 최대 $maxCount회 중 $nextCount회차 · 매일 오전 ${Economy.dailyResetHour}시 초기화)',
        style: TextStyle(
          color: AppColors.textSecondary,
          fontSize: 13,
          height: 1.45,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('닫기'),
        ),
        FilledButton.icon(
          onPressed: () => Navigator.pop(ctx, true),
          icon: const Icon(Icons.play_circle_outline, size: 18),
          label: Text('광고 보고 +${Economy.dailyExtraPlayMinutesBonus}분 늘리기'),
        ),
      ],
    ),
  );
  if (accept != true || !context.mounted) return false;

  unawaited(
    AnalyticsService.logRewardedAdShown(
      placement: 'expand_daily_playtime_cap',
    ),
  );
  final watched = await showRewardedAd(
    context,
    seconds: Economy.bonusAdSeconds,
    title: '플레이시간 +${Economy.dailyExtraPlayMinutesBonus}분 늘리기',
    placement: 'expand_daily_playtime_cap',
  );
  if (!watched || !context.mounted) return false;

  final ok = await s.expandDailyPlayMinutesWithAdAsync();
  if (ok) {
    unawaited(
      AnalyticsService.logRewardedAdCompleted(
        placement: 'expand_daily_playtime_cap',
        rewardPoints: 0,
      ),
    );
    if (context.mounted) {
      showSnack(
        context,
        '오늘 플레이시간 보상 한도가 ${s.effectiveDailyPlayMinutesCap}분으로 늘어났어요!',
      );
    }
  }
  return ok;
}

class _AdBonusRewardDialog extends StatefulWidget {
  const _AdBonusRewardDialog({required this.bonusFuture});

  final Future<int> bonusFuture;

  @override
  State<_AdBonusRewardDialog> createState() => _AdBonusRewardDialogState();
}

class _AdBonusRewardDialogState extends State<_AdBonusRewardDialog> {
  int _points = Economy.adOfferReward;
  bool _synced = false;

  @override
  void initState() {
    super.initState();
    widget.bonusFuture.then((pts) {
      if (!mounted) return;
      setState(() {
        _points = pts;
        _synced = true;
      });
    }).catchError((_) {
      if (!mounted) return;
      setState(() => _synced = true);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: AppColors.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '보너스 광고 적립 완료',
              style: TextStyle(
                color: AppColors.orange,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 18),
            Container(
              width: 88,
              height: 88,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.orange.withValues(alpha: 0.16),
              ),
              child: Icon(
                Icons.local_fire_department_rounded,
                size: 48,
                color: AppColors.orange,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              '+${fmtNum(_points)} P',
              style: TextStyle(
                fontSize: 36,
                fontWeight: FontWeight.w900,
                color: AppColors.gold,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '선택형 보너스 광고 포인트를 획득했어요!',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 22),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _synced ? () => Navigator.pop(context) : null,
                child: Text(_synced ? '확인' : '적립 중...'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ════════════════════════════════════════
// 보상형 광고 (AdMob RewardedAd + 데모/웹 안전 폴백)
// ════════════════════════════════════════

Future<bool> showRewardedAd(
  BuildContext context, {
  required int seconds,
  required String title,
  String placement = 'rewarded',
}) async {
  final status = await AdMobService.showRewarded(placement: placement);
  if (status == RewardedShowStatus.rewarded) {
    return true;
  }
  if (status == RewardedShowStatus.dismissedWithoutReward) {
    if (context.mounted) {
      showSnack(context, '광고를 끝까지 시청해야 보상을 받을 수 있어요.');
    }
    return false;
  }
  if (!AdMobService.fallbackToDemoOnNoFill) {
    if (context.mounted) {
      showSnack(context, '현재 준비된 광고가 없습니다. 잠시 후 다시 시도해주세요.');
    }
    return false;
  }
  if (!context.mounted) return false;
  final r = await Navigator.of(context).push<bool>(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => _FakeAdPage(seconds: seconds, title: title),
    ),
  );
  return r ?? false;
}

class _FakeAdPage extends StatefulWidget {
  const _FakeAdPage({required this.seconds, required this.title});

  final int seconds;
  final String title;

  @override
  State<_FakeAdPage> createState() => _FakeAdPageState();
}

class _FakeAdPageState extends State<_FakeAdPage> {
  late int _remain = widget.seconds;
  Timer? _t;

  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(seconds: 1), (t) {
      if (_remain <= 1) t.cancel();
      setState(() => _remain--);
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final done = _remain <= 0;
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Stack(
          children: [
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.play_circle_outline,
                    size: 96,
                    color: Colors.white24,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    widget.title,
                    style: const TextStyle(color: Colors.white54),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    '[데모] 보상형 동영상 광고 영역',
                    style: TextStyle(color: Colors.white30, fontSize: 12),
                  ),
                  const SizedBox(height: 24),
                  SizedBox(
                    width: 220,
                    child: LinearProgressIndicator(
                      value: 1 - _remain / widget.seconds,
                      color: AppColors.gold,
                      backgroundColor: Colors.white12,
                    ),
                  ),
                ],
              ),
            ),
            Positioned(
              top: 12,
              right: 12,
              child: done
                  ? FilledButton.icon(
                      onPressed: () => Navigator.pop(context, true),
                      icon: const Icon(Icons.card_giftcard),
                      label: const Text('보상 받기'),
                    )
                  : Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white12,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        '$_remain초 후 보상',
                        style: const TextStyle(color: Colors.white),
                      ),
                    ),
            ),
            Positioned(
              top: 12,
              left: 4,
              child: IconButton(
                icon: const Icon(Icons.close, color: Colors.white54),
                onPressed: () => Navigator.pop(context, false),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ════════════════════════════════════════
// 일일 출석 룰렛 & 특별 룰렛 (2종 분리)
// ════════════════════════════════════════

Future<void> showDailyAttendanceRouletteDialog(BuildContext context) {
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const _RouletteDialog(isSpecial: false),
  );
}

Future<void> showSpecialRouletteDialog(BuildContext context) {
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const _RouletteDialog(isSpecial: true),
  );
}

class _RouletteDialog extends StatefulWidget {
  const _RouletteDialog({required this.isSpecial});

  final bool isSpecial;

  @override
  State<_RouletteDialog> createState() => _RouletteDialogState();
}

class _RouletteDialogState extends State<_RouletteDialog>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 4),
  );
  Animation<double>? _angle;
  int? _result;
  DailyAttendanceSpinResult? _attendanceResult;
  bool _spinning = false;

  List<Color> get _colors => [
        AppColors.blue,
        AppColors.purple,
        AppColors.teal,
        AppColors.orange,
        AppColors.coral,
        AppColors.gold,
      ];

  List<int> get _rewards => widget.isSpecial
      ? Economy.specialRouletteRewards
      : Economy.dailyRouletteRewards;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _spin() {
    final s = AppScope.read(context);
    late final int idx;
    DailyAttendanceSpinResult? attRes;

    if (widget.isSpecial) {
      idx = s.spinSpecialRoulette();
    } else {
      attRes = s.spinDailyAttendanceRoulette();
      idx = attRes.index;
    }

    final n = _rewards.length;
    final seg = 2 * pi / n;
    // 포인터는 상단(-pi/2). idx 세그먼트 중앙이 상단에 오도록 회전
    final target = 2 * pi * 6 - (idx * seg + seg / 2);
    _angle = Tween<double>(
      begin: 0,
      end: target,
    ).animate(CurvedAnimation(parent: _c, curve: Curves.easeOutCubic));
    setState(() => _spinning = true);
    _c.forward(from: 0).then((_) {
      if (widget.isSpecial) {
        s.applySpecialRouletteReward(idx);
      } else {
        s.applyDailyAttendanceResult(attRes!);
      }
      if (!mounted) return;
      setState(() {
        _result = idx;
        _attendanceResult = attRes;
        _spinning = false;
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.isSpecial ? '특별 룰렛 (고단가)' : '일일 출석 룰렛';
    final sub = widget.isSpecial
        ? '연속 ${Economy.minStreakForSpecialTicket}일 이상 출석 시 확률 드롭되는 특별 티켓 전용'
        : '매일 1회 꽝 없는 출석 포인트! (${Economy.minStreakForSpecialTicket}일+ 연속 시 ${(Economy.specialTicketDropRate * 100).round()}% 확률로 특별 티켓 추가 드롭)';

    return Dialog(
      backgroundColor: AppColors.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              title,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 6),
            Text(
              sub,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 11.5,
                color: AppColors.textSecondary,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: 240,
              height: 260,
              child: Stack(
                alignment: Alignment.topCenter,
                children: [
                  Positioned(
                    top: 20,
                    child: AnimatedBuilder(
                      animation: _c,
                      builder: (_, __) => Transform.rotate(
                        angle: _angle?.value ?? 0,
                        child: CustomPaint(
                          size: const Size(240, 240),
                          painter: RouletteWheelPainter(_rewards, _colors),
                        ),
                      ),
                    ),
                  ),
                  const Icon(
                    Icons.arrow_drop_down,
                    size: 48,
                    color: Colors.white,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            if (_result != null) ...[
              Text(
                '+${fmtNum(_rewards[_result!])} P 당첨!',
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w900,
                  color: AppColors.gold,
                ),
              ),
              if (_attendanceResult != null) ...[
                const SizedBox(height: 6),
                Text(
                  '연속 ${_attendanceResult!.streak}일 출석 달성!',
                  style: TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                  ),
                ),
                if (_attendanceResult!.specialTicketDropped) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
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
                          size: 18,
                        ),
                        SizedBox(width: 6),
                        Text(
                          '보너스! 특별 룰렛 티켓 1장 획득!',
                          style: TextStyle(
                            color: AppColors.gold,
                            fontWeight: FontWeight.w800,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ],
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: _result == null
                  ? FilledButton(
                      onPressed: _spinning ? null : _spin,
                      child: Text(
                        _spinning
                            ? '돌아가는 중...'
                            : (widget.isSpecial
                                  ? '돌리기 (특별 티켓 1장)'
                                  : '출석하고 룰렛 돌리기'),
                      ),
                    )
                  : FilledButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('확인'),
                    ),
            ),
            if (_result == null && !_spinning)
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('닫기'),
              ),
          ],
        ),
      ),
    );
  }
}

class RouletteWheelPainter extends CustomPainter {
  RouletteWheelPainter(this.values, this.colors);

  final List<int> values;
  final List<Color> colors;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final r = size.width / 2;
    final seg = 2 * pi / values.length;
    for (var i = 0; i < values.length; i++) {
      final paint = Paint()..color = colors[i % colors.length];
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: r),
        -pi / 2 + i * seg,
        seg,
        true,
        paint,
      );
      final label = '${values[i]}P';
      final tp = TextPainter(
        text: TextSpan(
          text: label,
          style: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w900,
            fontSize: label.length >= 5 ? 12.5 : 14,
            shadows: const [
              Shadow(
                color: Color(0x66000000),
                blurRadius: 3,
                offset: Offset(0, 1),
              ),
            ],
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final a = -pi / 2 + i * seg + seg / 2;
      canvas.save();
      canvas.translate(
        center.dx + cos(a) * r * 0.65,
        center.dy + sin(a) * r * 0.65,
      );
      canvas.rotate(a + pi / 2);
      tp.paint(canvas, Offset(-tp.width / 2, -tp.height / 2));
      canvas.restore();
    }
    canvas.drawCircle(center, 18, Paint()..color = AppColors.surface);
    canvas.drawCircle(
      center,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..color = Colors.white24,
    );
  }

  @override
  bool shouldRepaint(covariant RouletteWheelPainter oldDelegate) {
    if (oldDelegate.values.length != values.length) return true;
    for (var i = 0; i < values.length; i++) {
      if (oldDelegate.values[i] != values[i]) return true;
    }
    if (oldDelegate.colors.length != colors.length) return true;
    for (var i = 0; i < colors.length; i++) {
      if (oldDelegate.colors[i] != colors[i]) return true;
    }
    return false;
  }
}

// ════════════════════════════════════════
// 게임 종료 정산 (몰아보기)
// ════════════════════════════════════════

Future<void> showSettlementSheet(BuildContext context, Settlement st) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => _SettlementView(st: st),
  );
}

class _SettlementView extends StatefulWidget {
  const _SettlementView({required this.st});

  final Settlement st;

  @override
  State<_SettlementView> createState() => _SettlementViewState();
}

class _SettlementViewState extends State<_SettlementView>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  )..forward();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.st.match;
    final win = m.rank == 1;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              win ? '이겼닭! 오늘 저녁은 치킨이닭!' : '매치 종료 · 정산',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w900,
                color: win ? AppColors.gold : AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '${m.map} · ${m.mode} · #${m.rank}/${m.totalTeams} · ${m.kills}킬 · 딜량 ${m.damage}',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.textSecondary),
            ),
            const SizedBox(height: 24),
            AnimatedBuilder(
              animation: _c,
              builder: (_, __) {
                final v = Curves.easeOutCubic.transform(_c.value);
                return Column(
                  children: [
                    Text(
                      '+${(widget.st.total * v).round()}분',
                      style: TextStyle(
                        fontSize: 56,
                        fontWeight: FontWeight.w900,
                        color: AppColors.teal,
                      ),
                    ),
                    Text(
                      '오늘 플레이시간 적립',
                      style: TextStyle(color: AppColors.textSecondary),
                    ),
                  ],
                );
              },
            ),
            const SizedBox(height: 24),
            _row(
              Icons.timer,
              '매치 누적 플레이시간 (${Economy.minutesPerBox}분당 보상)',
              '${widget.st.addedPlayMinutes}분',
              AppColors.blue,
              badge: widget.st.boosted
                  ? 'x${Economy.partyBoosterMultiplier} 부스터'
                  : null,
            ),
            _row(
              Icons.assignment_turned_in,
              '일일 미션 달성 (미션함에서 수령)',
              widget.st.newlyCompletedMissions > 0
                  ? '+${widget.st.newlyCompletedMissions}건 달성!'
                  : '진행도 반영됨',
              AppColors.orange,
            ),
            if (m.rejectReason != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  '보상 제외: ${m.rejectReason}',
                  style: TextStyle(color: AppColors.coral, fontSize: 12),
                ),
              ),
            if (widget.st.boosted)
              Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text(
                  '파티원 정보가 매치 API와 일치해 부스터가 적용되었습니다.',
                  style: TextStyle(color: AppColors.teal, fontSize: 12),
                ),
              ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('확인하고 상자·미션함 보러 가기'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _row(
    IconData icon,
    String label,
    String valueText,
    Color c, {
    String? badge,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Icon(icon, color: c, size: 20),
          const SizedBox(width: 10),
          Flexible(child: Text(label, overflow: TextOverflow.ellipsis)),
          if (badge != null) ...[
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: AppColors.teal.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                badge,
                style: TextStyle(
                  fontSize: 11,
                  color: AppColors.teal,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
          const Spacer(),
          Text(valueText, style: const TextStyle(fontWeight: FontWeight.w800)),
        ],
      ),
    );
  }
}
