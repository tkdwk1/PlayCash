import 'package:flutter/material.dart';

import '../services/admin_service.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import '../widgets/common.dart';

/// P1-13: 운영자 어드민 최소판 — 유저 조회, 포인트 수동 조정, 제재
class AdminScreen extends StatefulWidget {
  const AdminScreen({
    super.key,
    this.adminService,
  });

  final AdminService? adminService;

  @override
  State<AdminScreen> createState() => _AdminScreenState();
}

class _AdminScreenState extends State<AdminScreen> {
  late final AdminService _service;
  final _listScrollCtrl = ScrollController();
  final _userLookupKey = GlobalKey();
  final _queryCtrl = TextEditingController();
  final _deltaCtrl = TextEditingController();
  final _pointReasonCtrl = TextEditingController();
  final _banReasonCtrl = TextEditingController();

  bool _loading = false;
  bool _loadingEconomy = false;
  bool _submitting = false;
  String? _errorMessage;
  bool _isPermissionError = false;
  AdminEconomySummary? _economy;
  List<AdminUserSummary> _flaggedUsers = const [];
  List<AdminErrorReport> _errorReports = const [];
  List<AdminRedemptionItem> _redemptions = const [];
  int _pendingRedemptionCount = 0;
  String _redemptionFilter = 'PENDING';
  bool _loadingRedemptions = false;
  AdminUserSummary? _user;
  List<AdminLedgerItem> _ledger = const [];

  @override
  void initState() {
    super.initState();
    _service = widget.adminService ?? AdminService();
    _loadEconomySummary();
    _loadFlaggedUsers();
    _loadErrorReports();
    _loadRedemptions();
  }

  Future<void> _loadRedemptions({String? status}) async {
    final targetStatus = status ?? _redemptionFilter;
    setState(() {
      _redemptionFilter = targetStatus;
      _loadingRedemptions = true;
    });
    try {
      final res = await _service.listRedemptions(status: targetStatus);
      if (!mounted) return;
      setState(() {
        _redemptions = res.items;
        _pendingRedemptionCount = res.pendingCount;
      });
    } on AdminServiceException {
      // 권한 미설정 시 조용히 스킵
    } finally {
      if (mounted) setState(() => _loadingRedemptions = false);
    }
  }

  Future<void> _approveSingleRedemption(AdminRedemptionItem item) async {
    final pinCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: Text('${item.title} 승인'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '신청자: ${item.pubgName ?? item.username ?? item.uid}\n'
              '사용 포인트: ${fmtNum(item.pricePoints)}P',
              style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
            ),
            if (item.isSuspicious) ...[
              const SizedBox(height: 8),
              Text(
                '⚠️ 의심 계정(점수 ${item.abuseScore})입니다. 검수 후 승인하세요.',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppColors.coral,
                ),
              ),
            ],
            const SizedBox(height: 12),
            TextField(
              controller: pinCtrl,
              decoration: const InputDecoration(
                labelText: '발급 PIN 번호 (비워두면 베타 테스트 PIN 자동 생성)',
                hintText: '예) 1234-5678-9012-3456',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('취소'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('승인 및 발급'),
          ),
        ],
      ),
    );
    final pin = pinCtrl.text.trim();
    pinCtrl.dispose();
    if (ok != true || !mounted) return;

    setState(() => _submitting = true);
    try {
      final n = await _service.reviewRedemption(
        orderId: item.id,
        decision: 'APPROVE',
        pin: pin.isEmpty ? null : pin,
      );
      if (!mounted) return;
      showSnack(context, n > 0 ? '상품권 승인 및 PIN 발급 완료!' : '이미 처리된 신청입니다.');
      await _loadRedemptions();
    } on AdminServiceException catch (e) {
      if (mounted) showSnack(context, e.message);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _rejectSingleRedemption(AdminRedemptionItem item) async {
    final reasonCtrl = TextEditingController(text: '어뷰징 의심 계정 검수 반려');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: Text('${item.title} 반려 (환불)'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '반려 시 홀드된 ${fmtNum(item.pricePoints)}P가 유저 계정에 즉시 환불됩니다.',
              style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: reasonCtrl,
              decoration: const InputDecoration(labelText: '반려 사유'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('취소'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.coral),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('반려 및 환불'),
          ),
        ],
      ),
    );
    final reason = reasonCtrl.text.trim();
    reasonCtrl.dispose();
    if (ok != true || !mounted) return;

    setState(() => _submitting = true);
    try {
      final n = await _service.reviewRedemption(
        orderId: item.id,
        decision: 'REJECT',
        reason: reason.isEmpty ? '운영 검수 기준 미충족' : reason,
      );
      if (!mounted) return;
      showSnack(
        context,
        n > 0 ? '교환 반려 및 ${fmtNum(item.pricePoints)}P 환불 완료!' : '이미 처리된 신청입니다.',
      );
      await _loadRedemptions();
    } on AdminServiceException catch (e) {
      if (mounted) showSnack(context, e.message);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _inspectApplicant(AdminRedemptionItem item) async {
    final query = item.uid.isNotEmpty
        ? item.uid
        : (item.pubgName ?? item.username ?? '');
    if (query.isEmpty) return;
    _queryCtrl.text = query;
    await _lookup(overrideQuery: query);
    if (!mounted) return;
    final ctx = _userLookupKey.currentContext;
    if (ctx != null && ctx.mounted) {
      await Scrollable.ensureVisible(
        ctx,
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeOutCubic,
      );
    } else if (_listScrollCtrl.hasClients) {
      await _listScrollCtrl.animateTo(
        (_listScrollCtrl.position.maxScrollExtent * 0.55)
            .clamp(0.0, _listScrollCtrl.position.maxScrollExtent),
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeOutCubic,
      );
    }
  }

  Future<void> _batchApproveSafeRedemptions() async {
    final safeIds = _redemptions
        .where((e) => e.isPending && !e.isSuspicious)
        .map((e) => e.id)
        .toList();
    if (safeIds.isEmpty) {
      showSnack(context, '일괄 승인할 정상 대기 건이 없습니다. (의심 계정은 개별 확인 필요)');
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: const Text('정상 건 일괄 승인'),
        content: Text(
          '의심 플래그가 없는 정상 대기 건 ${safeIds.length}건을 한 번에 승인하고 PIN을 발급할까요?\n'
          '(어뷰징 의심 계정은 안전을 위해 자동 제외됩니다.)',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('취소'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('${safeIds.length}건 일괄 승인'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;

    setState(() => _submitting = true);
    try {
      final count = await _service.batchApproveRedemptions(safeIds);
      if (!mounted) return;
      showSnack(context, '$count건 일괄 승인 및 PIN 발급 완료!');
      await _loadRedemptions();
    } on AdminServiceException catch (e) {
      if (mounted) showSnack(context, e.message);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _loadErrorReports() async {
    try {
      final list = await _service.listErrorReports(limit: 8);
      if (!mounted) return;
      setState(() => _errorReports = list);
    } on AdminServiceException {
      // 권한 미설정 시 조용히 스킵
    }
  }

  Future<void> _loadFlaggedUsers() async {
    try {
      final list = await _service.listFlaggedUsers();
      if (!mounted) return;
      setState(() => _flaggedUsers = list);
    } on AdminServiceException {
      // 권한 미설정 시 조용히 스킵
    }
  }

  Future<void> _loadEconomySummary() async {
    setState(() => _loadingEconomy = true);
    try {
      final summary = await _service.getEconomySummary(days: 7);
      if (!mounted) return;
      setState(() => _economy = summary);
    } on AdminServiceException {
      // 권한 미설정 시 유저 조회 안내에서 함께 표시하므로 조용히 스킵
    } finally {
      if (mounted) setState(() => _loadingEconomy = false);
    }
  }

  @override
  void dispose() {
    _listScrollCtrl.dispose();
    _queryCtrl.dispose();
    _deltaCtrl.dispose();
    _pointReasonCtrl.dispose();
    _banReasonCtrl.dispose();
    super.dispose();
  }

  Future<void> _lookup({String? overrideQuery}) async {
    final q = (overrideQuery ?? _queryCtrl.text).trim();
    if (q.isEmpty) {
      showSnack(context, 'UID, PUBG 닉네임, 아이디 또는 전화번호를 입력해주세요.');
      return;
    }
    setState(() {
      _loading = true;
      _errorMessage = null;
      _isPermissionError = false;
    });
    try {
      final res = await _service.lookupUser(q);
      if (!mounted) return;
      setState(() {
        _user = res.found ? res.user : null;
        _ledger = res.found ? res.ledger : const [];
        _errorMessage = res.found ? null : (res.message ?? '일치하는 유저를 찾을 수 없습니다.');
      });
    } on AdminServiceException catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = e.message;
        _isPermissionError = e.code == 'PERMISSION_DENIED' ||
            e.code == 'permission-denied' ||
            e.message.contains('운영자 권한');
      });
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _applyPointAdjustment() async {
    final target = _user;
    if (target == null || _submitting) return;

    final delta = int.tryParse(_deltaCtrl.text.trim());
    final reason = _pointReasonCtrl.text.trim();
    if (delta == null || delta == 0) {
      showSnack(context, '0이 아닌 정수 포인트를 입력해주세요. (예: 500 또는 -200)');
      return;
    }
    if (reason.length < 2) {
      showSnack(context, '조정 사유를 2자 이상 입력해주세요.');
      return;
    }

    final sign = delta > 0 ? '+${fmtNum(delta)}P' : '${fmtNum(delta)}P';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: const Text('포인트 수동 조정 확인'),
        content: Text(
          '대상: ${target.pubgName ?? target.username ?? target.uid}\n'
          '조정 금액: $sign\n'
          '사유: $reason\n\n'
          '원장(ledger)에 감사 로그가 영구 기록됩니다.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('취소'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('적용'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _submitting = true);
    try {
      final newPoints = await _service.adjustPoints(
        targetUid: target.uid,
        delta: delta,
        reason: reason,
      );
      if (!mounted) return;
      _deltaCtrl.clear();
      _pointReasonCtrl.clear();
      showSnack(context, '포인트 조정 완료! 현재 잔액: ${fmtNum(newPoints)}P');
      await _lookup(overrideQuery: target.uid);
    } on AdminServiceException catch (e) {
      if (!mounted) return;
      showSnack(context, e.message);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _toggleBan() async {
    final target = _user;
    if (target == null || _submitting) return;

    final nextBan = !target.isBanned;
    final reason = _banReasonCtrl.text.trim();
    if (nextBan && reason.length < 2) {
      showSnack(context, '제재 사유를 2자 이상 입력해주세요.');
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: Text(nextBan ? '유저 제재 확인' : '유저 제재 해제 확인'),
        content: Text(
          nextBan
              ? '대상(${target.pubgName ?? target.uid})을 제재하시겠습니까?\n'
                  '제재 시 상자 개봉·미션 수령·매치 보상이 즉시 차단됩니다.\n사유: $reason'
              : '대상(${target.pubgName ?? target.uid})의 제재를 해제하시겠습니까?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('취소'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: nextBan ? AppColors.coral : AppColors.teal,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(nextBan ? '제재 실행' : '제재 해제'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _submitting = true);
    try {
      await _service.setUserBan(
        targetUid: target.uid,
        isBanned: nextBan,
        reason: reason,
      );
      if (!mounted) return;
      _banReasonCtrl.clear();
      showSnack(context, nextBan ? '유저 제재가 적용되었습니다.' : '유저 제재가 해제되었습니다.');
      await _lookup(overrideQuery: target.uid);
    } on AdminServiceException catch (e) {
      if (!mounted) return;
      showSnack(context, e.message);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final u = _user;

    return Scaffold(
      appBar: AppBar(
        title: const Text('운영자 어드민 (P1-13)'),
      ),
      body: ListView(
        controller: _listScrollCtrl,
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          // 0. 최근 7일 이코노미·이벤트 지표 대시보드 (P2-07)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Icon(Icons.bar_chart, size: 17, color: AppColors.teal),
                      const SizedBox(width: 6),
                      const Expanded(
                        child: Text(
                          '이코노미 · 이벤트 지표 (최근 7일)',
                          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                        ),
                      ),
                      IconButton(
                        tooltip: '대시보드 새로고침',
                        onPressed: _loadingEconomy
                            ? null
                            : () {
                                _loadEconomySummary();
                                _loadFlaggedUsers();
                                _loadErrorReports();
                                _loadRedemptions();
                              },
                        icon: _loadingEconomy
                            ? const SizedBox(
                                width: 15,
                                height: 15,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.refresh, size: 18),
                      ),
                    ],
                  ),
                  if (_economy == null)
                    Text(
                      '집계 데이터를 불러오는 중이거나 운영자 권한이 필요합니다.',
                      style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
                    )
                  else ...[
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceHigh,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceAround,
                        children: [
                          StatColumn(
                            label: '총 지급액',
                            value: '${fmtNum(_economy!.pointsAwarded)}P',
                          ),
                          StatColumn(
                            label: '추정 광고수익',
                            value: '${fmtNum(_economy!.estimatedAdRevenueKrw)}원',
                          ),
                          StatColumn(
                            label: '지급률',
                            value: '${_economy!.payoutRatioPct}%',
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        TagChip('활성 유저 ${_economy!.activeUsers}명', color: AppColors.blue),
                        TagChip(
                          '유저당 지급 ${_economy!.payoutPerUser.toStringAsFixed(0)}P / 수익 ${_economy!.adRevenuePerUser.toStringAsFixed(0)}원',
                          color: _economy!.payoutRatioPct <= 50
                              ? AppColors.teal
                              : AppColors.coral,
                        ),
                        TagChip(
                          '상자 획득 ${_economy!.boxesEarned} · 개봉 ${_economy!.boxesOpened} · 황금 ${_economy!.goldenBoxesOpened}',
                          color: AppColors.gold,
                        ),
                        TagChip(
                          '팝업 ${_economy!.popupAdsShown} · 보상형 ${_economy!.rewardedAdsCompleted} · 배너 ${_economy!.bannerAdsShown}',
                          color: AppColors.purple,
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),

          // 0-a. 상품권 교환 검수 큐 (P3-05)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Icon(Icons.card_giftcard_rounded,
                          size: 18, color: AppColors.gold),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          '상품권 교환 검수 (대기 $_pendingRedemptionCount건)',
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      if (_redemptionFilter == 'PENDING' &&
                          _redemptions.any((e) => e.isPending && !e.isSuspicious))
                        FilledButton.tonal(
                          onPressed: _submitting ? null : _batchApproveSafeRedemptions,
                          style: FilledButton.styleFrom(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 4),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          child: const Text(
                            '정상 건 일괄 승인',
                            style: TextStyle(
                                fontSize: 12, fontWeight: FontWeight.w800),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final entry in const [
                        ('PENDING', '대기 중'),
                        ('ISSUED', '발급 완료'),
                        ('REJECTED', '반려됨'),
                        ('ALL', '전체'),
                      ])
                        ChoiceChip(
                          label: Text(
                            entry.$1 == 'PENDING'
                                ? '${entry.$2} ($_pendingRedemptionCount)'
                                : entry.$2,
                            style: const TextStyle(fontSize: 12),
                          ),
                          selected: _redemptionFilter == entry.$1,
                          onSelected: _loadingRedemptions
                              ? null
                              : (_) => _loadRedemptions(status: entry.$1),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  if (_loadingRedemptions)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 16),
                      child: Center(
                        child: SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      ),
                    )
                  else if (_redemptions.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: Text(
                        '해당 상태의 교환 신청 내역이 없습니다.',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    )
                  else
                    for (final item in _redemptions) ...[
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Material(
                          color: item.isSuspicious
                              ? AppColors.coral.withValues(alpha: 0.08)
                              : AppColors.surfaceHigh,
                          borderRadius: BorderRadius.circular(12),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(12),
                            onTap: _loading
                                ? null
                                : () => _inspectApplicant(item),
                            child: Container(
                              padding: const EdgeInsets.all(11),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: item.isSuspicious
                                      ? AppColors.coral.withValues(alpha: 0.45)
                                      : AppColors.border,
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          '${item.title} (${fmtNum(item.pricePoints)}P)',
                                          style: const TextStyle(
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                      ),
                                      TagChip(
                                        item.status == 'ISSUED'
                                            ? '발급 완료'
                                            : (item.status == 'REJECTED'
                                                ? '반려·환불'
                                                : '검수 대기'),
                                        color: item.status == 'ISSUED'
                                            ? AppColors.teal
                                            : (item.status == 'REJECTED'
                                                ? AppColors.coral
                                                : AppColors.orange),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          '신청자: ${item.pubgName ?? item.username ?? item.uid}'
                                          '${item.createdAt != null ? " · ${fmtTime(item.createdAt!)}" : ""}',
                                          style: TextStyle(
                                            fontSize: 11.5,
                                            color: AppColors.textSecondary,
                                          ),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        '신청자 조회',
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                          color: AppColors.blue,
                                        ),
                                      ),
                                      Icon(
                                        Icons.chevron_right_rounded,
                                        size: 15,
                                        color: AppColors.blue,
                                      ),
                                    ],
                                  ),
                            if (item.isSuspicious) ...[
                              const SizedBox(height: 5),
                              Wrap(
                                spacing: 6,
                                runSpacing: 4,
                                children: [
                                  TagChip(
                                    item.isFlaggedAbuse || item.abuseScore > 0
                                        ? '의심 계정 (점수 ${item.abuseScore})'
                                        : '본인인증 미완료',
                                    color: AppColors.coral,
                                  ),
                                  for (final fl in item.abuseFlags.take(2))
                                    TagChip(fl, color: AppColors.orange),
                                ],
                              ),
                            ],
                            if (item.pin != null && item.pin!.isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Text(
                                'PIN: ${item.pin}',
                                style: TextStyle(
                                  fontFamily: 'monospace',
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.teal,
                                ),
                              ),
                            ],
                            if (item.rejectReason != null &&
                                item.rejectReason!.isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Text(
                                '반려 사유: ${item.rejectReason}',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: AppColors.coral,
                                ),
                              ),
                            ],
                            if (item.isPending) ...[
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  Expanded(
                                    child: OutlinedButton(
                                      onPressed: _submitting
                                          ? null
                                          : () => _rejectSingleRedemption(item),
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: AppColors.coral,
                                        side: BorderSide(
                                            color: AppColors.coral
                                                .withValues(alpha: 0.6)),
                                        minimumSize: const Size.fromHeight(36),
                                      ),
                                      child: const Text(
                                        '반려 (환불)',
                                        style: TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w800),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: FilledButton(
                                      onPressed: _submitting
                                          ? null
                                          : () => _approveSingleRedemption(item),
                                      style: FilledButton.styleFrom(
                                        minimumSize: const Size.fromHeight(36),
                                      ),
                                      child: const Text(
                                        '승인 (PIN 발급)',
                                        style: TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w800),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),

          // 0-b. 어뷰징 의심 계정 목록 (P2-09)
          if (_flaggedUsers.isNotEmpty) ...[
            AccentCard(
              color: AppColors.orange,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.warning_amber_rounded,
                          size: 17, color: AppColors.orange),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          '어뷰징 의심 계정 (${_flaggedUsers.length}명)',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: AppColors.orange,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  for (final f in _flaggedUsers) ...[
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        '${f.pubgName ?? f.username ?? f.uid} (위험도 ${f.abuseScore})',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      subtitle: Text(
                        f.abuseFlags.join(' · '),
                        style: TextStyle(
                          fontSize: 11,
                          color: AppColors.textSecondary,
                        ),
                      ),
                      trailing: const Icon(Icons.chevron_right, size: 18),
                      onTap: () {
                        _queryCtrl.text = f.uid;
                        _lookup(overrideQuery: f.uid);
                      },
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],

          // 0-c. 최근 오류 / 크래시 알림 로그 (P2-08)
          if (_errorReports.isNotEmpty) ...[
            AccentCard(
              color: AppColors.coral,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.bug_report_outlined,
                          size: 17, color: AppColors.coral),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          '최근 오류 · 크래시 알림 (${_errorReports.length}건)',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: AppColors.coral,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  for (final err in _errorReports.take(5)) ...[
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          TagChip(
                            err.fatal ? 'FATAL' : 'WARN',
                            color: err.fatal ? AppColors.coral : AppColors.orange,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  err.message,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                Text(
                                  '${err.platform}${err.createdAt != null ? " · ${fmtTime(err.createdAt!)}" : ""}',
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],

          // 1. 유저 검색 카드
          Card(
            key: _userLookupKey,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    '유저 조회',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Firebase UID, PUBG 닉네임, 아이디 또는 전화번호로 조회할 수 있습니다.',
                    style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _queryCtrl,
                          textInputAction: TextInputAction.search,
                          onSubmitted: (_) => _lookup(),
                          decoration: const InputDecoration(
                            hintText: '예: TGLTN 또는 UID',
                            prefixIcon: Icon(Icons.search, size: 18),
                            isDense: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton(
                        onPressed: _loading ? null : () => _lookup(),
                        child: _loading
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Text('조회'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),

          if (_errorMessage != null) ...[
            const SizedBox(height: 12),
            AccentCard(
              color: _isPermissionError ? AppColors.orange : AppColors.coral,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        _isPermissionError ? Icons.admin_panel_settings : Icons.error_outline,
                        color: _isPermissionError ? AppColors.orange : AppColors.coral,
                        size: 18,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _errorMessage!,
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                        ),
                      ),
                    ],
                  ),
                  if (_isPermissionError) ...[
                    const SizedBox(height: 6),
                    Text(
                      'Firebase 콘솔 → Firestore → users/{본인UID} 문서에 role: "admin" 필드를 추가하면 즉시 활성화됩니다.',
                      style: TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
                    ),
                  ],
                ],
              ),
            ),
          ],

          if (u != null) ...[
            const SizedBox(height: 14),
            // 2. 유저 요약 정보 카드
            AccentCard(
              color: u.isBanned ? AppColors.coral : AppColors.teal,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              u.pubgName ?? u.username ?? u.uid,
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'UID: ${u.uid}',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      TagChip(
                        u.isBanned ? '제재됨' : '정상',
                        color: u.isBanned ? AppColors.coral : AppColors.teal,
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      TagChip(
                        u.pubgPlatform == 'kakao' ? 'Kakao' : 'Steam',
                        color: u.pubgPlatform == 'kakao' ? AppColors.gold : AppColors.blue,
                      ),
                      TagChip(
                        u.ownershipVerified ? '본인인증 완료' : '미인증',
                        color: u.ownershipVerified ? AppColors.teal : AppColors.orange,
                      ),
                      if (u.role == 'admin')
                        TagChip('ADMIN', color: AppColors.purple),
                      if (u.isFlaggedAbuse)
                        TagChip('어뷰징 의심 (${u.abuseScore}점)', color: AppColors.orange),
                    ],
                  ),
                  if (u.isFlaggedAbuse && u.abuseFlags.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 5,
                      runSpacing: 5,
                      children: [
                        for (final flag in u.abuseFlags)
                          TagChip(flag, color: AppColors.coral),
                      ],
                    ),
                  ],
                  if (u.isBanned && u.banReason != null) ...[
                    const SizedBox(height: 10),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppColors.coral.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        '제재 사유: ${u.banReason}',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppColors.coral,
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceHigh,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: [
                        StatColumn(label: '보유 포인트', value: '${fmtNum(u.currentPoints)}P'),
                        StatColumn(label: '보급상자', value: '${u.currentBoxes}개'),
                        StatColumn(label: '비밀의 방 열쇠', value: '${u.currentGoldenBoxes}개'),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  // 유저별 추정 광고 수익 · 누적 지급액 · 순수익 요약
                  Container(
                    padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                    decoration: BoxDecoration(
                      color: (u.netMarginKrw >= 0
                              ? AppColors.teal
                              : AppColors.coral)
                          .withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: (u.netMarginKrw >= 0
                                ? AppColors.teal
                                : AppColors.coral)
                            .withValues(alpha: 0.35),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.savings_outlined,
                              size: 15,
                              color: u.netMarginKrw >= 0
                                  ? AppColors.teal
                                  : AppColors.coral,
                            ),
                            const SizedBox(width: 5),
                            const Text(
                              '이 유저 추정 수익 현황',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const Spacer(),
                            Text(
                              u.netMarginKrw >= 0 ? '흑자 유저' : '적자 주의',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: u.netMarginKrw >= 0
                                    ? AppColors.teal
                                    : AppColors.coral,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceAround,
                          children: [
                            StatColumn(
                              label: '추정 광고수익',
                              value: '${fmtNum(u.estimatedAdRevenueKrw)}원',
                            ),
                            StatColumn(
                              label: '누적 지급액',
                              value: '${fmtNum(u.totalPointsAwarded)}P',
                            ),
                            Column(
                              children: [
                                Text(
                                  '추정 순수익',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${u.netMarginKrw >= 0 ? "+" : ""}${fmtNum(u.netMarginKrw)}원',
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w900,
                                    color: u.netMarginKrw >= 0
                                        ? AppColors.teal
                                        : AppColors.coral,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          '전면 광고 ${u.popupAdsShown}회 · 보상형 광고 ${u.rewardedAdsCompleted}회 · 배너 ${u.bannerAdsShown}회',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 11,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 14),
            // 3. 포인트 수동 조정 카드
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      '포인트 수동 조정',
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final preset in const [100, 500, 1000, -100, -500])
                          ActionChip(
                            label: Text(preset > 0 ? '+${preset}P' : '${preset}P'),
                            onPressed: () => _deltaCtrl.text = '$preset',
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _deltaCtrl,
                      keyboardType: const TextInputType.numberWithOptions(signed: true),
                      decoration: const InputDecoration(
                        labelText: '조정 포인트 (예: 500 또는 -200)',
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _pointReasonCtrl,
                      decoration: const InputDecoration(
                        labelText: '조정 사유 (필수, 원장 기록)',
                        hintText: '예: CS 보상 지급 / 오지급 회수',
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: 10),
                    FilledButton.icon(
                      onPressed: _submitting ? null : _applyPointAdjustment,
                      icon: const Icon(Icons.tune, size: 16),
                      label: const Text('포인트 조정 적용'),
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 14),
            // 4. 유저 제재 / 해제 카드
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      '계정 제재 관리',
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '제재된 계정은 서버에서 상자 개봉, 미션 수령, 매치 보상이 차단됩니다.',
                      style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _banReasonCtrl,
                      decoration: InputDecoration(
                        labelText: u.isBanned ? '해제 메모 (선택)' : '제재 사유 (필수)',
                        hintText: u.isBanned ? '예: 소명 확인 완료' : '예: 어뷰징 반복 감지',
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: 10),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: u.isBanned ? AppColors.teal : AppColors.coral,
                      ),
                      onPressed: _submitting ? null : _toggleBan,
                      icon: Icon(u.isBanned ? Icons.lock_open : Icons.block, size: 16),
                      label: Text(u.isBanned ? '제재 해제' : '계정 제재 적용'),
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 14),
            // 5. 최근 원장 이력
            const SectionTitle('최근 원장 / 감사 이력 (최대 10건)'),
            if (_ledger.isEmpty)
              Card(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: Text(
                    '기록된 원장 이력이 없습니다.',
                    style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
                  ),
                ),
              )
            else
              Card(
                child: Column(
                  children: [
                    for (var i = 0; i < _ledger.length; i++) ...[
                      if (i > 0)
                        Divider(height: 1, indent: 14, endIndent: 14, color: AppColors.border),
                      ListTile(
                        dense: true,
                        title: Text(
                          _ledger[i].description.isNotEmpty
                              ? _ledger[i].description
                              : _ledger[i].type,
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                        ),
                        subtitle: Text(
                          '${_ledger[i].type} · 잔액 ${fmtNum(_ledger[i].balanceAfter)}P'
                          '${_ledger[i].createdAt != null ? " · ${fmtTime(_ledger[i].createdAt!)}" : ""}',
                          style: TextStyle(fontSize: 11, color: AppColors.textSecondary),
                        ),
                        trailing: Text(
                          _ledger[i].amount == 0
                              ? '0P'
                              : (_ledger[i].amount > 0
                                  ? '+${fmtNum(_ledger[i].amount)}P'
                                  : '${fmtNum(_ledger[i].amount)}P'),
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w900,
                            color: _ledger[i].amount > 0
                                ? AppColors.teal
                                : (_ledger[i].amount < 0
                                    ? AppColors.coral
                                    : AppColors.textSecondary),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }
}
