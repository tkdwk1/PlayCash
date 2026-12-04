import 'dart:math';

import 'package:flutter/material.dart';

/// 배그 에란겔 비밀의 방(지하 창고 철문) 개방 시네마틱 연출 위젯.
/// - 0.00 ~ 0.25: 전구 깜빡임 + 철문 "드드득" 진동 + 레버 잠금 해제
/// - 0.25 ~ 0.72: 오른쪽 경첩 축으로 철문이 묵직하게 열리며 황금빛 & 연기 푸욱 퍼짐
/// - 0.72 ~ 1.00: 완전 개방 및 황금빛 여운
class SecretRoomDoorReveal extends StatelessWidget {
  const SecretRoomDoorReveal({
    super.key,
    required this.progress,
    this.size = 160,
  });

  /// 0.0 ~ 1.0 애니메이션 진행률
  final double progress;
  final double size;

  @override
  Widget build(BuildContext context) {
    final p = progress.clamp(0.0, 1.0);

    // 1. 0.0~0.25 구간: 드드득 진동 + 레버 회전
    final isShaking = p < 0.28;
    final shakeX = isShaking ? sin(p * 95) * 2.8 * (1 - p / 0.28) : 0.0;
    final shakeY = isShaking ? cos(p * 75) * 1.2 * (1 - p / 0.28) : 0.0;
    final handleTurn = (p / 0.22).clamp(0.0, 1.0);
    final unlocked = p >= 0.20;

    // 2. 0.25~0.75 구간: 문 열림 (0 -> 1)
    final openT = Curves.easeInOutCubic.transform(
      ((p - 0.24) / 0.48).clamp(0.0, 1.0),
    );

    // 3. 0.30~1.00 구간: 연기 푸욱 퍼짐
    final smokeT = Curves.easeOut.transform(
      ((p - 0.26) / 0.65).clamp(0.0, 1.0),
    );

    return SizedBox(
      width: size * 1.25,
      height: size,
      child: Transform.translate(
        offset: Offset(shakeX, shakeY),
        child: Stack(
          alignment: Alignment.center,
          clipBehavior: Clip.none,
          children: [
            // 배경 지하실 나무 벽 + 문틀 + 내부 황금빛
            CustomPaint(
              size: Size(size * 1.25, size),
              painter: _SecretRoomFramePainter(
                openT: openT,
                unlocked: unlocked,
                bulbFlicker: p < 0.25 ? (sin(p * 50) > -0.3 ? 1.0 : 0.45) : 1.0,
              ),
            ),

            // 3D 경첩 회전하는 육중한 철문 (오른쪽 경첩 축)
            Positioned(
              left: (size * 1.25 - size * 0.50) / 2,
              top: size * 0.14,
              width: size * 0.50,
              height: size * 0.74,
              child: Transform(
                alignment: Alignment.centerRight,
                transform: Matrix4.identity()
                  ..setEntry(3, 2, 0.0022)
                  ..rotateY(openT * 1.42),
                child: CustomPaint(
                  painter: _SecretDoorLeafPainter(
                    handleTurn: handleTurn,
                    unlocked: unlocked,
                  ),
                ),
              ),
            ),

            // 문이 열릴 때 아래·양옆으로 푸욱 퍼지는 연기 & 황금 스파크
            if (smokeT > 0.01)
              Positioned.fill(
                child: IgnorePointer(
                  child: CustomPaint(
                    painter: _SmokeAndSparkPainter(t: smokeT),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _SecretRoomFramePainter extends CustomPainter {
  const _SecretRoomFramePainter({
    required this.openT,
    required this.unlocked,
    required this.bulbFlicker,
  });

  final double openT;
  final bool unlocked;
  final double bulbFlicker;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // 어두운 지하실 나무 벽 배경
    final bgRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(0, 0, w, h),
      const Radius.circular(14),
    );
    canvas.drawRRect(
      bgRect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF2B2118), Color(0xFF1A1410)],
        ).createShader(Rect.fromLTWH(0, 0, w, h)),
    );

    // 나무 판자 세로 결
    final plankPaint = Paint()
      ..color = const Color(0xFF120D0A).withValues(alpha: 0.55)
      ..strokeWidth = 1.2;
    for (double x = 14; x < w; x += 18) {
      canvas.drawLine(Offset(x, 0), Offset(x, h), plankPaint);
    }

    // 두꺼운 회색 철제 문틀
    final frameW = h * 0.58;
    final frameH = h * 0.80;
    final frameLeft = (w - frameW) / 2;
    final frameTop = h * 0.11;
    final frameRect = Rect.fromLTWH(frameLeft, frameTop, frameW, frameH);
    canvas.drawRect(
      frameRect,
      Paint()..color = const Color(0xFF9EA4AC),
    );
    canvas.drawRect(
      frameRect,
      Paint()
        ..color = const Color(0xFF5D636B)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0,
    );

    // 문 안쪽 개구부 (어둠 -> 황금빛 보물방)
    final innerW = h * 0.50;
    final innerH = h * 0.74;
    final innerRect = Rect.fromLTWH(
      (w - innerW) / 2,
      h * 0.14,
      innerW,
      innerH,
    );
    canvas.drawRect(innerRect, Paint()..color = const Color(0xFF0A0908));

    if (openT > 0.02) {
      canvas.drawRect(
        innerRect,
        Paint()
          ..shader = RadialGradient(
            center: const Alignment(0, 0.05),
            radius: 0.9,
            colors: [
              const Color(0xFFFFE57F).withValues(alpha: 0.95 * openT),
              const Color(0xFFFFB300).withValues(alpha: 0.55 * openT),
              Colors.transparent,
            ],
          ).createShader(innerRect),
      );
    }

    // 문 하단 노랑-검정 사선 안전 줄무늬 문턱
    final sillRect = Rect.fromLTWH(
      innerRect.left,
      innerRect.bottom - 9,
      innerRect.width,
      9,
    );
    canvas.save();
    canvas.clipRect(sillRect);
    canvas.drawRect(sillRect, Paint()..color = const Color(0xFFE0A82E));
    final stripePaint = Paint()
      ..color = const Color(0xFF222222)
      ..strokeWidth = 4.5;
    for (double sx = sillRect.left - 12; sx < sillRect.right + 12; sx += 10) {
      canvas.drawLine(
        Offset(sx, sillRect.bottom),
        Offset(sx + 8, sillRect.top),
        stripePaint,
      );
    }
    canvas.restore();

    // 왼쪽 위 천장에 매달린 백열 전구
    final bulbX = frameLeft - 8;
    final bulbY = frameTop + 26;
    canvas.drawLine(
      Offset(bulbX, 0),
      Offset(bulbX, bulbY - 6),
      Paint()
        ..color = const Color(0xFF3E3A35)
        ..strokeWidth = 1.6,
    );
    // 전구 빛무리
    canvas.drawCircle(
      Offset(bulbX, bulbY),
      18 * bulbFlicker,
      Paint()
        ..color = const Color(0xFFFFE082).withValues(alpha: 0.28 * bulbFlicker),
    );
    // 전구 알맹이
    canvas.drawCircle(
      Offset(bulbX, bulbY),
      5.5,
      Paint()..color = const Color(0xFFFFF8E1),
    );
  }

  @override
  bool shouldRepaint(covariant _SecretRoomFramePainter oldDelegate) =>
      oldDelegate.openT != openT ||
      oldDelegate.unlocked != unlocked ||
      oldDelegate.bulbFlicker != bulbFlicker;
}

class _SecretDoorLeafPainter extends CustomPainter {
  const _SecretDoorLeafPainter({
    required this.handleTurn,
    required this.unlocked,
  });

  final double handleTurn;
  final bool unlocked;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final doorRect = Rect.fromLTWH(0, 0, w, h);

    // 육중한 흰색/회색 철문 본체
    canvas.drawRect(
      doorRect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFDCDFE4), Color(0xFFB5BAC2)],
        ).createShader(doorRect),
    );
    canvas.drawRect(
      doorRect,
      Paint()
        ..color = const Color(0xFF6B717A)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );

    // 상단 작은 노란 경고판
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(w * 0.5, h * 0.14), width: w * 0.26, height: 8),
        const Radius.circular(1.5),
      ),
      Paint()..color = const Color(0xFFE0A82E),
    );

    // 중앙 사각 유리창 (어두운 창)
    final winRect = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset(w * 0.5, h * 0.34), width: w * 0.42, height: h * 0.18),
      const Radius.circular(2),
    );
    canvas.drawRRect(winRect, Paint()..color = const Color(0xFF282D33));
    canvas.drawRRect(
      winRect,
      Paint()
        ..color = const Color(0xFF5D636B)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );

    // 오른쪽 경첩 3개
    final hingePaint = Paint()..color = const Color(0xFF4A4F57);
    for (final hy in [0.18, 0.50, 0.82]) {
      canvas.drawRect(
        Rect.fromLTWH(w - 5, h * hy - 5, 5, 10),
        hingePaint,
      );
    }

    // 왼쪽 잠금장치 LED (빨강 -> 초록) + 회전하는 레버 손잡이
    canvas.drawCircle(
      Offset(w * 0.16, h * 0.52),
      2.8,
      Paint()..color = unlocked ? const Color(0xFF4CAF50) : const Color(0xFFE53935),
    );

    canvas.save();
    canvas.translate(w * 0.16, h * 0.60);
    canvas.rotate(handleTurn * 0.75);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(-2, -2, 14, 4.5),
        const Radius.circular(2),
      ),
      Paint()..color = const Color(0xFF454A52),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _SecretDoorLeafPainter oldDelegate) =>
      oldDelegate.handleTurn != handleTurn || oldDelegate.unlocked != unlocked;
}

class _SmokeAndSparkPainter extends CustomPainter {
  const _SmokeAndSparkPainter({required this.t});

  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final fade = (1.0 - (t - 0.45).clamp(0.0, 0.55) / 0.55).clamp(0.0, 1.0);

    // 연기 구름 퍼프 (문 하단·양옆에서 바깥으로 푸욱 퍼짐)
    final puffs = <Offset>[
      Offset(w * 0.34 - 28 * t, h * 0.82 - 14 * t),
      Offset(w * 0.50, h * 0.85 - 22 * t),
      Offset(w * 0.66 + 28 * t, h * 0.80 - 16 * t),
      Offset(w * 0.42 - 16 * t, h * 0.64 - 26 * t),
      Offset(w * 0.58 + 18 * t, h * 0.62 - 24 * t),
    ];

    for (var i = 0; i < puffs.length; i++) {
      final radius = (12.0 + (i % 3) * 5.0) + 22.0 * t;
      canvas.drawCircle(
        puffs[i],
        radius,
        Paint()
          ..color = const Color(0xFFE8EAED).withValues(alpha: 0.36 * fade),
      );
    }

    // 황금 스파크 파티클
    final sparkPaint = Paint()
      ..color = const Color(0xFFFFD54F).withValues(alpha: 0.9 * fade);
    for (var i = 0; i < 8; i++) {
      final angle = -pi / 2 + (i - 3.5) * 0.42;
      final dist = 16 + 44 * t;
      final sx = w * 0.5 + cos(angle) * dist;
      final sy = h * 0.55 + sin(angle) * dist;
      canvas.drawCircle(Offset(sx, sy), 2.4 * (1 - t * 0.4), sparkPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _SmokeAndSparkPainter oldDelegate) =>
      oldDelegate.t != t;
}
