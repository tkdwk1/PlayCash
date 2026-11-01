import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../config/economy.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';

// ════════════════════════════════════════
// 상자 개봉 연출
// ════════════════════════════════════════

Future<void> showBoxOpenDialog(BuildContext context, {required bool golden}) async {
  final s = AppScope.read(context);
  if (golden) {
    final watched = await showRewardedAd(context,
        seconds: Economy.goldenAdSeconds, title: '황금상자 개봉 광고');
    if (!watched || !context.mounted) return;
    final pts = s.openGoldenBox();
    await showDialog<void>(
      context: context,
      builder: (_) => _BoxRevealDialog(points: pts, golden: true),
    );
    return;
  }

  final r = s.openNormalBox();
  await showDialog<void>(
    context: context,
    builder: (_) => _BoxRevealDialog(points: r.points, golden: false, goldenDropped: r.goldenDropped),
  );
  if (r.adOffered && context.mounted) {
    await _showAdOffer(context);
  }
}

class _BoxRevealDialog extends StatefulWidget {
  const _BoxRevealDialog({
    required this.points,
    required this.golden,
    this.goldenDropped = false,
  });

  final int points;
  final bool golden;
  final bool goldenDropped;

  @override
  State<_BoxRevealDialog> createState() => _BoxRevealDialogState();
}

class _BoxRevealDialogState extends State<_BoxRevealDialog>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1400))
    ..forward();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.golden ? AppColors.gold : AppColors.blue;
    return Dialog(
      backgroundColor: AppColors.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: AnimatedBuilder(
          animation: _c,
          builder: (context, _) {
            final shake = _c.value < 0.5 ? sin(_c.value * 60) * 0.12 * (1 - _c.value * 2) : 0.0;
            final opened = _c.value >= 0.5;
            final t = ((_c.value - 0.5) * 2).clamp(0.0, 1.0);
            final count = (widget.points * Curves.easeOut.transform(t)).round();
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(widget.golden ? '황금상자' : '리워드 상자',
                    style: TextStyle(color: color, fontWeight: FontWeight.w800)),
                const SizedBox(height: 20),
                SizedBox(
                  height: 120,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      if (opened)
                        Container(
                          width: 120 * t + 20,
                          height: 120 * t + 20,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: color.withValues(alpha: 0.25 * (1 - t) + 0.05),
                          ),
                        ),
                      Transform.rotate(
                        angle: shake,
                        child: Icon(
                          opened ? Icons.auto_awesome : Icons.inventory_2,
                          size: opened ? 64 + 12 * t : 80,
                          color: color,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Opacity(
                  opacity: opened ? 1 : 0,
                  child: Text('+${fmtNum(count)} P',
                      style: const TextStyle(fontSize: 36, fontWeight: FontWeight.w900)),
                ),
                if (widget.goldenDropped && _c.isCompleted) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: AppColors.gold.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.star, color: AppColors.gold, size: 18),
                        SizedBox(width: 6),
                        Text('황금상자 드롭!',
                            style: TextStyle(color: AppColors.gold, fontWeight: FontWeight.w800)),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: _c.isCompleted ? () => Navigator.pop(context) : null,
                    child: const Text('확인'),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

Future<void> _showAdOffer(BuildContext context) async {
  final accept = await showModalBottomSheet<bool>(
    context: context,
    backgroundColor: AppColors.surface,
    builder: (ctx) => Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Icon(Icons.local_fire_department, color: AppColors.orange, size: 40),
          const SizedBox(height: 12),
          Text('보너스 찬스! 광고 보고 +${Economy.adOfferReward}P',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          const Text('원하실 때만 시청하세요. 건너뛰어도 불이익은 없어요.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.textSecondary)),
          const SizedBox(height: 20),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('광고 보기')),
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('다음에')),
        ],
      ),
    ),
  );
  if (accept != true || !context.mounted) return;
  final s = AppScope.read(context);
  final ok = await showRewardedAd(context, seconds: Economy.bonusAdSeconds, title: '보너스 광고');
  if (ok) s.claimAdOffer();
}

// ════════════════════════════════════════
// 보상형 광고 (목업) - 실제: google_mobile_ads RewardedAd
// ════════════════════════════════════════

Future<bool> showRewardedAd(BuildContext context,
    {required int seconds, required String title}) async {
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
                  const Icon(Icons.play_circle_outline, size: 96, color: Colors.white24),
                  const SizedBox(height: 16),
                  Text(widget.title, style: const TextStyle(color: Colors.white54)),
                  const SizedBox(height: 4),
                  const Text('[데모] 보상형 동영상 광고 영역',
                      style: TextStyle(color: Colors.white30, fontSize: 12)),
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
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: Colors.white12,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text('$_remain초 후 보상',
                          style: const TextStyle(color: Colors.white)),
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
// 특별 룰렛
// ════════════════════════════════════════

Future<void> showRouletteDialog(BuildContext context) {
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const _RouletteDialog(),
  );
}

class _RouletteDialog extends StatefulWidget {
  const _RouletteDialog();

  @override
  State<_RouletteDialog> createState() => _RouletteDialogState();
}

class _RouletteDialogState extends State<_RouletteDialog>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(seconds: 4));
  Animation<double>? _angle;
  int? _result;
  bool _spinning = false;

  static const _colors = [
    AppColors.blue, AppColors.purple, AppColors.teal,
    AppColors.orange, AppColors.coral, AppColors.gold,
  ];

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _spin() {
    final s = AppScope.read(context);
    final idx = s.spinRoulette();
    final n = Economy.rouletteRewards.length;
    final seg = 2 * pi / n;
    // 포인터는 상단(-pi/2). idx 세그먼트 중앙이 상단에 오도록 회전
    final target = 2 * pi * 6 - (idx * seg + seg / 2);
    _angle = Tween<double>(begin: 0, end: target)
        .animate(CurvedAnimation(parent: _c, curve: Curves.easeOutCubic));
    setState(() => _spinning = true);
    _c.forward(from: 0).then((_) {
      s.applyRouletteReward(idx);
      setState(() {
        _result = idx;
        _spinning = false;
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: AppColors.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('특별 룰렛',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
            const SizedBox(height: 20),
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
                          painter: _WheelPainter(Economy.rouletteRewards, _colors),
                        ),
                      ),
                    ),
                  ),
                  const Icon(Icons.arrow_drop_down, size: 48, color: Colors.white),
                ],
              ),
            ),
            const SizedBox(height: 16),
            if (_result != null)
              Text('+${fmtNum(Economy.rouletteRewards[_result!])} P 당첨!',
                  style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: AppColors.gold)),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: _result == null
                  ? FilledButton(
                      onPressed: _spinning ? null : _spin,
                      child: Text(_spinning ? '돌아가는 중...' : '돌리기 (티켓 1장)'),
                    )
                  : FilledButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('확인'),
                    ),
            ),
            if (_result == null && !_spinning)
              TextButton(onPressed: () => Navigator.pop(context), child: const Text('닫기')),
          ],
        ),
      ),
    );
  }
}

class _WheelPainter extends CustomPainter {
  _WheelPainter(this.values, this.colors);

  final List<int> values;
  final List<Color> colors;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final r = size.width / 2;
    final seg = 2 * pi / values.length;
    for (var i = 0; i < values.length; i++) {
      final paint = Paint()..color = colors[i % colors.length];
      canvas.drawArc(Rect.fromCircle(center: center, radius: r),
          -pi / 2 + i * seg, seg, true, paint);
      final tp = TextPainter(
        text: TextSpan(
          text: '${values[i]}P',
          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 14),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final a = -pi / 2 + i * seg + seg / 2;
      canvas.save();
      canvas.translate(center.dx + cos(a) * r * 0.65, center.dy + sin(a) * r * 0.65);
      canvas.rotate(a + pi / 2);
      tp.paint(canvas, Offset(-tp.width / 2, -tp.height / 2));
      canvas.restore();
    }
    canvas.drawCircle(center, 18, Paint()..color = AppColors.surface);
    canvas.drawCircle(center, r, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..color = Colors.white24);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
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
        borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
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
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1800))
    ..forward();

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
                width: 40, height: 4,
                decoration: BoxDecoration(color: AppColors.border, borderRadius: BorderRadius.circular(2)),
              ),
            ),
            const SizedBox(height: 16),
            Text(win ? '이겼닭! 오늘 저녁은 치킨이닭!' : '매치 종료 · 정산',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w900,
                  color: win ? AppColors.gold : AppColors.textPrimary,
                )),
            const SizedBox(height: 4),
            Text('${m.map} · ${m.mode} · #${m.rank}/${m.totalTeams} · ${m.kills}킬 · 딜량 ${m.damage}',
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.textSecondary)),
            const SizedBox(height: 24),
            AnimatedBuilder(
              animation: _c,
              builder: (_, __) {
                final v = Curves.easeOutCubic.transform(_c.value);
                return Column(
                  children: [
                    Text('+${(widget.st.total * v).round()}',
                        style: const TextStyle(fontSize: 56, fontWeight: FontWeight.w900, color: AppColors.teal)),
                    const Text('리워드 상자 적립',
                        style: TextStyle(color: AppColors.textSecondary)),
                  ],
                );
              },
            ),
            const SizedBox(height: 24),
            _row(Icons.timer, '시간 보상 (게임 중 큐 적립)', widget.st.timeBoxes, AppColors.blue,
                badge: widget.st.boosted ? 'x${Economy.partyBoosterMultiplier} 부스터' : null),
            _row(Icons.emoji_events, '매치 미션', widget.st.missionBoxes, AppColors.orange),
            if (m.rejectReason != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text('미션 보상 제외: ${m.rejectReason}',
                    style: const TextStyle(color: AppColors.coral, fontSize: 12)),
              ),
            if (widget.st.boosted)
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text('파티원 정보가 매치 API와 일치해 부스터가 적용되었습니다.',
                    style: TextStyle(color: AppColors.teal, fontSize: 12)),
              ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('확인하고 상자 열러 가기'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _row(IconData icon, String label, int n, Color c, {String? badge}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Icon(icon, color: c, size: 20),
          const SizedBox(width: 10),
          Text(label),
          if (badge != null) ...[
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: AppColors.teal.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(badge, style: const TextStyle(fontSize: 11, color: AppColors.teal, fontWeight: FontWeight.w800)),
            ),
          ],
          const Spacer(),
          Text('$n개', style: const TextStyle(fontWeight: FontWeight.w800)),
        ],
      ),
    );
  }
}
