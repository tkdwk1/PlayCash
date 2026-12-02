import 'package:flutter/material.dart';

import '../config/economy.dart';
import '../models/models.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import '../widgets/common.dart';
import '../widgets/reward_dialogs.dart';

enum _MatchFilter { all, rewarded, preSignup, top10 }

class MatchesScreen extends StatefulWidget {
  const MatchesScreen({super.key});

  @override
  State<MatchesScreen> createState() => _MatchesScreenState();
}

class _MatchesScreenState extends State<MatchesScreen> {
  _MatchFilter _filter = _MatchFilter.all;
  bool _didAutoTrigger = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_didAutoTrigger) {
      _didAutoTrigger = true;
      final s = AppScope.read(context);
      final needsSync = s.matches.isEmpty ||
          s.myStats?.isOfficialTier != true ||
          s.matches.any((m) => m.id.length == 36 && !m.hasTeammateMeta);
      if (needsSync &&
          s.pubgNickname != null &&
          !s.isSyncingMatches &&
          !s.boxRewardService.isMock) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            s.refreshPubgMatches(isInitialLink: false);
          }
        });
      }
    }
  }

  List<MatchRecord> _filteredMatches(List<MatchRecord> all) {
    switch (_filter) {
      case _MatchFilter.all:
        return all;
      case _MatchFilter.rewarded:
        return all.where((m) => m.isRewarded).toList();
      case _MatchFilter.preSignup:
        return all.where((m) => m.isPreSignup).toList();
      case _MatchFilter.top10:
        return all.where((m) => m.rank <= 10).toList();
    }
  }

  Future<void> _showEditNicknameDialog(BuildContext context, AppState s) async {
    final controller = TextEditingController(text: s.pubgNickname ?? '');
    PubgPlatform selectedPlatform = s.pubgPlatform;
    String? errText;

    await showDialog<void>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            return AlertDialog(
              backgroundColor: AppColors.surface,
              title: const Text(
                'PUBG 전적 닉네임 변경 · 조회',
                style: TextStyle(fontWeight: FontWeight.w900, fontSize: 18),
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'PUBG 공식 API는 영어 대·소문자를 정확히 구분합니다.\n인게임 닉네임을 입력하면 최근 매치 전적을 즉시 불러옵니다.',
                    style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5, height: 1.4),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: ChoiceChip(
                          label: const Text('Steam 서버'),
                          selected: selectedPlatform == PubgPlatform.steam,
                          onSelected: (_) =>
                              setModalState(() => selectedPlatform = PubgPlatform.steam),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: ChoiceChip(
                          label: const Text('Kakao 서버'),
                          selected: selectedPlatform == PubgPlatform.kakao,
                          onSelected: (_) =>
                              setModalState(() => selectedPlatform = PubgPlatform.kakao),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: controller,
                    autofocus: true,
                    decoration: InputDecoration(
                      labelText: 'PUBG 인게임 닉네임',
                      hintText: '예시) Inonix',
                      prefixIcon: const Icon(Icons.person_search),
                      errorText: errText,
                    ),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: const Text('취소'),
                ),
                FilledButton.icon(
                  onPressed: () {
                    final nick = controller.text.trim();
                    if (nick.length < 3) {
                      setModalState(() => errText = '닉네임을 3자 이상 입력해주세요.');
                      return;
                    }
                    Navigator.of(ctx).pop();
                    s.updatePubgNicknameAndSync(nick, platform: selectedPlatform);
                  },
                  icon: const Icon(Icons.sync, size: 18),
                  label: const Text('전적 조회 및 변경'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final allMatches = s.matches;
    final filtered = _filteredMatches(allMatches);
    final rewardedCount = allMatches.where((m) => m.isRewarded).length;
    final preSignupCount = allMatches.where((m) => m.isPreSignup).length;
    final top10Count = allMatches.where((m) => m.rank <= 10).length;

    return Scaffold(
      appBar: AppBar(
        title: const Text('매치 기록'),
        actions: [
          IconButton(
            tooltip: 'PUBG 닉네임 변경/검색',
            icon: const Icon(Icons.manage_search),
            onPressed: s.isSyncingMatches ? null : () => _showEditNicknameDialog(context, s),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: FilledButton.tonalIcon(
              onPressed: s.isSyncingMatches
                  ? null
                  : () => s.refreshPubgMatches(isInitialLink: false),
              icon: s.isSyncingMatches
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.refresh, size: 16),
              label: Text(
                s.isSyncingMatches ? '조회 중' : '전적 갱신',
                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800),
              ),
            ),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => s.refreshPubgMatches(isInitialLink: false),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
          children: [
            _PlayerTrackerDashboard(
              state: s,
              onEditNickname: () => _showEditNicknameDialog(context, s),
            ),
            const SizedBox(height: 14),

            // 필터 탭 바 (OP.GG / DAK.GG + PlayCash 보상 판정 필터)
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _FilterChipButton(
                    label: '전체 (${allMatches.length})',
                    selected: _filter == _MatchFilter.all,
                    color: AppColors.blue,
                    onTap: () => setState(() => _filter = _MatchFilter.all),
                  ),
                  const SizedBox(width: 8),
                  _FilterChipButton(
                    label: '보상 지급됨 ($rewardedCount)',
                    selected: _filter == _MatchFilter.rewarded,
                    color: AppColors.teal,
                    icon: Icons.inventory_2_outlined,
                    onTap: () => setState(() => _filter = _MatchFilter.rewarded),
                  ),
                  const SizedBox(width: 8),
                  _FilterChipButton(
                    label: '가입 전 전적 ($preSignupCount)',
                    selected: _filter == _MatchFilter.preSignup,
                    color: AppColors.textSecondary,
                    icon: Icons.history,
                    onTap: () => setState(() => _filter = _MatchFilter.preSignup),
                  ),
                  const SizedBox(width: 8),
                  _FilterChipButton(
                    label: 'TOP 10 / 치킨 ($top10Count)',
                    selected: _filter == _MatchFilter.top10,
                    color: AppColors.gold,
                    icon: Icons.emoji_events_outlined,
                    onTap: () => setState(() => _filter = _MatchFilter.top10),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 8),
            _DailyMatchCapBar(state: s),

            const SectionTitle('감지된 매치'),

            if (s.isSyncingMatches && allMatches.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 44),
                child: Column(
                  children: [
                    const CircularProgressIndicator(),
                    const SizedBox(height: 16),
                    Text(
                      'PUBG 공식 서버(${s.pubgPlatform.label})에서\n[${s.pubgNickname ?? ""}] 님의 최근 매치 전적을 불러오는 중입니다...',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: AppColors.textSecondary, height: 1.5),
                    ),
                  ],
                ),
              )
            else if (filtered.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 36),
                child: Column(
                  children: [
                    const Icon(Icons.sports_esports, size: 48, color: AppColors.border),
                    const SizedBox(height: 12),
                    Text(
                      allMatches.isEmpty
                          ? '아직 감지된 매치가 없어요.\n상단 [전적 갱신]을 누르거나 홈에서 "게임 시작 감지"로 체험해보세요.'
                          : '선택한 필터에 해당하는 매치 기록이 없습니다.',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: AppColors.textSecondary, height: 1.5),
                    ),
                    const SizedBox(height: 14),
                    if (allMatches.isEmpty)
                      Wrap(
                        spacing: 10,
                        runSpacing: 8,
                        alignment: WrapAlignment.center,
                        children: [
                          FilledButton.icon(
                            onPressed: s.isSyncingMatches
                                ? null
                                : () => s.refreshPubgMatches(isInitialLink: false),
                            icon: const Icon(Icons.sync, size: 18),
                            label: const Text('실제 PUBG API 전적 불러오기'),
                          ),
                          OutlinedButton.icon(
                            onPressed: () => _showEditNicknameDialog(context, s),
                            icon: const Icon(Icons.edit, size: 16),
                            label: const Text('닉네임 변경'),
                          ),
                        ],
                      ),
                  ],
                ),
              )
            else
              ...filtered.map(
                (m) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _MatchTile(
                    m: m,
                    onTap: () => _showMatchDetailSheet(
                      context,
                      m,
                      myNickname: s.pubgNickname ?? s.myStats?.nickname ?? '나',
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _OfficialTierBanner extends StatelessWidget {
  const _OfficialTierBanner({required this.stats});

  final PlayerStats? stats;

  static Color _colorForTier(String tier) {
    if (tier.contains('마스터') || tier.contains('서바이버') || tier.contains('그랜드')) {
      return AppColors.gold;
    }
    if (tier.contains('다이아')) return AppColors.purple;
    if (tier.contains('크리스탈')) return AppColors.blue;
    if (tier.contains('플래티넘')) return AppColors.teal;
    if (tier.contains('골드')) return AppColors.gold;
    if (tier.contains('실버')) return const Color(0xFFB8C4DC);
    if (tier.contains('브론즈')) return AppColors.orange;
    return AppColors.textSecondary;
  }

  @override
  Widget build(BuildContext context) {
    final tier = stats?.tier ?? '언랭크';
    final rp = stats?.rankPoint ?? 0;
    final bestTier = stats?.bestTier;
    final rankedMode = stats?.rankedMode;
    final isUnranked = tier == '언랭크' || tier.startsWith('배치') || tier.contains('조회');
    final accent = _colorForTier(tier);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: isUnranked ? 0.08 : 0.14),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: accent.withValues(alpha: isUnranked ? 0.25 : 0.45),
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.2),
              shape: BoxShape.circle,
            ),
            child: Icon(
              isUnranked ? Icons.shield_outlined : Icons.military_tech,
              color: accent,
              size: 20,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      tier,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w900,
                        color: isUnranked ? AppColors.textPrimary : accent,
                      ),
                    ),
                    if (rp > 0) ...[
                      const SizedBox(width: 6),
                      Text(
                        '${fmtNum(rp)} RP',
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  isUnranked
                      ? 'PUBG 공식 경쟁전 티어 (현 시즌 경쟁전 기록 없음)'
                      : [
                          if (rankedMode != null && rankedMode.isNotEmpty) rankedMode,
                          if (bestTier != null && bestTier.isNotEmpty && bestTier != '언랭크')
                            '최고 $bestTier',
                          'PUBG 공식 API',
                        ].join(' · '),
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PlayerTrackerDashboard extends StatelessWidget {
  const _PlayerTrackerDashboard({
    required this.state,
    required this.onEditNickname,
  });

  final AppState state;
  final VoidCallback onEditNickname;

  @override
  Widget build(BuildContext context) {
    final st = state.myStats;
    final matches = state.matches;
    final total = matches.length;

    int wins = 0;
    int top10s = 0;
    int totalKills = 0;
    int totalAssists = 0;
    int totalDmg = 0;
    int totalSurvivedMin = 0;
    int totalBoxesFromMatches = 0;

    for (final m in matches) {
      if (m.rank == 1) wins++;
      if (m.rank <= 10) top10s++;
      totalKills += m.kills;
      totalAssists += m.assists;
      totalDmg += m.damage;
      totalSurvivedMin += m.survived.inMinutes;
      totalBoxesFromMatches += m.boxesAwarded;
    }

    final kda = total > 0
        ? ((totalKills + totalAssists) / (total - wins > 0 ? total - wins : 1))
            .toStringAsFixed(2)
        : (st?.kda.toStringAsFixed(2) ?? '0.00');
    final avgDmg = total > 0 ? '${(totalDmg / total).round()}' : '${st?.avgDamage ?? 0}';
    final avgRank = total > 0
        ? '#${(matches.fold<int>(0, (a, b) => a + b.rank) / total).toStringAsFixed(1)}'
        : '#${st?.avgRank.toStringAsFixed(1) ?? "-"}';
    final top10Rate =
        total > 0 ? '${((top10s / total) * 100).toStringAsFixed(0)}%' : '${st?.top10Rate.toStringAsFixed(0) ?? 0}%';
    final avgSurvived = total > 0 ? '${(totalSurvivedMin / total).round()}분' : '-';

    final isKakao = state.pubgPlatform == PubgPlatform.kakao;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 상단 프로필 헤더
            Row(
              children: [
                CircleAvatar(
                  radius: 22,
                  backgroundColor: isKakao
                      ? const Color(0xFFFEE500).withValues(alpha: 0.2)
                      : AppColors.blue.withValues(alpha: 0.2),
                  backgroundImage: (!isKakao && state.steamAvatarUrl != null)
                      ? NetworkImage(state.steamAvatarUrl!)
                      : null,
                  child: (!isKakao && state.steamAvatarUrl != null)
                      ? null
                      : Icon(
                          Icons.sports_esports,
                          color: isKakao ? const Color(0xFFFEE500) : AppColors.blue,
                        ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              state.pubgNickname ?? st?.nickname ?? '플레이어',
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.w900,
                                fontSize: 17,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          TagChip(
                            isKakao ? 'KAKAO' : 'STEAM',
                            color: isKakao ? AppColors.gold : AppColors.blue,
                          ),
                          const SizedBox(width: 4),
                          TagChip(
                            state.ownershipVerified ? '본인인증 완료' : '미인증',
                            color: state.ownershipVerified
                                ? AppColors.teal
                                : AppColors.orange,
                          ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '최근 $total전 · 치킨 $wins회 · TOP10 $top10s회',
                        style: const TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: '닉네임 변경',
                  onPressed: onEditNickname,
                  icon: const Icon(Icons.edit_outlined, size: 18, color: AppColors.textSecondary),
                ),
              ],
            ),

            const SizedBox(height: 12),
            _OfficialTierBanner(stats: st),

            if (state.isSyncingMatches) ...[
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: const LinearProgressIndicator(minHeight: 3),
              ),
            ] else if (state.matchSyncNotice != null) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: state.lastSyncPlayerFound == false
                      ? AppColors.coral.withValues(alpha: 0.12)
                      : AppColors.surfaceHigh,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: state.lastSyncPlayerFound == false
                        ? AppColors.coral.withValues(alpha: 0.4)
                        : AppColors.border,
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      state.lastSyncPlayerFound == false
                          ? Icons.warning_amber_rounded
                          : Icons.check_circle_outline,
                      size: 16,
                      color: state.lastSyncPlayerFound == false
                          ? AppColors.coral
                          : AppColors.teal,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        state.matchSyncNotice!,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: state.lastSyncPlayerFound == false
                              ? AppColors.coral
                              : AppColors.textSecondary,
                        ),
                      ),
                    ),
                    if (state.lastSyncPlayerFound == false)
                      TextButton(
                        onPressed: onEditNickname,
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        child: const Text('닉네임 수정', style: TextStyle(fontSize: 11.5)),
                      ),
                  ],
                ),
              ),
            ],

            const SizedBox(height: 14),
            // OP.GG / DAK.GG 2단 스탯 그리드
            Container(
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
              decoration: BoxDecoration(
                color: AppColors.surfaceHigh,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.border),
              ),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      StatColumn(label: 'KDA', value: kda),
                      StatColumn(label: '평균 딜량', value: avgDmg),
                      StatColumn(label: '최근 20판 평균', value: avgRank),
                    ],
                  ),
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 8, horizontal: 12),
                    child: Divider(height: 1, color: AppColors.border),
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      StatColumn(label: 'TOP 10 비율', value: top10Rate),
                      StatColumn(label: '평균 생존', value: avgSurvived),
                      StatColumn(label: '매치 획득 상자', value: '+$totalBoxesFromMatches개'),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                const Icon(Icons.verified_user_outlined, size: 14, color: AppColors.teal),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    '가입 이전 매치는 전적 조회용으로 표시되며, 보상은 가입 이후 플레이한 매치부터 지급됩니다.',
                    style: TextStyle(
                      fontSize: 11,
                      color: AppColors.textSecondary.withValues(alpha: 0.9),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _FilterChipButton extends StatelessWidget {
  const _FilterChipButton({
    required this.label,
    required this.selected,
    required this.color,
    required this.onTap,
    this.icon,
  });

  final String label;
  final bool selected;
  final Color color;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? color.withValues(alpha: 0.2) : AppColors.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected ? color : AppColors.border,
            width: selected ? 1.4 : 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(
                icon,
                size: 14,
                color: selected ? color : AppColors.textSecondary,
              ),
              const SizedBox(width: 5),
            ],
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                color: selected ? AppColors.textPrimary : AppColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MatchTile extends StatelessWidget {
  const _MatchTile({
    required this.m,
    required this.onTap,
  });

  final MatchRecord m;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final rankColor = m.rank == 1
        ? AppColors.gold
        : m.rank <= 10
            ? AppColors.teal
            : AppColors.textSecondary;

    final survivedMin = m.survived.inMinutes;
    final survivedSec = m.survived.inSeconds % 60;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: AccentCard(
        color: rankColor,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                // 1. 좌측 등수 배지 (OP.GG / DAK.GG 스타일)
                SizedBox(
                  width: 56,
                  child: Column(
                    children: [
                      if (m.rank == 1)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                          margin: const EdgeInsets.only(bottom: 2),
                          decoration: BoxDecoration(
                            color: AppColors.gold.withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: const Text(
                            'CHICKEN',
                            style: TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.w900,
                              color: AppColors.gold,
                            ),
                          ),
                        )
                      else if (m.rank <= 10)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                          margin: const EdgeInsets.only(bottom: 2),
                          decoration: BoxDecoration(
                            color: AppColors.teal.withValues(alpha: 0.18),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: const Text(
                            'TOP 10',
                            style: TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.w900,
                              color: AppColors.teal,
                            ),
                          ),
                        ),
                      Text(
                        '#${m.rank}',
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w900,
                          color: rankColor,
                          height: 1.05,
                        ),
                      ),
                      Text(
                        '/${m.totalTeams}',
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),

                // 2. 중앙 맵 · 모드 · 플레이 시각 헤더
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${m.map} · ${m.mode}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 14.5,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            fmtTime(m.playedAt),
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: AppColors.textSecondary,
                            ),
                          ),
                          if (m.partyVerified)
                            const TagChip('파티 부스터', color: AppColors.teal),
                          if (m.isCasual)
                            const TagChip('캐주얼', color: AppColors.purple),
                          if (m.isArcadeOrEvent)
                            const TagChip('아케이드/이벤트', color: AppColors.purple),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),

                // 3. 우측 PlayCash 보상 판정 상태 배지
                _RewardStatusBadge(match: m, survivedSec: survivedSec),
              ],
            ),
            const SizedBox(height: 10),

            // 4. 전체 폭 핵심 전투 지표 스트립 (킬 · 어시 · 딜량 · 생존)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 6),
              decoration: BoxDecoration(
                color: AppColors.surfaceHigh,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppColors.border),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: _MatchKpiCell(
                      label: '킬',
                      value: '${m.kills}',
                      valueColor: m.kills >= 3
                          ? AppColors.gold
                          : (m.kills > 0 ? AppColors.coral : AppColors.textSecondary),
                    ),
                  ),
                  _kpiDivider(),
                  Expanded(
                    child: _MatchKpiCell(
                      label: '어시',
                      value: '${m.assists}',
                      valueColor: m.assists > 0 ? AppColors.blue : AppColors.textSecondary,
                    ),
                  ),
                  _kpiDivider(),
                  Expanded(
                    child: _MatchKpiCell(
                      label: '딜량',
                      value: fmtNum(m.damage),
                      valueColor: m.damage >= 400
                          ? AppColors.gold
                          : (m.damage >= 200 ? AppColors.orange : AppColors.textPrimary),
                    ),
                  ),
                  _kpiDivider(),
                  Expanded(
                    child: _MatchKpiCell(
                      label: '생존',
                      value: '$survivedMin분',
                      valueColor: survivedMin >= 5 ? AppColors.teal : AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 7),

            // 5. 보조 전투 지표 칩 (기절 · 헤드샷 · 최장킬)
            Wrap(
              spacing: 6,
              runSpacing: 5,
              children: [
                _MiniStatPill(
                  label: '기절',
                  value: '${m.dbnos}',
                  color: m.dbnos > 0 ? AppColors.purple : AppColors.textSecondary,
                ),
                _MiniStatPill(
                  label: '헤드샷',
                  value: '${m.headshotKills}',
                  color: m.headshotKills > 0 ? AppColors.coral : AppColors.textSecondary,
                ),
                if (m.longestKill > 0)
                  _MiniStatPill(
                    label: '최장킬',
                    value: '${m.longestKill}m',
                    color: AppColors.blue,
                  ),
              ],
            ),
            if (m.teammates.isNotEmpty) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                decoration: BoxDecoration(
                  color: AppColors.surfaceHigh.withValues(alpha: 0.75),
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(color: AppColors.border.withValues(alpha: 0.7)),
                ),
                child: Wrap(
                  spacing: 6,
                  runSpacing: 5,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.group_outlined, size: 13.5, color: AppColors.blue),
                        const SizedBox(width: 4),
                        Text(
                          '팀원 (${m.teammates.length})',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: AppColors.blue,
                          ),
                        ),
                      ],
                    ),
                    ...m.teammates.map(
                      (t) => Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                        decoration: BoxDecoration(
                          color: AppColors.surface,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: Text(
                          '${t.name} · ${t.kills}킬',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _DailyMatchCapBar extends StatelessWidget {
  const _DailyMatchCapBar({required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    final used = state.todayBoxesEarned;
    final cap = state.effectiveDailyBoxCap;
    final unclaimed = state.unclaimedMatchBoxesCount;
    final canExpand = state.canExpandDailyBoxCap;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: unclaimed > 0
              ? AppColors.gold.withValues(alpha: 0.5)
              : AppColors.border,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.inventory_2_outlined, size: 16, color: AppColors.gold),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '오늘 매치 상자: $used / $cap개${unclaimed > 0 ? " · 대기 +$unclaimed" : ""}',
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 12.5,
                  ),
                ),
              ),
              if (canExpand)
                InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: () => showExpandDailyBoxCapDialog(context),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: AppColors.gold.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: AppColors.gold.withValues(alpha: 0.45),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.play_circle_outline,
                          size: 13,
                          color: AppColors.gold,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          '광고 보고 +${Economy.dailyExtraBoxCapBonus}개 한도',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: AppColors.gold,
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              else
                const TagChip('한도 +5 적용중', color: AppColors.teal),
            ],
          ),
          if (unclaimed > 0) ...[
            const SizedBox(height: 5),
            Text(
              '아래 매치 우측의 [+n 눌러서 받기]를 눌러 수령하세요! (5% 비밀의 방 열쇠 찬스)',
              style: const TextStyle(
                fontSize: 11,
                color: AppColors.gold,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _RewardStatusBadge extends StatefulWidget {
  const _RewardStatusBadge({
    required this.match,
    required this.survivedSec,
  });

  final MatchRecord match;
  final int survivedSec;

  @override
  State<_RewardStatusBadge> createState() => _RewardStatusBadgeState();
}

class _RewardStatusBadgeState extends State<_RewardStatusBadge> {
  bool _claiming = false;

  Future<void> _onClaimTap() async {
    if (_claiming) return;
    setState(() => _claiming = true);
    try {
      await handleClaimMatchBoxes(context, widget.match);
    } finally {
      if (mounted) setState(() => _claiming = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final match = widget.match;
    if (match.isPreSignup) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: AppColors.surfaceHigh,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppColors.border),
        ),
        child: const Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.history, size: 14, color: AppColors.textSecondary),
                SizedBox(width: 4),
                Text(
                  '가입 전 매치',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
            SizedBox(height: 2),
            Text(
              '전적 조회 전용',
              style: TextStyle(fontSize: 10, color: AppColors.textSecondary),
            ),
          ],
        ),
      );
    }

    if (match.canClaimBoxes) {
      return Material(
        color: AppColors.gold.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: _claiming ? null : _onClaimTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: AppColors.gold.withValues(alpha: 0.75),
                width: 1.3,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_claiming)
                      const SizedBox(
                        width: 13,
                        height: 13,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AppColors.gold,
                        ),
                      )
                    else
                      const Icon(Icons.redeem, size: 15, color: AppColors.gold),
                    const SizedBox(width: 4),
                    Text(
                      '+${match.claimableBoxes}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 14.5,
                        color: AppColors.gold,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  _claiming ? '수령 중...' : '눌러서 받기',
                  style: const TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w900,
                    color: AppColors.gold,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    if (match.boxesAwarded > 0 || match.verifiedPromoted) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: AppColors.teal.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppColors.teal.withValues(alpha: 0.45)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.inventory_2, size: 15, color: AppColors.teal),
                const SizedBox(width: 4),
                Text(
                  '+${match.boxesAwarded}',
                  style: const TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 14,
                    color: AppColors.teal,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 2),
            Text(
              match.verifiedPromoted ? '인증완료 +30P' : '보상 지급완료',
              style: const TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w800,
                color: AppColors.teal,
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: AppColors.coral.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.coral.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.info_outline, size: 14, color: AppColors.coral),
              SizedBox(width: 4),
              Text(
                '보상 제외',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                  color: AppColors.coral,
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            match.rejectReason ?? '조건 미달',
            style: const TextStyle(fontSize: 10, color: AppColors.coral),
          ),
        ],
      ),
    );
  }
}

void _showMatchDetailSheet(
  BuildContext context,
  MatchRecord m, {
  String myNickname = '나',
}) {
  final rankColor = m.rank == 1
      ? AppColors.gold
      : m.rank <= 10
          ? AppColors.teal
          : AppColors.blue;

  final min = m.survived.inMinutes;
  final sec = m.survived.inSeconds % 60;
  final distKm = (m.totalDistanceM / 1000).toStringAsFixed(2);
  final dpm = min > 0 ? (m.damage / min).round() : m.damage;
  final topPercent =
      ((m.rank / (m.totalTeams > 0 ? m.totalTeams : 1)) * 100).clamp(1, 100).round();

  final allDamages = [m.damage, ...m.teammates.map((t) => t.damage)];
  final maxSquadDamage = allDamages.fold<int>(1, (acc, v) => v > acc ? v : acc);
  final totalSquadDamage = allDamages.fold<int>(0, (acc, v) => acc + v);
  final totalSquadKills =
      m.kills + m.teammates.fold<int>(0, (acc, t) => acc + t.kills);

  showModalBottomSheet<void>(
    context: context,
    backgroundColor: AppColors.surface,
    isScrollControlled: true,
    useSafeArea: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) {
      final maxHeight = MediaQuery.of(ctx).size.height * 0.88;
      return ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 10),
            Container(
              width: 42,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.border,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 12),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(18, 2, 18, 18),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // 1. 상단 히어로 배너 (등수 · 맵/모드 · 시각 · 보상 요약)
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            rankColor.withValues(alpha: 0.18),
                            AppColors.surfaceHigh,
                          ],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: rankColor.withValues(alpha: 0.45)),
                      ),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                            decoration: BoxDecoration(
                              color: AppColors.bg.withValues(alpha: 0.55),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: rankColor.withValues(alpha: 0.5)),
                            ),
                            child: Column(
                              children: [
                                if (m.rank == 1)
                                  const Text(
                                    'CHICKEN',
                                    style: TextStyle(
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.w900,
                                      color: AppColors.gold,
                                    ),
                                  )
                                else if (m.rank <= 10)
                                  const Text(
                                    'TOP 10',
                                    style: TextStyle(
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.w900,
                                      color: AppColors.teal,
                                    ),
                                  ),
                                Text(
                                  '#${m.rank}',
                                  style: TextStyle(
                                    fontSize: 24,
                                    fontWeight: FontWeight.w900,
                                    color: rankColor,
                                    height: 1.05,
                                  ),
                                ),
                                Text(
                                  '/ ${m.totalTeams}팀',
                                  style: const TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${m.map} · ${m.mode}',
                                  style: const TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w900,
                                    color: AppColors.textPrimary,
                                  ),
                                ),
                                const SizedBox(height: 5),
                                Row(
                                  children: [
                                    const Icon(
                                      Icons.schedule,
                                      size: 13,
                                      color: AppColors.textSecondary,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      '플레이 시각: ${fmtTime(m.playedAt)}',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        color: AppColors.textSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 7),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 4,
                                  children: [
                                    TagChip(
                                      m.platform == 'kakao' ? 'Kakao' : 'Steam',
                                      color: m.platform == 'kakao'
                                          ? AppColors.gold
                                          : AppColors.blue,
                                    ),
                                    if (m.isCasual)
                                      const TagChip('캐주얼', color: AppColors.purple),
                                    if (m.isArcadeOrEvent)
                                      const TagChip('아케이드/이벤트', color: AppColors.purple),
                                    if (m.partyVerified)
                                      const TagChip('파티 부스터', color: AppColors.teal),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),

                    // 2. DAK.GG 스타일 상세 전투 기록 (2x2 대형 카드 + 3칸 보조 지표)
                    const Row(
                      children: [
                        Icon(Icons.analytics_outlined, size: 15, color: AppColors.blue),
                        SizedBox(width: 6),
                        Text(
                          '전투 상세 기록 (DAK.GG / PUBG 공식 API)',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: _DetailStatCard(
                            icon: Icons.gps_fixed,
                            label: '킬 (KILLS)',
                            value: '${m.kills}',
                            subLabel: '헤드샷 ${m.headshotKills}회',
                            accentColor: m.kills >= 3
                                ? AppColors.gold
                                : (m.kills > 0 ? AppColors.coral : AppColors.textSecondary),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _DetailStatCard(
                            icon: Icons.handshake_outlined,
                            label: '어시스트 (ASSISTS)',
                            value: '${m.assists}',
                            subLabel: '기절(DBNO) ${m.dbnos}회',
                            accentColor:
                                m.assists > 0 ? AppColors.blue : AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: _DetailStatCard(
                            icon: Icons.local_fire_department_outlined,
                            label: '총 피해량 (DMG)',
                            value: fmtNum(m.damage),
                            subLabel: '분당 $dpm 딜',
                            accentColor: m.damage >= 400
                                ? AppColors.gold
                                : (m.damage >= 200
                                    ? AppColors.orange
                                    : AppColors.textPrimary),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _DetailStatCard(
                            icon: Icons.timer_outlined,
                            label: '생존 시간',
                            value: '$min분 $sec초',
                            subLabel: '상위 $topPercent%',
                            accentColor:
                                min >= 5 ? AppColors.teal : AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 8),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceHigh,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: _MatchKpiCell(
                              label: '최장 킬 거리',
                              value: '${m.longestKill}m',
                              valueSize: 14.5,
                              valueColor: m.longestKill > 0
                                  ? AppColors.blue
                                  : AppColors.textSecondary,
                            ),
                          ),
                          _kpiDivider(height: 26),
                          Expanded(
                            child: _MatchKpiCell(
                              label: '총 이동 거리',
                              value: '${distKm}km',
                              valueSize: 14.5,
                              valueColor: AppColors.textPrimary,
                            ),
                          ),
                          _kpiDivider(height: 26),
                          Expanded(
                            child: _MatchKpiCell(
                              label: '회복 / 부스트',
                              value: '${m.heals} / ${m.boosts}',
                              valueSize: 14.5,
                              valueColor: AppColors.teal,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),

                    // 3. 우리 팀 스쿼드 목록 (본인 + 팀원 전적)
                    Row(
                      children: [
                        const Icon(Icons.groups_outlined, size: 16, color: AppColors.blue),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            m.teammates.isEmpty
                                ? '함께 플레이한 팀원 (솔로 / 단독 플레이)'
                                : '함께 플레이한 팀원 목록 (총 ${m.teammates.length + 1}명)',
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ),
                        if (m.teammates.isNotEmpty)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: AppColors.surfaceHigh,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: AppColors.border),
                            ),
                            child: Text(
                              '팀 합계 $totalSquadKills킬 · ${fmtNum(totalSquadDamage)}딜',
                              style: const TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w800,
                                color: AppColors.textPrimary,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Column(
                      children: [
                        _SquadMemberRow(
                          name: myNickname,
                          isMe: true,
                          isMvp: m.teammates.isNotEmpty &&
                              m.damage > 0 &&
                              m.damage == maxSquadDamage,
                          kills: m.kills,
                          assists: m.assists,
                          dbnos: m.dbnos,
                          damage: m.damage,
                          maxDamage: maxSquadDamage,
                          totalSquadDamage: totalSquadDamage,
                          survivedMin: min,
                        ),
                        for (final t in m.teammates) ...[
                          const SizedBox(height: 8),
                          _SquadMemberRow(
                            name: t.name,
                            isMe: false,
                            isMvp: t.damage > 0 && t.damage == maxSquadDamage,
                            kills: t.kills,
                            assists: t.assists,
                            dbnos: t.dbnos,
                            damage: t.damage,
                            maxDamage: maxSquadDamage,
                            totalSquadDamage: totalSquadDamage,
                            survivedMin: t.survived.inMinutes,
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 18),

                    // 4. PlayCash 보상 판정 상세 영수증
                    const Row(
                      children: [
                        Icon(Icons.receipt_long_outlined, size: 15, color: AppColors.teal),
                        SizedBox(width: 6),
                        Text(
                          'PlayCash 보상 판정 확인',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: m.isPreSignup
                            ? AppColors.surfaceHigh
                            : (m.isRewarded
                                ? AppColors.teal.withValues(alpha: 0.1)
                                : AppColors.coral.withValues(alpha: 0.1)),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: m.isPreSignup
                              ? AppColors.border
                              : (m.isRewarded
                                  ? AppColors.teal.withValues(alpha: 0.4)
                                  : AppColors.coral.withValues(alpha: 0.4)),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _ReceiptRow(
                            label: '매치 시점 판정',
                            value: m.isPreSignup
                                ? '가입 이전 플레이 (보상 대상 아님)'
                                : '가입 이후 플레이 ✓',
                            valueColor:
                                m.isPreSignup ? AppColors.textSecondary : AppColors.teal,
                          ),
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 8),
                            child: Divider(height: 1, color: AppColors.border),
                          ),
                          _ReceiptRow(
                            label: '생존 시간 기준 (5분당 1상자)',
                            value: '$min분 $sec초 생존',
                            valueColor: min >= 5 ? AppColors.textPrimary : AppColors.coral,
                          ),
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 8),
                            child: Divider(height: 1, color: AppColors.border),
                          ),
                          _ReceiptRow(
                            label: '최종 보상 지급 상태',
                            value: m.isPreSignup
                                ? '가입 전 전적 조회 전용 (0상자)'
                                : (m.canClaimBoxes
                                    ? '수령 대기 중 (+${m.claimableBoxes}상자)'
                                    : (m.boxesAwarded > 0
                                        ? '보급상자 +${m.boxesAwarded}개 수령 완료'
                                        : '미지급 (${m.rejectReason ?? "조건 미달"})')),
                            valueColor: m.canClaimBoxes
                                ? AppColors.gold
                                : (m.isRewarded ? AppColors.teal : AppColors.coral),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            // 하단 고정 확인 / 수령 버튼
            Container(
              padding: const EdgeInsets.fromLTRB(18, 10, 18, 16),
              decoration: const BoxDecoration(
                color: AppColors.surface,
                border: Border(top: BorderSide(color: AppColors.border)),
              ),
              child: SizedBox(
                width: double.infinity,
                child: m.canClaimBoxes
                    ? FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.gold,
                          foregroundColor: Colors.black,
                        ),
                        onPressed: () {
                          Navigator.of(ctx).pop();
                          handleClaimMatchBoxes(context, m);
                        },
                        icon: const Icon(Icons.redeem, size: 18),
                        label: Text(
                          '상자 +${m.claimableBoxes}개 수령하기',
                          style: const TextStyle(fontWeight: FontWeight.w900),
                        ),
                      )
                    : FilledButton(
                        onPressed: () => Navigator.of(ctx).pop(),
                        child: const Text('확인'),
                      ),
              ),
            ),
          ],
        ),
      );
    },
  );
}

Widget _kpiDivider({double height = 24}) => Container(
      width: 1,
      height: height,
      color: AppColors.border,
    );

class _MatchKpiCell extends StatelessWidget {
  const _MatchKpiCell({
    required this.label,
    required this.value,
    required this.valueColor,
    this.valueSize = 16.5,
  });

  final String label;
  final String value;
  final Color valueColor;
  final double valueSize;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w700,
            color: AppColors.textSecondary,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: valueSize,
            fontWeight: FontWeight.w900,
            color: valueColor,
            height: 1.15,
          ),
        ),
      ],
    );
  }
}

class _MiniStatPill extends StatelessWidget {
  const _MiniStatPill({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.28)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(width: 4),
          Text(
            value,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

class _DetailStatCard extends StatelessWidget {
  const _DetailStatCard({
    required this.icon,
    required this.label,
    required this.value,
    required this.subLabel,
    required this.accentColor,
  });

  final IconData icon;
  final String label;
  final String value;
  final String subLabel;
  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(13, 11, 13, 11),
      decoration: BoxDecoration(
        color: AppColors.surfaceHigh,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: accentColor.withValues(alpha: 0.32)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 14, color: accentColor),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w900,
              color: accentColor,
              height: 1.1,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            subLabel,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

class _SquadMemberRow extends StatelessWidget {
  const _SquadMemberRow({
    required this.name,
    required this.isMe,
    required this.isMvp,
    required this.kills,
    required this.assists,
    required this.dbnos,
    required this.damage,
    required this.maxDamage,
    required this.totalSquadDamage,
    required this.survivedMin,
  });

  final String name;
  final bool isMe;
  final bool isMvp;
  final int kills;
  final int assists;
  final int dbnos;
  final int damage;
  final int maxDamage;
  final int totalSquadDamage;
  final int survivedMin;

  @override
  Widget build(BuildContext context) {
    final dmgRatio = maxDamage > 0 ? (damage / maxDamage).clamp(0.0, 1.0) : 0.0;
    final dmgSharePct =
        totalSquadDamage > 0 ? ((damage / totalSquadDamage) * 100).round() : 0;
    final barColor = isMvp ? AppColors.gold : (isMe ? AppColors.blue : AppColors.orange);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: isMe
            ? AppColors.blue.withValues(alpha: 0.1)
            : AppColors.surfaceHigh,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isMe
              ? AppColors.blue.withValues(alpha: 0.45)
              : AppColors.border,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                isMe ? Icons.person : Icons.person_outline,
                size: 16,
                color: isMe ? AppColors.blue : AppColors.textSecondary,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Row(
                  children: [
                    Flexible(
                      child: Text(
                        name,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: isMe ? FontWeight.w900 : FontWeight.w700,
                          color: isMe ? AppColors.blue : AppColors.textPrimary,
                        ),
                      ),
                    ),
                    if (isMe) ...[
                      const SizedBox(width: 5),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                        decoration: BoxDecoration(
                          color: AppColors.blue.withValues(alpha: 0.22),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: const Text(
                          'ME',
                          style: TextStyle(
                            fontSize: 9.5,
                            fontWeight: FontWeight.w900,
                            color: AppColors.blue,
                          ),
                        ),
                      ),
                    ],
                    if (isMvp) ...[
                      const SizedBox(width: 5),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                        decoration: BoxDecoration(
                          color: AppColors.gold.withValues(alpha: 0.22),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: const Text(
                          '딜 1위',
                          style: TextStyle(
                            fontSize: 9.5,
                            fontWeight: FontWeight.w900,
                            color: AppColors.gold,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '생존 $survivedMin분',
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              _MiniStatPill(
                label: '킬',
                value: '$kills',
                color: kills > 0 ? AppColors.coral : AppColors.textSecondary,
              ),
              const SizedBox(width: 6),
              _MiniStatPill(
                label: '어시',
                value: '$assists',
                color: assists > 0 ? AppColors.blue : AppColors.textSecondary,
              ),
              const SizedBox(width: 6),
              _MiniStatPill(
                label: '기절',
                value: '$dbnos',
                color: dbnos > 0 ? AppColors.purple : AppColors.textSecondary,
              ),
              const Spacer(),
              Text(
                '${fmtNum(damage)} 딜',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w900,
                  color: isMvp
                      ? AppColors.gold
                      : (damage >= 300 ? AppColors.orange : AppColors.textPrimary),
                ),
              ),
              if (totalSquadDamage > 0) ...[
                const SizedBox(width: 4),
                Text(
                  '($dmgSharePct%)',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: dmgRatio,
              minHeight: 6,
              backgroundColor: AppColors.surface,
              valueColor: AlwaysStoppedAnimation<Color>(barColor.withValues(alpha: 0.85)),
            ),
          ),
        ],
      ),
    );
  }
}

class _ReceiptRow extends StatelessWidget {
  const _ReceiptRow({
    required this.label,
    required this.value,
    required this.valueColor,
  });

  final String label;
  final String value;
  final Color valueColor;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
        ),
        Text(
          value,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w800,
            color: valueColor,
          ),
        ),
      ],
    );
  }
}
