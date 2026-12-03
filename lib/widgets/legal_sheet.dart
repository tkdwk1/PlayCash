import 'package:flutter/material.dart';

import '../data/legal_content.dart';
import '../theme/app_theme.dart';

/// 앱 내에서 이용약관 및 개인정보 처리방침을 열람할 수 있는 바텀시트
void showLegalSheet(BuildContext context, {bool initialIsPrivacy = false}) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: AppColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (ctx) => _LegalSheetBody(initialIsPrivacy: initialIsPrivacy),
  );
}

class _LegalSheetBody extends StatefulWidget {
  const _LegalSheetBody({required this.initialIsPrivacy});

  final bool initialIsPrivacy;

  @override
  State<_LegalSheetBody> createState() => _LegalSheetBodyState();
}

class _LegalSheetBodyState extends State<_LegalSheetBody> {
  late bool _showPrivacy;

  @override
  void initState() {
    super.initState();
    _showPrivacy = widget.initialIsPrivacy;
  }

  @override
  Widget build(BuildContext context) {
    final title = _showPrivacy
        ? LegalContent.privacyPolicyTitle
        : LegalContent.termsOfServiceTitle;
    final updatedDate = _showPrivacy
        ? LegalContent.privacyPolicyUpdated
        : LegalContent.termsOfServiceUpdated;
    final content = _showPrivacy
        ? LegalContent.privacyPolicy
        : LegalContent.termsOfService;

    return DraggableScrollableSheet(
      initialChildSize: 0.88,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, scrollController) {
        final mq = MediaQuery.of(context);
        final bottomInset = mq.viewPadding.bottom > mq.padding.bottom
            ? mq.viewPadding.bottom
            : mq.padding.bottom;
        return Column(
          children: [
            // 드래그 핸들
            Center(
              child: Container(
                margin: const EdgeInsets.only(top: 10, bottom: 8),
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            // 탭 선택기 (이용약관 | 개인정보 처리방침)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: Row(
                children: [
                  Expanded(
                    child: _TabButton(
                      label: '서비스 이용약관',
                      isSelected: !_showPrivacy,
                      onTap: () => setState(() => _showPrivacy = false),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _TabButton(
                      label: '개인정보 처리방침',
                      isSelected: _showPrivacy,
                      onTap: () => setState(() => _showPrivacy = true),
                    ),
                  ),
                ],
              ),
            ),
            // 제목 및 제정일
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 6),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          updatedDate,
                          style: TextStyle(
                            fontSize: 11,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: Icon(Icons.close, color: AppColors.textSecondary),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: AppColors.border),
            // 본문 내용 (스크롤 가능)
            Expanded(
              child: Scrollbar(
                controller: scrollController,
                child: SingleChildScrollView(
                  controller: scrollController,
                  padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceHigh.withValues(alpha: 0.65),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: SelectableText(
                      content,
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.6,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            // 하단 닫기 버튼 (모바일 시스템 네비게이션 바 가림 방지)
            Padding(
              padding: EdgeInsets.fromLTRB(16, 8, 16, 12 + bottomInset),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('확인 완료'),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _TabButton extends StatelessWidget {
  const _TabButton({
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(vertical: 10),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: isSelected
              ? AppColors.blue.withValues(alpha: 0.16)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isSelected ? AppColors.blue : AppColors.border,
            width: isSelected ? 1.5 : 1,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: isSelected ? FontWeight.w800 : FontWeight.w500,
            color: isSelected ? AppColors.blue : AppColors.textSecondary,
          ),
        ),
      ),
    );
  }
}
