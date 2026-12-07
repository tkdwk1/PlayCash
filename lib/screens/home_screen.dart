import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../config/economy.dart';
import '../services/patch_notes_service.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import '../utils/reset_cycle.dart';
import '../widgets/ad_banner_bar.dart';
import '../widgets/common.dart';
import '../widgets/reward_dialogs.dart';
import '../widgets/supply_crate_icon.dart';
import 'main_shell.dart';
import 'missions_screen.dart';
import 'patch_notes_screen.dart';
import 'point_history_screen.dart';
import 'roulette_screen.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  /// 미션 탭 [홈에서 상자 열기] 등에서 홈의 '내 상자' 섹션으로 정확히 스크롤하기 위한 키
  static final GlobalKey boxSectionKey = GlobalKey();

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
        padding: const EdgeInsets.only(bottom: 28),
        children: [
          const _ChadeokPlaytimeHero(),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (!s.ownershipVerified) ...[
                  const _CasualVerificationCard(),
                  const SizedBox(height: 12),
                ],
                const _PubgOxQuizCard(),
                const SizedBox(height: 16),
                const _PubgPatchNotesSection(),
                const SizedBox(height: 14),
                const AdBannerBar(placement: 'home_inline', inline: true),
                const SizedBox(height: 14),
                const _GameSessionCard(),
                SectionTitle('내 상자', key: boxSectionKey),
                const _BoxInventory(),
                const SectionTitle('미션'),
                const _MissionShortcutCard(),
                const SectionTitle('일일 출석 룰렛 & 특별 룰렛'),
                const _AttendanceCard(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// "차덕" 스타일 통합 히어로 + 3단 가로 드래그 플레이시간 게이지 (중복 제거)
class _ChadeokPlaytimeHero extends StatefulWidget {
  const _ChadeokPlaytimeHero();

  @override
  State<_ChadeokPlaytimeHero> createState() => _ChadeokPlaytimeHeroState();
}

class _ChadeokPlaytimeHeroState extends State<_ChadeokPlaytimeHero> {
  final ScrollController _scrollCtrl = ScrollController();
  bool _didInitialScroll = false;
  int _lastPlayMinutes = 0;

  static const double _stepWidth = 96.0;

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
      targetStep =
          (s.unlockedPlayRewardSteps + 1).clamp(1, s.totalPlayRewardSteps);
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
    Theme.of(context);
    final s = AppScope.of(context);
    if (_lastPlayMinutes > 0 &&
        s.todayPlayMinutes == 0 &&
        s.claimedPlaySteps.isEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _scrollCtrl.hasClients && _scrollCtrl.offset > 0) {
          _scrollCtrl.jumpTo(0);
        }
      });
    }
    _lastPlayMinutes = s.todayPlayMinutes;
    final isDark = AppColors.isDark;
    final totalSteps = s.totalPlayRewardSteps;
    final stepMin = Economy.runtimeMinutesPerBox;
    final capMin = s.effectiveDailyPlayMinutesCap;
    final claimable = s.claimablePlayRewardCount;
    final canExpand = s.canExpandDailyPlayMinutes;
    final itemCount = totalSteps + (canExpand ? 1 : 0);
    final trackWidth = max(320.0, itemCount * _stepWidth);
    final remainToNext = stepMin - (s.todayPlayMinutes % stepMin);

    // 채워진 게이지 폭 계산: 5분 달성 시 5분 마커 점을 지나도록 자연스럽게 보간
    final double filledWidth;
    if (s.cappedTodayPlayMinutes <= 0) {
      filledWidth = 0;
    } else {
      final exactSteps = s.cappedTodayPlayMinutes / stepMin;
      filledWidth = ((exactSteps - 0.5) * _stepWidth + 18.0)
          .clamp(22.0, totalSteps * _stepWidth);
    }

    final skyTop = isDark ? const Color(0xFF1A2246) : const Color(0xFFD9EEF9);
    final skyMid = isDark ? const Color(0xFF171B36) : const Color(0xFFEDF6FC);
    final skyBottom = AppColors.surface;
    final accentPurple =
        isDark ? const Color(0xFF8C6DFF) : const Color(0xFF7B5CFA);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. 상단 파스텔 하늘 히어로 영역 (포인트·상자 필 + 오늘 플레이시간 + 말풍선)
        Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [skyTop, skyMid, skyBottom],
              stops: const [0.0, 0.72, 1.0],
            ),
          ),
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 상단 요약 필 바 (포인트 · 보급상자 · 비밀의 방 열쇠)
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  _HeroTopPill(
                    leading: const PointCoinIcon(size: 19),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const PointHistoryScreen(),
                      ),
                    ),
                    child: TweenAnimationBuilder<int>(
                      tween: IntTween(begin: 0, end: s.points),
                      duration: const Duration(milliseconds: 500),
                      builder: (_, v, __) => Text(
                        fmtNum(v),
                        style: TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 14,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                  ),
                  _HeroTopPill(
                    leading: const SupplyCrateIcon(size: 19),
                    onTap: s.normalBoxes > 0
                        ? () => showBoxOpenPopup(context, golden: false)
                        : null,
                    child: Text(
                      '${s.normalBoxes}',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 13.5,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                  _HeroTopPill(
                    leading: Icon(
                      Icons.vpn_key_rounded,
                      size: 17,
                      color: AppColors.gold,
                    ),
                    onTap: s.goldenBoxes > 0
                        ? () => showBoxOpenPopup(context, golden: true)
                        : null,
                    child: Text(
                      '${s.goldenBoxes}',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 13.5,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),

              // 오늘 플레이시간(좌) + 도착 보상 말풍선/아이콘(우)
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () =>
                          MainShell.switchTo(context, MainShell.matchesTab),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '오늘 플레이시간',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: AppColors.textSecondary,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                Text(
                                  '${s.todayPlayMinutes}분',
                                  style: TextStyle(
                                    fontSize: 34,
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: -0.8,
                                    color: AppColors.textPrimary,
                                  ),
                                ),
                                const SizedBox(width: 2),
                                Icon(
                                  Icons.chevron_right_rounded,
                                  size: 28,
                                  color: AppColors.textPrimary,
                                ),
                              ],
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '일일 최대 $capMin분 · $stepMin분마다 즉시 포인트',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  // 우측 말풍선 + 보상 원형 배지
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 11,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.surface,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppColors.border),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black
                                  .withValues(alpha: isDark ? 0.25 : 0.06),
                              blurRadius: 8,
                              offset: const Offset(0, 3),
                            ),
                          ],
                        ),
                        child: Text(
                          claimable > 0
                              ? '보상 $claimable개가\n도착했어요!'
                              : (s.todayPlayMinutes >= capMin
                                  ? '오늘 보상\n모두 달성!'
                                  : '다음 보상까지\n$remainToNext분 남았어요!'),
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 11,
                            height: 1.3,
                            fontWeight: FontWeight.w800,
                            color: claimable > 0
                                ? accentPurple
                                : AppColors.textPrimary,
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Container(
                        width: 52,
                        height: 52,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: claimable > 0
                                ? [accentPurple, AppColors.blue]
                                : [
                                    AppColors.surfaceHigh,
                                    AppColors.surfaceHigh,
                                  ],
                          ),
                          border: Border.all(
                            color: AppColors.surface,
                            width: 3,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: (claimable > 0
                                      ? accentPurple
                                      : Colors.black)
                                  .withValues(alpha: claimable > 0 ? 0.35 : 0.08),
                              blurRadius: 10,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: Icon(
                          claimable > 0
                              ? Icons.card_giftcard_rounded
                              : Icons.sports_esports_rounded,
                          color: claimable > 0
                              ? Colors.white
                              : AppColors.textSecondary,
                          size: 26,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),

        // 2. 차덕 스타일 3단 가로 스크롤 게이지 영역 (상단 라벨 / 중간 게이지 바 / 하단 받기 버튼)
        Container(
          color: AppColors.surface,
          padding: const EdgeInsets.only(top: 14, bottom: 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SingleChildScrollView(
                controller: _scrollCtrl,
                scrollDirection: Axis.horizontal,
                physics: const BouncingScrollPhysics(),
                child: SizedBox(
                  width: trackWidth,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Tier 1: 상단 시간 라벨 (5분 · 10분 · 15분 ...)
                      Row(
                        children: [
                          for (var step = 1; step <= totalSteps; step++)
                            SizedBox(
                              width: _stepWidth,
                              child: Center(
                                child: Text(
                                  '${step * stepMin}분',
                                  style: TextStyle(
                                    fontSize: 14.5,
                                    fontWeight: s.isPlayStepUnlocked(step)
                                        ? FontWeight.w800
                                        : FontWeight.w600,
                                    color: s.isPlayStepUnlocked(step)
                                        ? AppColors.textPrimary
                                        : AppColors.textSecondary
                                            .withValues(alpha: 0.65),
                                  ),
                                ),
                              ),
                            ),
                          if (canExpand)
                            SizedBox(
                              width: _stepWidth,
                              child: Center(
                                child: Text(
                                  '+${Economy.dailyExtraPlayMinutesBonus}분',
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w800,
                                    color: accentPurple,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 12),

                      // Tier 2: 중간 연속 게이지 바 + 각 구간 중앙 흰색 점 마커
                      SizedBox(
                        height: 12,
                        width: trackWidth,
                        child: Stack(
                          alignment: Alignment.centerLeft,
                          children: [
                            // 배경 풀폭 바
                            Container(
                              height: 10,
                              width: trackWidth,
                              decoration: BoxDecoration(
                                color: AppColors.surfaceHigh,
                              ),
                            ),
                            // 채워진 보라 게이지 바
                            if (filledWidth > 0)
                              Container(
                                height: 10,
                                width: filledWidth,
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    colors: [
                                      accentPurple,
                                      AppColors.blue,
                                    ],
                                  ),
                                  borderRadius: const BorderRadius.horizontal(
                                    right: Radius.circular(6),
                                  ),
                                ),
                              ),
                            // 마일스톤 중앙 흰색 점
                            Row(
                              children: [
                                for (var i = 0; i < itemCount; i++)
                                  SizedBox(
                                    width: _stepWidth,
                                    child: Center(
                                      child: Container(
                                        width: 5,
                                        height: 5,
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          color: Colors.white
                                              .withValues(alpha: 0.92),
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),

                      // Tier 3: 하단 액션 버튼 (완료 체크 원 / 활성 받기 / 비활성 받기)
                      Row(
                        children: [
                          for (var step = 1; step <= totalSteps; step++)
                            _ChadeokStepAction(
                              width: _stepWidth,
                              unlocked: s.isPlayStepUnlocked(step),
                              claimed: s.isPlayStepClaimed(step),
                              accentColor: accentPurple,
                              onTap: s.canClaimPlayStep(step)
                                  ? () => showPlaytimeRewardDialog(context, step)
                                  : null,
                            ),
                          if (canExpand)
                            SizedBox(
                              width: _stepWidth,
                              child: Center(
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(10),
                                  onTap: () => showExpandDailyPlaytimeDialog(
                                    context,
                                    fromCapReached:
                                        s.todayPlayMinutes >= capMin,
                                  ),
                                  child: Container(
                                    width: 78,
                                    height: 36,
                                    decoration: BoxDecoration(
                                      color:
                                          accentPurple.withValues(alpha: 0.14),
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(
                                        color: accentPurple
                                            .withValues(alpha: 0.4),
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        Icon(
                                          Icons.play_circle_fill_rounded,
                                          size: 15,
                                          color: accentPurple,
                                        ),
                                        const SizedBox(width: 4),
                                        Text(
                                          '늘리기',
                                          style: TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w800,
                                            color: accentPurple,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),

              // 2-b. 2개 이상 쌓였거나 45초 전면 쿨다운 중일 때: 영상 1회로 최대 5개 한 번에 받기
              if (claimable >= 2 || (s.isFreeClaimOnCooldown && claimable >= 1))
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                  child: SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.gold,
                        foregroundColor: Colors.black,
                        minimumSize: const Size.fromHeight(44),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: () => showBatchPlaytimeRewardDialog(context),
                      icon: const Icon(Icons.play_circle_fill_rounded, size: 19),
                      label: Text(
                        s.isFreeClaimOnCooldown
                            ? '대기 없이 영상 1회로 ${s.nextBatchPlayStepCount}개 한 번에 받기'
                            : '영상 1회 보고 플레이 보상 ${s.nextBatchPlayStepCount}개 한 번에 받기',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                  ),
                ),

              // 3. 차덕 하단 연보라 배너 스타일: 광고 보고 플레이시간 +25분 늘리기
              if (canExpand) ...[
                const SizedBox(height: 16),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: accentPurple.withValues(alpha: isDark ? 0.16 : 0.1),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          '현재 한도($capMin분)보다 더 오래 플레이하시나요?\n짧은 광고로 +${Economy.dailyExtraPlayMinutesBonus}분씩 최대 ${Economy.dailyExtraPlayMinutesMaxCount}회(총 ${Economy.runtimeDailyPlayMinutesCap + Economy.dailyExtraPlayMinutesMaxTotal}분)까지 늘릴 수 있어요!',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 12.5,
                            height: 1.45,
                            fontWeight: FontWeight.w600,
                            color: isDark
                                ? AppColors.textPrimary
                                : const Color(0xFF4A35A8),
                          ),
                        ),
                        const SizedBox(height: 10),
                        Material(
                          color: AppColors.surface,
                          borderRadius: BorderRadius.circular(10),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(10),
                            onTap: () => showExpandDailyPlaytimeDialog(
                              context,
                              fromCapReached: s.todayPlayMinutes >= capMin,
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  const PointCoinIcon(size: 19),
                                  const SizedBox(width: 7),
                                  Text(
                                    '광고 보고 플레이시간 +${Economy.dailyExtraPlayMinutesBonus}분 늘리기 (${s.dailyExtraPlayExpandUsed}/${Economy.dailyExtraPlayMinutesMaxCount})',
                                    style: TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w800,
                                      color: accentPurple,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        Divider(height: 1, color: AppColors.border),
      ],
    );
  }
}

class _HeroTopPill extends StatelessWidget {
  const _HeroTopPill({
    required this.leading,
    required this.child,
    this.onTap,
  });

  final Widget leading;
  final Widget child;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = AppColors.isDark;
    return Material(
      color: isDark
          ? AppColors.surface.withValues(alpha: 0.88)
          : Colors.white.withValues(alpha: 0.94),
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: isDark
                  ? AppColors.border
                  : AppColors.border.withValues(alpha: 0.7),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              leading,
              const SizedBox(width: 6),
              child,
            ],
          ),
        ),
      ),
    );
  }
}

class _ChadeokStepAction extends StatelessWidget {
  const _ChadeokStepAction({
    required this.width,
    required this.unlocked,
    required this.claimed,
    required this.accentColor,
    this.onTap,
  });

  final double width;
  final bool unlocked;
  final bool claimed;
  final Color accentColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final canClaim = unlocked && !claimed;

    if (claimed) {
      return SizedBox(
        width: width,
        height: 38,
        child: Center(
          child: Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: accentColor.withValues(alpha: 0.14),
              border: Border.all(
                color: accentColor.withValues(alpha: 0.35),
                width: 1.2,
              ),
            ),
            child: Icon(
              Icons.check_rounded,
              size: 18,
              color: accentColor,
            ),
          ),
        ),
      );
    }

    return SizedBox(
      width: width,
      height: 38,
      child: Center(
        child: Material(
          color: canClaim ? accentColor : AppColors.surfaceHigh,
          borderRadius: BorderRadius.circular(10),
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: onTap,
            child: SizedBox(
              width: 76,
              height: 36,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  PointCoinIcon(size: 17, muted: !canClaim),
                  const SizedBox(width: 5),
                  Text(
                    '받기',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: canClaim
                          ? Colors.white
                          : AppColors.textSecondary.withValues(alpha: 0.78),
                    ),
                  ),
                ],
              ),
            ),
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
            style: TextStyle(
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
            style: TextStyle(fontSize: 12.5, height: 1.45, color: AppColors.textSecondary),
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
      return Icon(Icons.circle, size: 10, color: AppColors.textSecondary);
    }
    return FadeTransition(
      opacity: Tween<double>(begin: 0.3, end: 1).animate(_c),
      child: Icon(Icons.circle, size: 10, color: AppColors.teal),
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
                customIcon: SupplyCrateIcon(size: 48, enabled: s.normalBoxes > 0),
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
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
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

  /// 보상형 광고 1회로 최대 5개 대기 없이 일괄 개봉
  Future<void> _openBatch() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await showBatchBoxOpenDialog(context);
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
        side: BorderSide(color: AppColors.border, width: 1.2),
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
                      icon: Icon(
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
                              child: golden
                                  ? Icon(icon, size: 46, color: color)
                                  : const SupplyCrateIcon(size: 64),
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
                          onPressed: expiries.isEmpty ||
                                  _busy ||
                                  (!golden && s.isFreeClaimOnCooldown)
                              ? null
                              : () => _open(expiries.first),
                          icon: Icon(
                            golden
                                ? Icons.play_circle_fill_rounded
                                : (s.isFreeClaimOnCooldown
                                    ? Icons.hourglass_top_rounded
                                    : Icons.lock_open_rounded),
                            size: 20,
                          ),
                          label: Text(
                            expiries.isEmpty
                                ? (golden ? '보유한 비밀의 방 열쇠가 없어요' : '보유한 보급상자가 없어요')
                                : (golden
                                    ? '광고 보고 비밀의 방 열기'
                                    : (s.isFreeClaimOnCooldown
                                        ? '다음 무료 개봉까지 ${s.freeClaimCooldownSeconds}초'
                                        : '보급상자 1개 개봉하기')),
                            style: const TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                      if (!golden &&
                          expiries.isNotEmpty &&
                          (expiries.length >= 2 || s.isFreeClaimOnCooldown)) ...[
                        const SizedBox(height: 10),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton.icon(
                            style: FilledButton.styleFrom(
                              backgroundColor: AppColors.gold,
                              foregroundColor: Colors.black,
                              minimumSize: const Size.fromHeight(48),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                            onPressed: _busy ? null : _openBatch,
                            icon: const Icon(
                              Icons.play_circle_fill_rounded,
                              size: 20,
                            ),
                            label: Text(
                              '영상 1회 보고 대기 없이 ${s.nextBatchBoxCount}개 한 번에 열기',
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                        ),
                      ],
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
                  Expanded(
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
                  style: TextStyle(color: AppColors.textSecondary),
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
                              child: golden
                                  ? Icon(icon, color: accent, size: 20)
                                  : const SupplyCrateIcon(size: 28),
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
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: AppColors.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (soon) ...[
                              const SizedBox(width: 8),
                              TagChip('곧 소멸', color: AppColors.orange),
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
    this.customIcon,
  });

  final String label;
  final int count;
  final Color color;
  final IconData icon;
  final String hint;
  final VoidCallback? onOpen;
  final Widget? customIcon;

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
                child: customIcon ??
                    Icon(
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
                style: TextStyle(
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
            '오늘 받은 미션 보급상자 ${s.todayMissionBoxesEarned}개 (플레이시간 보상과 별도 지급)',
            style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
          ),
          const SizedBox(height: 4),
          Text(
            '주간 미션 완료 ${s.weeklyMissions.where((m) => m.isCompleted).length} / ${s.weeklyMissions.length} · ${ResetCycle.weeklyLabel} 초기화',
            style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: hasReward ? AppColors.teal : AppColors.blue,
                foregroundColor: hasReward
                    ? (AppColors.isDark ? Colors.black : Colors.white)
                    : Colors.white,
              ),
              onPressed: () => openMissions(context),
              icon: hasReward
                  ? const SupplyCrateIcon(size: 20)
                  : const Icon(Icons.assignment),
              label: Text(
                hasReward
                    ? '미션 보상 받기 (+${s.claimableMissionBoxes}개)'
                    : '미션 보러 가기',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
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
              Icon(Icons.casino, color: AppColors.purple),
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
                      style: TextStyle(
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
                        style: TextStyle(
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

/// 홈 화면 배틀그라운드 OX 퀴즈 카드 (차덕 스타일 + 라이트/다크 모드 최적화)
/// - 하루 기본 1회 + 광고 보고 최대 1회 추가 (매일 오전 6시 KST 초기화)
/// - 정답 시 플레이시간 5분 보상과 동일 조건(1~4P + 열쇠 10% + 광고 확률), 오답 시 1P 위로 보상
class _PubgOxQuizCard extends StatefulWidget {
  const _PubgOxQuizCard();

  @override
  State<_PubgOxQuizCard> createState() => _PubgOxQuizCardState();
}

class _PubgOxQuizCardState extends State<_PubgOxQuizCard> {
  bool _submitting = false;

  Future<void> _onAnswer(bool selected) async {
    if (_submitting) return;
    final s = AppScope.read(context);
    if (!s.canAnswerDailyQuiz) return;

    setState(() => _submitting = true);
    try {
      final result = await s.submitDailyQuizAsync(selected);
      if (result != null && mounted) {
        await showQuizRewardDialog(context, result);
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _onUnlockExtraWithAd() async {
    if (_submitting) return;
    final s = AppScope.read(context);
    if (!s.canUnlockExtraQuizWithAd) return;

    final watched = await showRewardedAd(
      context,
      seconds: Economy.quizExtraAdSeconds,
      title: '배그 OX 퀴즈 추가 도전',
      placement: 'quiz_extra',
    );
    if (!watched || !mounted) return;
    await s.unlockExtraQuizWithAdAsync();
  }

  @override
  Widget build(BuildContext context) {
    Theme.of(context);
    final s = AppScope.of(context);
    final isDark = AppColors.isDark;
    final quiz = s.getActiveQuiz();
    final canAnswer = s.canAnswerDailyQuiz;
    final canUnlockAd = s.canUnlockExtraQuizWithAd;
    final lastRes = s.lastQuizResult;
    final played = s.effectiveDailyQuizPlayed;
    final totalLimit = s.dailyQuizTotalLimit;

    final accentPurple =
        isDark ? const Color(0xFF9F85FF) : const Color(0xFF6A48F5);
    final panelBg =
        isDark ? const Color(0xFF1E1B36) : const Color(0xFFF3EEFF);
    final panelBorder =
        isDark ? const Color(0xFF342E5C) : const Color(0xFFE3D8FF);
    final oColor = isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7);
    final xColor = isDark ? const Color(0xFFF87171) : const Color(0xFFDC2626);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 섹션 헤더 (차덕 스타일)
        Row(
          children: [
            Text(
              '배틀그라운드 OX 퀴즈',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: accentPurple.withValues(alpha: isDark ? 0.2 : 0.12),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                canAnswer ? quiz.category : (lastRes?.question.category ?? '완료'),
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: accentPurple,
                ),
              ),
            ),
            const Spacer(),
            Text(
              '오늘 $played/$totalLimit',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),

        // 퀴즈 메인 패널
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: panelBg,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: panelBorder),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (canAnswer) ...[
                Text(
                  'Q. ${quiz.question}',
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    height: 1.5,
                    color: isDark
                        ? const Color(0xFFEDE9FE)
                        : const Color(0xFF3B2485),
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: 48,
                        child: ElevatedButton(
                          onPressed: _submitting ? null : () => _onAnswer(true),
                          style: ElevatedButton.styleFrom(
                            backgroundColor:
                                isDark ? AppColors.surface : Colors.white,
                            foregroundColor: oColor,
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                              side: BorderSide(
                                color: oColor.withValues(alpha: 0.45),
                                width: 1.4,
                              ),
                            ),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.circle_outlined,
                                  size: 20, color: oColor),
                              const SizedBox(width: 6),
                              Text(
                                '맞다 (O)',
                                style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 14,
                                  color: oColor,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: SizedBox(
                        height: 48,
                        child: ElevatedButton(
                          onPressed:
                              _submitting ? null : () => _onAnswer(false),
                          style: ElevatedButton.styleFrom(
                            backgroundColor:
                                isDark ? AppColors.surface : Colors.white,
                            foregroundColor: xColor,
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                              side: BorderSide(
                                color: xColor.withValues(alpha: 0.45),
                                width: 1.4,
                              ),
                            ),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.close_rounded,
                                  size: 22, color: xColor),
                              const SizedBox(width: 6),
                              Text(
                                '아니다 (X)',
                                style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 14,
                                  color: xColor,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const PointCoinIcon(size: 14),
                    const SizedBox(width: 5),
                    Flexible(
                      child: Text(
                        '정답 시 ${Economy.runtimeNormalBoxMin}~${Economy.runtimeNormalBoxMax}P + 열쇠 확률 · 오답 시에도 ${Economy.quizWrongConsolationPoints}P 지급',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textSecondary,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ] else ...[
                // 풀이 완료 상태 (방금 푼 문제 해설 표시 + 광고 추가 도전 버튼 또는 완료 안내)
                if (lastRes != null) ...[
                  Row(
                    children: [
                      Icon(
                        lastRes.isCorrect
                            ? Icons.check_circle_rounded
                            : Icons.info_rounded,
                        size: 18,
                        color: lastRes.isCorrect
                            ? AppColors.teal
                            : AppColors.orange,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          lastRes.isCorrect
                              ? '정답입니다! (+${lastRes.points}P${lastRes.goldenDropped ? ' · 열쇠 획득!' : ''})'
                              : '정답은 ${lastRes.question.answer ? 'O' : 'X'}! (참여 보상 +${lastRes.points}P)',
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    lastRes.question.explanation,
                    style: TextStyle(
                      fontSize: 12.5,
                      height: 1.45,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ] else ...[
                  Text(
                    canUnlockAd
                        ? '오늘의 기본 배그 OX 퀴즈를 완료했어요!'
                        : '오늘 배그 OX 퀴즈를 모두 완료했어요!',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: isDark
                          ? const Color(0xFFEDE9FE)
                          : const Color(0xFF3B2485),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    canUnlockAd
                        ? '짧은 광고를 시청하면 하루 최대 1문제 더 풀고 보상을 받을 수 있어요.'
                        : '내일 오전 6시에 새로운 랜덤 배그 퀴즈가 열립니다.',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
                if (canUnlockAd) ...[
                  const SizedBox(height: 14),
                  SizedBox(
                    height: 46,
                    child: ElevatedButton(
                      onPressed: _onUnlockExtraWithAd,
                      style: ElevatedButton.styleFrom(
                        backgroundColor:
                            isDark ? AppColors.surface : Colors.white,
                        foregroundColor: AppColors.textPrimary,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                          side: BorderSide(color: panelBorder),
                        ),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const PointCoinIcon(size: 18),
                          const SizedBox(width: 8),
                          Text(
                            '광고 보고 한 문제 더 풀기',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              color: AppColors.textPrimary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ] else ...[
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Icon(
                        Icons.schedule_rounded,
                        size: 15,
                        color: AppColors.textSecondary,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        '내일 오전 6시 새 문제 오픈 (${ResetCycle.formatRemaining(s.timeUntilDailyReset)} 남음)',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// 홈 화면 최신 PUBG 공식 패치노트 섹션 (OX 퀴즈 바로 아래 배치)
/// - Cloud Functions(`syncPubgPatchNotesWorker`, 6시간 주기) 자동 수집 결과를 캐시 표시
class _PubgPatchNotesSection extends StatefulWidget {
  const _PubgPatchNotesSection();

  @override
  State<_PubgPatchNotesSection> createState() => _PubgPatchNotesSectionState();
}

class _PubgPatchNotesSectionState extends State<_PubgPatchNotesSection> {
  List<PubgPatchNote> _notes = const [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final cached = await PatchNotesService.loadCached();
    if (mounted && cached.isNotEmpty) {
      setState(() {
        _notes = cached;
        _loading = false;
      });
    }
    final fresh = await PatchNotesService.fetchLatest();
    if (mounted) {
      setState(() {
        if (fresh.isNotEmpty) _notes = fresh;
        _loading = false;
      });
    }
  }

  void _openAll() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PatchNotesListScreen(initialNotes: _notes),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    Theme.of(context);
    final preview = _notes.take(2).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Text(
              '배그 최신 패치노트',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: AppColors.textPrimary,
              ),
            ),
            const Spacer(),
            InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: _openAll,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '전체보기',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    Icon(
                      Icons.chevron_right_rounded,
                      size: 17,
                      color: AppColors.textSecondary,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (preview.isEmpty)
          Material(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(14),
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: _openAll,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 14,
                ),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.border),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: AppColors.orange.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(
                        Icons.newspaper_rounded,
                        color: AppColors.orange,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        _loading
                            ? '최신 배그 패치노트를 불러오는 중...'
                            : 'PUBG 공식 패치노트 보러 가기',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                    if (_loading)
                      const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    else
                      Icon(
                        Icons.chevron_right_rounded,
                        color: AppColors.textSecondary,
                      ),
                  ],
                ),
              ),
            ),
          )
        else
          Column(
            children: [
              for (var i = 0; i < preview.length; i++) ...[
                if (i > 0) const SizedBox(height: 8),
                _HomePatchNoteRow(
                  note: preview[i],
                  onTap: () => openPatchNoteArticle(context, preview[i]),
                ),
              ],
            ],
          ),
      ],
    );
  }
}

class _HomePatchNoteRow extends StatelessWidget {
  const _HomePatchNoteRow({required this.note, required this.onTap});

  final PubgPatchNote note;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(11),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.border),
          ),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: SizedBox(
                  width: 80,
                  height: 56,
                  child: note.thumbnailUrl.isNotEmpty
                      ? Image.network(
                          note.thumbnailUrl,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => Container(
                            color: AppColors.surfaceHigh,
                            alignment: Alignment.center,
                            child: Icon(
                              Icons.newspaper_rounded,
                              color: AppColors.orange,
                              size: 22,
                            ),
                          ),
                        )
                      : Container(
                          color: AppColors.surfaceHigh,
                          alignment: Alignment.center,
                          child: Icon(
                            Icons.newspaper_rounded,
                            color: AppColors.orange,
                            size: 22,
                          ),
                        ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        if (note.isRecent) ...[
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 1.5,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.coral,
                              borderRadius: BorderRadius.circular(5),
                            ),
                            child: const Text(
                              'NEW',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 9.5,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                        ],
                        Text(
                          note.formattedDate,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      note.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    if (note.summary.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        note.summary,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 4),
              Icon(
                Icons.chevron_right_rounded,
                size: 18,
                color: AppColors.textSecondary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
