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
        color: c.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(6),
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
