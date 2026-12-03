import 'dart:math' as math;

import 'package:flutter/material.dart';

/// 배틀그라운드 보급상자(Care Package) 스타일 커스텀 아이콘
/// - 빨간 철제 컨테이너 하단 + 파란 방수포(Tarp) 상단 덮개 + 검은 결속 스트랩 2줄 & 은색 버클
/// - [parachute] true 시 군용 낙하산 + 붉은 보급 연막 연출 표시 (개봉 다이얼로그용)
/// - [enabled] false 시 회색조로 표시 (보유 없음 상태)
class SupplyCrateIcon extends StatelessWidget {
  const SupplyCrateIcon({
    super.key,
    this.size = 44,
    this.parachute = false,
    this.enabled = true,
  });

  final double size;
  final bool parachute;
  final bool enabled;

  static const List<double> _greyscale = <double>[
    0.2126, 0.7152, 0.0722, 0, 0,
    0.2126, 0.7152, 0.0722, 0, 0,
    0.2126, 0.7152, 0.0722, 0, 0,
    0, 0, 0, 0.45, 0,
  ];

  @override
  Widget build(BuildContext context) {
    final icon = SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _SupplyCratePainter(parachute: parachute),
      ),
    );
    if (enabled) return icon;
    return ColorFiltered(
      colorFilter: const ColorFilter.matrix(_greyscale),
      child: icon,
    );
  }
}

class _SupplyCratePainter extends CustomPainter {
  _SupplyCratePainter({required this.parachute});

  final bool parachute;

  // PUBG 보급상자 시그니처 컬러 팔레트
  // 1) 하단 빨간 철제 상자
  static const _redLeft = Color(0xFFD93829);
  static const _redRight = Color(0xFFA92318);
  static const _redRibLight = Color(0xFFEF5344);
  static const _redRibDark = Color(0xFF7F170F);

  // 2) 상단 파란 방수포 (Blue Tarp)
  static const _tarpTop = Color(0xFF3378E8);
  static const _tarpLeft = Color(0xFF2661C9);
  static const _tarpRight = Color(0xFF1B4A9E);
  static const _tarpFold = Color(0xFF5B9BFF);

  // 3) 검은 결속 벨트(Webbing) & 금속 버클 & 외곽 프레임
  static const _strapTop = Color(0xFF252A32);
  static const _strapSide = Color(0xFF1A1E24);
  static const _buckle = Color(0xFFD8E1EB);
  static const _frame = Color(0xFF14181F);

  // 4) 군용 낙하산 (카키/올리브) & 붉은 연막
  static const _chuteA = Color(0xFF5D6B54);
  static const _chuteB = Color(0xFF4B5843);
  static const _smokeRed = Color(0xFFFF3B2F);

  // 아이소메트릭 꼭짓점 (단위 좌표 0~1)
  static const _t = Offset(0.50, 0.09); // 윗면 뒤
  static const _l = Offset(0.08, 0.30); // 윗면 왼쪽
  static const _r = Offset(0.92, 0.30); // 윗면 오른쪽
  static const _f = Offset(0.50, 0.51); // 윗면 앞
  static const _lb = Offset(0.08, 0.72); // 아랫면 왼쪽
  static const _fb = Offset(0.50, 0.93); // 아랫면 앞
  static const _rb = Offset(0.92, 0.72); // 아랫면 오른쪽

  static Offset _lerp(Offset a, Offset b, double t) => Offset.lerp(a, b, t)!;

  static Path _poly(List<Offset> pts) {
    final p = Path()..moveTo(pts.first.dx, pts.first.dy);
    for (final o in pts.skip(1)) {
      p.lineTo(o.dx, o.dy);
    }
    return p..close();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final s = math.min(size.width, size.height);
    canvas.save();
    canvas.translate((size.width - s) / 2, (size.height - s) / 2);
    canvas.scale(s);

    if (parachute) {
      const crateScale = 0.60;
      const dx = (1 - crateScale) / 2;
      const dy = 1 - crateScale;
      Offset toCrate(Offset p) =>
          Offset(dx + p.dx * crateScale, dy + p.dy * crateScale);

      _paintRedSmoke(canvas, dx, dy, crateScale);
      _paintParachute(canvas, [
        toCrate(_l),
        toCrate(_t),
        toCrate(_r),
        toCrate(_f),
      ]);

      canvas.save();
      canvas.translate(dx, dy);
      canvas.scale(crateScale);
      _paintCrate(canvas);
      canvas.restore();
    } else {
      _paintCrate(canvas);
    }
    canvas.restore();
  }

  void _paintCrate(Canvas canvas) {
    final fill = Paint()..style = PaintingStyle.fill;

    // 0. 바닥 그림자
    canvas.drawOval(
      Rect.fromCenter(
        center: const Offset(0.50, 0.95),
        width: 0.78,
        height: 0.09,
      ),
      Paint()..color = Colors.black.withValues(alpha: 0.22),
    );

    // 1. 하단 빨간 철제 컨테이너 전체 면 (좌/우)
    final leftFull = [_l, _f, _fb, _lb];
    final rightFull = [_f, _r, _rb, _fb];
    canvas.drawPath(_poly(leftFull), fill..color = _redLeft);
    canvas.drawPath(_poly(rightFull), fill..color = _redRight);

    // 철제 컨테이너 세로 요철(골판 리브) 디테일
    for (final u in [0.18, 0.50, 0.82]) {
      final topL = _lerp(_l, _f, u);
      final botL = _lerp(_lb, _fb, u);
      canvas.drawLine(
        _lerp(topL, botL, 0.42),
        _lerp(topL, botL, 0.93),
        Paint()
          ..color = _redRibLight.withValues(alpha: 0.55)
          ..strokeWidth = 0.018
          ..strokeCap = StrokeCap.round,
      );

      final topR = _lerp(_f, _r, u);
      final botR = _lerp(_fb, _rb, u);
      canvas.drawLine(
        _lerp(topR, botR, 0.42),
        _lerp(topR, botR, 0.93),
        Paint()
          ..color = _redRibDark.withValues(alpha: 0.55)
          ..strokeWidth = 0.018
          ..strokeCap = StrokeCap.round,
      );
    }

    // 하단 받침 스키드(검은 철제 베이스)
    const baseT = 0.88;
    canvas.drawPath(
      _poly([
        _lerp(_l, _lb, baseT),
        _lerp(_f, _fb, baseT),
        _fb,
        _lb,
      ]),
      fill..color = const Color(0xFF262B33),
    );
    canvas.drawPath(
      _poly([
        _lerp(_f, _fb, baseT),
        _lerp(_r, _rb, baseT),
        _rb,
        _fb,
      ]),
      fill..color = const Color(0xFF1B1F26),
    );

    // 2. 상단 파란 방수포 (윗면 전체 + 좌우 상단 40% 덮개)
    const tarpDrop = 0.40;
    final lTarpBot = _lerp(_l, _lb, tarpDrop);
    final fTarpBot = _lerp(_f, _fb, tarpDrop + 0.03);
    final rTarpBot = _lerp(_r, _rb, tarpDrop);

    // 좌측 방수포 스커트 (약간의 접힘 굴곡 표현)
    final leftTarp = Path()
      ..moveTo(_l.dx, _l.dy)
      ..lineTo(_f.dx, _f.dy)
      ..lineTo(fTarpBot.dx, fTarpBot.dy)
      ..quadraticBezierTo(
        _lerp(lTarpBot, fTarpBot, 0.5).dx,
        _lerp(lTarpBot, fTarpBot, 0.5).dy + 0.02,
        lTarpBot.dx,
        lTarpBot.dy,
      )
      ..close();
    canvas.drawPath(leftTarp, fill..color = _tarpLeft);

    // 우측 방수포 스커트
    final rightTarp = Path()
      ..moveTo(_f.dx, _f.dy)
      ..lineTo(_r.dx, _r.dy)
      ..lineTo(rTarpBot.dx, rTarpBot.dy)
      ..quadraticBezierTo(
        _lerp(fTarpBot, rTarpBot, 0.5).dx,
        _lerp(fTarpBot, rTarpBot, 0.5).dy + 0.02,
        fTarpBot.dx,
        fTarpBot.dy,
      )
      ..close();
    canvas.drawPath(rightTarp, fill..color = _tarpRight);

    // 윗면 방수포
    final topFace = [_t, _r, _f, _l];
    canvas.drawPath(_poly(topFace), fill..color = _tarpTop);

    // 방수포 주름 하이라이트
    canvas.drawLine(
      _lerp(_t, _l, 0.35),
      _lerp(_r, _f, 0.55),
      Paint()
        ..color = _tarpFold.withValues(alpha: 0.45)
        ..strokeWidth = 0.018
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawLine(
      _lerp(_l, _f, 0.06),
      _lerp(_l, _f, 0.94),
      Paint()
        ..color = Colors.white.withValues(alpha: 0.32)
        ..strokeWidth = 0.016
        ..strokeCap = StrokeCap.round,
    );

    // 방수포 하단 그림자 라인 (빨간 상자 위에 드리운 턱)
    canvas.drawLine(
      lTarpBot,
      fTarpBot,
      Paint()
        ..color = Colors.black.withValues(alpha: 0.32)
        ..strokeWidth = 0.020,
    );
    canvas.drawLine(
      fTarpBot,
      rTarpBot,
      Paint()
        ..color = Colors.black.withValues(alpha: 0.38)
        ..strokeWidth = 0.020,
    );

    // 3. 검은 결속 스트랩 (각 면에 2줄씩 격자형으로 결속) & 은색 버클
    const strapHalfW = 0.048;
    final toBackL = _t - _l;
    final toBackR = _t - _r;

    for (final centerU in [0.30, 0.70]) {
      final u0 = centerU - strapHalfW;
      final u1 = centerU + strapHalfW;

      // 좌측면 세로 스트랩
      final pl0 = _lerp(_l, _f, u0);
      final pl1 = _lerp(_l, _f, u1);
      final bl0 = _lerp(_lb, _fb, u0);
      final bl1 = _lerp(_lb, _fb, u1);
      canvas.drawPath(_poly([pl0, pl1, bl1, bl0]), fill..color = _strapSide);

      // 우측면 세로 스트랩
      final pr0 = _lerp(_f, _r, u0);
      final pr1 = _lerp(_f, _r, u1);
      final br0 = _lerp(_fb, _rb, u0);
      final br1 = _lerp(_fb, _rb, u1);
      canvas.drawPath(_poly([pr0, pr1, br1, br0]), fill..color = _strapSide);

      // 윗면 격자 스트랩 (좌→우뒤, 우→좌뒤 교차)
      canvas.drawPath(
        _poly([pl0, pl1, pl1 + toBackL, pl0 + toBackL]),
        fill..color = _strapTop,
      );
      canvas.drawPath(
        _poly([pr0, pr1, pr1 + toBackR, pr0 + toBackR]),
        fill..color = _strapTop,
      );

      // 은색 금속 버클 (방수포 경계 바로 아래)
      final buckleL = _lerp(
        _lerp(_l, _f, centerU),
        _lerp(_lb, _fb, centerU),
        0.50,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: buckleL, width: 0.052, height: 0.058),
          const Radius.circular(0.012),
        ),
        fill..color = _buckle,
      );

      final buckleR = _lerp(
        _lerp(_f, _r, centerU),
        _lerp(_fb, _rb, centerU),
        0.50,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: buckleR, width: 0.052, height: 0.058),
          const Radius.circular(0.012),
        ),
        fill..color = _buckle.withValues(alpha: 0.85),
      );
    }

    // 4. 외곽선 (깔끔한 아이콘 실루엣)
    final outline = Paint()
      ..style = PaintingStyle.stroke
      ..color = _frame
      ..strokeWidth = 0.038
      ..strokeJoin = StrokeJoin.round;

    canvas.drawPath(
      _poly([_t, _r, _rb, _fb, _lb, _l]),
      outline,
    );
    // 중앙 Y자 모서리 능선 강조
    final innerEdge = Paint()
      ..style = PaintingStyle.stroke
      ..color = _frame.withValues(alpha: 0.55)
      ..strokeWidth = 0.022
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(_l, _f, innerEdge);
    canvas.drawLine(_r, _f, innerEdge);
    canvas.drawLine(_f, _fb, innerEdge);
  }

  void _paintRedSmoke(Canvas canvas, double dx, double dy, double scale) {
    // 보급상자 우측 뒤에서 피어오르는 붉은 시그널 연막
    final base = Offset(dx + 0.78 * scale, dy + 0.25 * scale);
    final puffs = <(Offset, double, double)>[
      (base, 0.075, 0.42),
      (base + const Offset(0.05, -0.08), 0.095, 0.30),
      (base + const Offset(0.02, -0.17), 0.110, 0.18),
    ];
    for (final (pos, radius, alpha) in puffs) {
      canvas.drawCircle(
        pos,
        radius,
        Paint()..color = _smokeRed.withValues(alpha: alpha),
      );
    }
  }

  void _paintParachute(Canvas canvas, List<Offset> crateAnchors) {
    const center = Offset(0.50, 0.30);
    const rx = 0.43, ry = 0.26;
    const segments = 6;
    final rect = Rect.fromCenter(center: center, width: rx * 2, height: ry * 2);

    // 낙하산 줄 (어두운/밝은 배경 모두 잘 보이는 중성 그레이)
    final cord = Paint()
      ..color = const Color(0xFF8A94A0)
      ..strokeWidth = 0.014
      ..strokeCap = StrokeCap.round;
    final canopyPoints = [
      Offset(center.dx - rx * 0.90, center.dy + 0.01),
      Offset(center.dx - rx * 0.34, center.dy + 0.025),
      Offset(center.dx + rx * 0.90, center.dy + 0.01),
      Offset(center.dx + rx * 0.34, center.dy + 0.025),
    ];
    // crateAnchors: [L, T, R, F]
    canvas.drawLine(canopyPoints[0], crateAnchors[0], cord);
    canvas.drawLine(canopyPoints[1], crateAnchors[3], cord);
    canvas.drawLine(canopyPoints[2], crateAnchors[2], cord);
    canvas.drawLine(canopyPoints[3], crateAnchors[3], cord);
    canvas.drawLine(canopyPoints[1], crateAnchors[1], cord);
    canvas.drawLine(canopyPoints[3], crateAnchors[1], cord);

    // 캐노피 (배그 군용 보급 낙하산 특유의 올리브/카키 패널)
    const sweep = math.pi / segments;
    for (var i = 0; i < segments; i++) {
      final start = math.pi + i * sweep;
      final path = Path()
        ..moveTo(center.dx, center.dy)
        ..arcTo(rect, start, sweep, false)
        ..close();
      canvas.drawPath(
        path,
        Paint()..color = i.isEven ? _chuteA : _chuteB,
      );
    }

    // 캐노피 하단 스캘럽(물결) 테두리
    final hem = Path()..moveTo(center.dx - rx, center.dy);
    for (var i = 0; i < segments; i++) {
      final x0 = center.dx - rx + (2 * rx / segments) * i;
      final x1 = x0 + 2 * rx / segments;
      hem.quadraticBezierTo((x0 + x1) / 2, center.dy + 0.042, x1, center.dy);
    }
    hem.lineTo(center.dx - rx, center.dy);
    canvas.drawPath(hem, Paint()..color = const Color(0xFF394433));

    canvas.drawArc(
      rect,
      math.pi,
      math.pi,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..color = _frame
        ..strokeWidth = 0.024,
    );
  }

  @override
  bool shouldRepaint(covariant _SupplyCratePainter oldDelegate) =>
      oldDelegate.parachute != parachute;
}
