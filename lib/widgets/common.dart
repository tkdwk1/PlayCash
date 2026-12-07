import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../utils/format.dart';

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key, this.trailing});

  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 20, 4, 10),
      child: Row(
        children: [
          Text(text,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
          const Spacer(),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}

/// 로드맵 카드처럼 왼쪽 컬러 바가 있는 카드
class AccentCard extends StatelessWidget {
  const AccentCard({
    super.key,
    required this.color,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.onTap,
  });

  final Color color;
  final Widget child;
  final EdgeInsets padding;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(
            border: Border(left: BorderSide(color: color, width: 4)),
          ),
          padding: padding,
          child: child,
        ),
      ),
    );
  }
}

class PointsText extends StatelessWidget {
  const PointsText(this.points, {super.key, this.size = 14, this.signed = false});

  final int points;
  final double size;
  final bool signed;

  @override
  Widget build(BuildContext context) {
    Theme.of(context);
    final color = !signed
        ? AppColors.textPrimary
        : (points >= 0 ? AppColors.teal : AppColors.coral);
    final prefix = signed && points > 0 ? '+' : '';
    return Text(
      '$prefix${fmtNum(points)} P',
      style: TextStyle(fontSize: size, fontWeight: FontWeight.w800, color: color),
    );
  }
}

/// PlayCash 전용 포인트 코인 아이콘 (홈 · 게이지 · 스토어 전 화면 통일)
class PointCoinIcon extends StatelessWidget {
  const PointCoinIcon({
    super.key,
    this.size = 18,
    this.muted = false,
  });

  final double size;
  final bool muted;

  @override
  Widget build(BuildContext context) {
    Theme.of(context);
    if (muted) {
      return Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: AppColors.textSecondary.withValues(alpha: 0.28),
          border: Border.all(
            color: AppColors.textSecondary.withValues(alpha: 0.45),
            width: 1,
          ),
        ),
        child: Text(
          'P',
          style: TextStyle(
            fontSize: size * 0.62,
            fontWeight: FontWeight.w900,
            color: AppColors.surface,
            height: 1.0,
          ),
        ),
      );
    }

    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFFFE066), Color(0xFFF5A623)],
        ),
        border: Border.all(
          color: const Color(0xFFD48806),
          width: size >= 24 ? 1.5 : 1.0,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFFF5A623).withValues(alpha: 0.28),
            blurRadius: 4,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: Text(
        'P',
        style: TextStyle(
          fontSize: size * 0.6,
          fontWeight: FontWeight.w900,
          color: const Color(0xFF4A2B00),
          height: 1.0,
        ),
      ),
    );
  }
}

class TagChip extends StatelessWidget {
  const TagChip(this.label, {super.key, this.color});

  final String label;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    Theme.of(context);
    final c = color ?? AppColors.blue;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: c.withValues(alpha: AppColors.isDark ? 0.16 : 0.11),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: c.withValues(alpha: AppColors.isDark ? 0.28 : 0.24),
          width: 0.8,
        ),
      ),
      child: Text(label,
          style: TextStyle(fontSize: 11, color: c, fontWeight: FontWeight.w700)),
    );
  }
}

class StatColumn extends StatelessWidget {
  const StatColumn({super.key, required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    Theme.of(context);
    return Column(
      children: [
        Text(value,
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
        const SizedBox(height: 2),
        Text(label,
            style: TextStyle(fontSize: 11, color: AppColors.textSecondary)),
      ],
    );
  }
}

void showSnack(BuildContext context, String msg) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text(msg),
      behavior: SnackBarBehavior.floating,
    ));
}

/// 필수 입력칸이 비어 있을 때 입력칸 아래에 표시하는 문구
const requiredFieldMessage = '필수 입력입니다';

/// 비어 있는 필수 입력 항목을 알려주는 팝업
Future<void> showRequiredFieldsDialog(BuildContext context, List<String> fields) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: AppColors.surface,
      icon: Icon(Icons.error_outline, color: AppColors.coral, size: 36),
      title: const Text('필수 입력입니다'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final f in fields)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text('· $f (필수 입력입니다)',
                  style: const TextStyle(fontWeight: FontWeight.w700)),
            ),
          const SizedBox(height: 8),
          Text('비어 있는 필수 항목을 모두 입력한 뒤 다시 시도해주세요.',
              style: TextStyle(color: AppColors.textSecondary)),
        ],
      ),
      actions: [
        FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('확인')),
      ],
    ),
  );
}

/// PUBG 공식 API 에셋(`pubg/api-assets/Assets/Icons/Insignias`) 기반 경쟁전 티어 엠블럼 위젯
class PubgTierIcon extends StatelessWidget {
  const PubgTierIcon({
    super.key,
    required this.tier,
    this.size = 44,
    this.fallbackColor,
  });

  final String tier;
  final double size;
  final Color? fallbackColor;

  /// 한국어·영문 티어 문자열을 공식 PUBG 티어 PNG 에셋 경로로 매핑
  static String assetPathForTier(String raw) {
    final t = raw.trim().toLowerCase();
    if (t.isEmpty ||
        t.contains('언랭') ||
        t.contains('unrank') ||
        t.contains('배치') ||
        t.contains('조회')) {
      return 'assets/images/tiers/Unranked.png';
    }
    if (t.contains('마스터') ||
        t.contains('master') ||
        t.contains('서바이버') ||
        t.contains('survivor') ||
        t.contains('그랜드')) {
      return 'assets/images/tiers/Master.png';
    }

    final sub = _extractSubTier(t);
    if (t.contains('다이아') || t.contains('diamond') || t.contains('크리스탈') || t.contains('crystal')) {
      return 'assets/images/tiers/Diamond-$sub.png';
    }
    if (t.contains('플래티넘') || t.contains('플래') || t.contains('platinum')) {
      return 'assets/images/tiers/Platinum-$sub.png';
    }
    if (t.contains('골드') || t.contains('gold')) {
      return 'assets/images/tiers/Gold-$sub.png';
    }
    if (t.contains('실버') || t.contains('silver')) {
      return 'assets/images/tiers/Silver-$sub.png';
    }
    if (t.contains('브론즈') || t.contains('bronze')) {
      return 'assets/images/tiers/Bronze-$sub.png';
    }
    return 'assets/images/tiers/Unranked.png';
  }

  static int _extractSubTier(String lowerTier) {
    final digitMatch = RegExp(r'[1-5]').firstMatch(lowerTier);
    if (digitMatch != null) {
      return int.parse(digitMatch.group(0)!);
    }
    if (lowerTier.endsWith('iv') || lowerTier.contains(' iv')) return 4;
    if (lowerTier.endsWith('iii') || lowerTier.contains(' iii')) return 3;
    if (lowerTier.endsWith('ii') || lowerTier.contains(' ii')) return 2;
    if (lowerTier.endsWith('v') || lowerTier.contains(' v')) return 5;
    if (lowerTier.endsWith('i') || lowerTier.contains(' i')) return 1;
    return 1;
  }

  @override
  Widget build(BuildContext context) {
    final path = assetPathForTier(tier);
    return Image.asset(
      path,
      width: size,
      height: size,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.high,
      errorBuilder: (_, __, ___) => Icon(
        Icons.military_tech,
        size: size * 0.6,
        color: fallbackColor ?? AppColors.gold,
      ),
    );
  }
}
