import 'package:flutter/material.dart';

import '../config/economy.dart';
import '../data/mock_data.dart';
import '../models/models.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import '../utils/party_match.dart';
import '../widgets/common.dart';

/// 5.1 실시간 파티 매칭 (op.gg 듀오찾기 스타일)
class PartyScreen extends StatefulWidget {
  const PartyScreen({super.key});

  @override
  State<PartyScreen> createState() => _PartyScreenState();
}

class _PartyScreenState extends State<PartyScreen> {
  String _mode = '전체';
  final Set<String> _tags = {};
  bool _sortByMatch = true;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final isKakao = s.pubgPlatform == PubgPlatform.kakao;
    final list = s.parties.where((p) {
      // 0. 스팀/카카오 서버 완전 분리 (서로 다른 플랫폼 파티는 아예 미노출)
      if (p.platform != s.pubgPlatform) return false;
      // 8. 파티 모집 마감(인원 충원 완료) 시 목록에서 제거하여 숨김 처리
      if (p.isFull) return false;
      if (_mode != '전체' && p.mode != _mode) return false;
      if (_tags.isNotEmpty && !p.tags.any(_tags.contains)) return false;
      return true;
    }).toList();
    if (_sortByMatch) {
      final scores = {for (final p in list) p.id: s.matchFor(p)?.percent ?? 0};
      list.sort((a, b) => scores[b.id]!.compareTo(scores[a.id]!));
    } else {
      list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('파티 찾기'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: TagChip(
              isKakao ? '카카오 서버' : 'Steam 서버',
              color: isKakao
                  ? (AppColors.isDark
                      ? const Color(0xFFFEE500)
                      : const Color(0xFF9E7400))
                  : AppColors.blue,
            ),
          ),
        ],
      ),
      floatingActionButton: s.joinedParty == null
          ? FloatingActionButton.extended(
              onPressed: () => _openCreate(context),
              icon: const Icon(Icons.add),
              label: const Text('파티 모집'),
            )
          : null,
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
        children: [
          AccentCard(
            color: AppColors.teal,
            child: Row(
              children: [
                Icon(Icons.bolt, color: AppColors.teal),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    '파티원과 같은 매치에 참여하면 시간 보상 x${Economy.partyBoosterMultiplier} 부스터!\n(일일 한도는 동일, 매치 API로 파티원 검증)',
                    style: const TextStyle(fontSize: 12.5, height: 1.5),
                  ),
                ),
              ],
            ),
          ),
          if (s.joinedParty != null) ...[
            const SectionTitle('내 파티 & 파티원 목록'),
            _MyPartyCard(party: s.joinedParty!),
            ...s.incomingRequests.map((r) => _RequestCard(p: r)),
          ],
          const SectionTitle('내 매칭 선호'),
          const _PreferencesCard(),
          SectionTitle(
            '모집 중인 파티',
            trailing: SegmentedButton<bool>(
              showSelectedIcon: false,
              style: SegmentedButton.styleFrom(
                visualDensity: VisualDensity.compact,
                textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
              ),
              segments: const [
                ButtonSegment(value: true, label: Text('매칭률순')),
                ButtonSegment(value: false, label: Text('최신순')),
              ],
              selected: {_sortByMatch},
              onSelectionChanged: (v) => setState(() => _sortByMatch = v.first),
            ),
          ),
          // 1줄: 게임 모드 필터 (전체, 듀오, 스쿼드)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final m in ['전체', '듀오', '스쿼드'])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(
                        m,
                        style: TextStyle(
                          fontWeight:
                              _mode == m ? FontWeight.w800 : FontWeight.w500,
                        ),
                      ),
                      selected: _mode == m,
                      selectedColor: AppColors.blue.withValues(alpha: 0.25),
                      onSelected: (_) => setState(() => _mode = m),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          // 2줄: 해시태그 필터 (모드 선택 아래로 완전히 분리 배치)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final t in MockData.partyTags)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: FilterChip(
                      label: Text(
                        t,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: _tags.contains(t)
                              ? FontWeight.w700
                              : FontWeight.w500,
                        ),
                      ),
                      selected: _tags.contains(t),
                      selectedColor: AppColors.purple.withValues(alpha: 0.25),
                      checkmarkColor: AppColors.purple,
                      onSelected: (v) =>
                          setState(() => v ? _tags.add(t) : _tags.remove(t)),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (list.isEmpty)
            Padding(
              padding: EdgeInsets.all(32),
              child: Text(
                '조건에 맞는 모집 중인 파티가 없어요.\n(마감된 파티는 자동으로 숨겨집니다)',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.textSecondary, height: 1.5),
              ),
            ),
          ...list.map(
            (p) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _PartyCard(post: p),
            ),
          ),
        ],
      ),
    );
  }

  void _openCreate(BuildContext context) {
    final s = AppScope.read(context);
    if (!s.ownershipVerified) {
      showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('계정 본인 인증 필요'),
          content: const Text(
            '클린한 파티 환경을 위해 본인 계정 인증이 필요합니다.\n홈 화면에서 [인증 시작]을 누르고 캐주얼 모드를 5분 이상 플레이해 주세요.',
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('확인'),
            ),
          ],
        ),
      );
      return;
    }
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppColors.surface,
      builder: (_) => const SafeArea(child: _CreatePartySheet()),
    );
  }
}

class _PlayerStatsRow extends StatelessWidget {
  const _PlayerStatsRow({required this.p});

  final PlayerStats p;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceAround,
      children: [
        StatColumn(label: '티어', value: p.tier),
        StatColumn(label: 'KDA', value: p.kda.toStringAsFixed(2)),
        StatColumn(label: '평균딜', value: '${p.avgDamage}'),
        StatColumn(label: '20판 평균', value: '#${p.avgRank.toStringAsFixed(1)}'),
      ],
    );
  }
}

/// 파티 목록의 개별 파티 카드 (가시성 및 참가 기능)
class _PartyCard extends StatelessWidget {
  const _PartyCard({required this.post});

  final PartyPost post;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final isJoined = (s.joinedParty?.id == post.id);
    final isMyParty = post.isMine ||
        (s.myStats != null && post.leader.nickname == s.myStats!.nickname);
    final canRequest = s.joinedParty == null && !post.requested && !post.isFull;

    // 4. 내가 속한 파티 가시성 (초록색)
    // 5. 내가 만든 파티 가시성 (골드/오렌지색)
    Color cardBorderColor = AppColors.border;
    Color? cardBgColor;
    double borderWidth = 1.0;

    if (isJoined) {
      cardBorderColor = AppColors.teal;
      cardBgColor = AppColors.teal.withValues(alpha: 0.08);
      borderWidth = 2.0;
    } else if (isMyParty) {
      cardBorderColor = AppColors.gold;
      cardBgColor = AppColors.gold.withValues(alpha: 0.08);
      borderWidth = 2.0;
    }

    return Card(
      color: cardBgColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: cardBorderColor, width: borderWidth),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 상단 가시성 뱃지 표시
            if (isJoined || isMyParty) ...[
              Row(
                children: [
                  if (isJoined)
                    TagChip('🟢 현재 내가 속한 파티', color: AppColors.teal),
                  if (isJoined && isMyParty) const SizedBox(width: 6),
                  if (isMyParty)
                    TagChip('👑 내가 만든 파티 (방장)', color: AppColors.gold),
                ],
              ),
              const SizedBox(height: 10),
            ],
            Row(
              children: [
                TagChip(
                  post.mode,
                  color: post.mode == '듀오' ? AppColors.purple : AppColors.orange,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    post.leader.nickname,
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceHigh,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    '${post.currentMembers}/${post.maxMembers}',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      color: post.isFull ? AppColors.coral : AppColors.teal,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  timeAgo(post.createdAt),
                  style: TextStyle(
                      fontSize: 11, color: AppColors.textSecondary),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (!isJoined && !isMyParty && s.matchFor(post) != null) ...[
              _MatchBar(result: s.matchFor(post)!),
              const SizedBox(height: 12),
            ],
            _PlayerStatsRow(p: post.leader),
            const SizedBox(height: 12),
            Text(post.memo, style: const TextStyle(fontSize: 13)),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Wrap(
                    spacing: 4,
                    runSpacing: 4,
                    children: post.tags.map((t) => TagChip(t)).toList(),
                  ),
                ),
                FilledButton.tonal(
                  style: FilledButton.styleFrom(minimumSize: const Size(0, 36)),
                  onPressed: canRequest ? () => _request(context) : null,
                  child: Text(
                    isJoined
                        ? '참여 중'
                        : isMyParty
                            ? '내 파티'
                            : post.isFull
                                ? '마감'
                                : post.requested
                                    ? '수락 대기'
                                    : s.joinedParty != null
                                        ? '참가불가'
                                        : '참가 요청',
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _request(BuildContext context) async {
    final s = AppScope.read(context);
    if (!s.ownershipVerified) {
      showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('계정 본인 인증 필요'),
          content: const Text(
            '클린한 파티 환경을 위해 본인 계정 인증이 필요합니다.\n홈 화면에서 [인증 시작]을 누르고 캐주얼 모드를 5분 이상 플레이해 주세요.',
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('확인'),
            ),
          ],
        ),
      );
      return;
    }
    final me = s.myStats!;
    final match = s.matchFor(post);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: const Text('참가 요청'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (match != null) ...[
                _MatchSummary(result: match),
                const SizedBox(height: 16),
              ],
              Text(
                '${post.leader.nickname}님에게 아래 정보가 전송돼요.',
                style: TextStyle(color: AppColors.textSecondary),
              ),
              const SizedBox(height: 12),
              Text(me.nickname,
                  style: const TextStyle(fontWeight: FontWeight.w800)),
              const SizedBox(height: 10),
              _PlayerStatsRow(p: me),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('취소')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('요청 보내기')),
        ],
      ),
    );
    if (ok == true) {
      s.requestJoin(post);
      if (context.mounted) {
        showSnack(context, '참가 요청을 보냈어요. 모집자가 수락하면 초대됩니다.');
      }
    }
  }
}

/// 3. 현재 나의 파티원 목록 및 상세 정보 시각화 카드
class _MyPartyCard extends StatelessWidget {
  const _MyPartyCard({required this.party});

  final PartyPost party;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    return Card(
      color: AppColors.teal.withValues(alpha: 0.07),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: AppColors.teal, width: 2),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 상단 파티 정보 및 상태
            Row(
              children: [
                TagChip(
                  party.mode,
                  color:
                      party.mode == '듀오' ? AppColors.purple : AppColors.orange,
                ),
                const SizedBox(width: 8),
                Text(
                  '${party.isMine ? '👑 내가 만든' : '🟢 참여 중인'} 파티',
                  style: const TextStyle(
                      fontWeight: FontWeight.w900, fontSize: 16),
                ),
                const Spacer(),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppColors.teal.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '${party.currentMembers}/${party.maxMembers}명',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      color: AppColors.teal,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              s.boosterActive
                  ? '⚡ 파티 부스터 적용 중! (매치 참여 시 생존시간 보상 x${Economy.partyBoosterMultiplier}배)'
                  : '⏳ 파티원을 기다리는 중... (2명 이상부터 부스터가 발동돼요)',
              style: TextStyle(
                fontSize: 12.5,
                color: s.boosterActive ? AppColors.teal : AppColors.textSecondary,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 16),

            // 파티원 목록 타이틀
            Row(
              children: [
                Icon(Icons.people, size: 18, color: AppColors.teal),
                const SizedBox(width: 6),
                const Text(
                  '현재 나의 파티원 목록',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                ),
                const Spacer(),
                Text(
                  '총 ${party.members.length}명 참여 중',
                  style: TextStyle(
                      fontSize: 12, color: AppColors.textSecondary),
                ),
              ],
            ),
            const SizedBox(height: 10),

            // 3. 파티원 목록 및 상세 정보 타일들
            for (var i = 0; i < party.members.length; i++) ...[
              if (i > 0) Divider(height: 16, color: AppColors.border),
              _PartyMemberTile(
                member: party.members[i],
                isLeader: party.members[i].nickname == party.leader.nickname,
                isMe: party.members[i].nickname == s.myStats?.nickname,
              ),
            ],

            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.coral,
                    side: BorderSide(color: AppColors.coral),
                  ),
                  onPressed: s.leaveParty,
                  icon: const Icon(Icons.exit_to_app, size: 16),
                  label: Text(party.isMine ? '파티 해산' : '파티 나가기'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// 개별 파티원 상세 정보 타일
class _PartyMemberTile extends StatelessWidget {
  const _PartyMemberTile({
    required this.member,
    required this.isLeader,
    required this.isMe,
  });

  final PlayerStats member;
  final bool isLeader;
  final bool isMe;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surfaceHigh.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: isMe
              ? AppColors.teal.withValues(alpha: 0.4)
              : AppColors.border.withValues(alpha: 0.2),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 14,
                backgroundColor: isLeader ? AppColors.gold : AppColors.blue,
                child: Icon(
                  isLeader ? Icons.star : Icons.person,
                  size: 16,
                  color: isLeader
                      ? (AppColors.isDark ? Colors.black : Colors.white)
                      : Colors.white,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Row(
                  children: [
                    Flexible(
                      child: Text(
                        member.nickname,
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 14,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (isMe) ...[
                      const SizedBox(width: 6),
                      TagChip('나', color: AppColors.teal),
                    ],
                    if (isLeader) ...[
                      const SizedBox(width: 6),
                      TagChip('방장', color: AppColors.gold),
                    ],
                  ],
                ),
              ),
              TagChip(member.mainRole, color: AppColors.purple),
            ],
          ),
          const SizedBox(height: 10),
          // 파티원 상세 스탯 행
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              StatColumn(label: '티어', value: member.tier),
              StatColumn(label: 'KDA', value: member.kda.toStringAsFixed(2)),
              StatColumn(label: '평균딜', value: '${member.avgDamage}'),
              StatColumn(
                  label: '탑10 비율',
                  value: '${member.top10Rate.toStringAsFixed(1)}%'),
            ],
          ),
        ],
      ),
    );
  }
}

class _RequestCard extends StatelessWidget {
  const _RequestCard({required this.p});

  final PlayerStats p;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.read(context);
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.person_add, color: AppColors.blue, size: 20),
                  const SizedBox(width: 8),
                  Text(
                    '${p.nickname}님의 참가 요청',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _PlayerStatsRow(p: p),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => s.respondRequest(p, accept: false),
                      child: const Text('거절'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton(
                      onPressed: () => s.respondRequest(p, accept: true),
                      child: const Text('수락 후 초대'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 6. 파티 모집 창 (인원수와 해시태그 분리 및 체크 색상 차별화)
class _CreatePartySheet extends StatefulWidget {
  const _CreatePartySheet();

  @override
  State<_CreatePartySheet> createState() => _CreatePartySheetState();
}

class _CreatePartySheetState extends State<_CreatePartySheet> {
  String _mode = '스쿼드';
  final Set<String> _tags = {'#즐겜'};
  final _memo = TextEditingController();
  bool _prefilled = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_prefilled) return;
    _prefilled = true;
    // 저장해 둔 매칭 선호(모드·태그)로 모집 폼을 미리 채움
    final prefs = AppScope.read(context).partyPreferences;
    if (prefs.mode != PartyPreferences.anyMode) _mode = prefs.mode;
    if (prefs.tags.isNotEmpty) {
      _tags
        ..clear()
        ..addAll(prefs.tags);
    }
  }

  @override
  void dispose() {
    _memo.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        20,
        20,
        20 + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.group_add, color: AppColors.teal),
                const SizedBox(width: 8),
                const Text(
                  '파티 모집하기',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
                ),
                const Spacer(),
                IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // ── [1구역: 인원수(모드) 선택 칸] ──
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.surfaceHigh.withValues(alpha: 0.6),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: AppColors.blue.withValues(alpha: 0.3),
                  width: 1.5,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.people_alt,
                          size: 18, color: AppColors.blue),
                      const SizedBox(width: 6),
                      Text(
                        '1. 모집 인원수 (게임 모드)',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 13.5,
                          color: AppColors.blue,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: _ModeChoiceTile(
                          title: '듀오 (2인)',
                          subtitle: '듀오 팀원 1명 모집',
                          isSelected: _mode == '듀오',
                          activeColor: AppColors.blue, // 인원수 선택은 파란색 체크
                          onTap: () => setState(() => _mode = '듀오'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _ModeChoiceTile(
                          title: '스쿼드 (4인)',
                          subtitle: '스쿼드 팀원 3명 모집',
                          isSelected: _mode == '스쿼드',
                          activeColor: AppColors.blue, // 인원수 선택은 파란색 체크
                          onTap: () => setState(() => _mode = '스쿼드'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // ── [2구역: 플레이 스타일 해시태그 칸 (보라색/퍼플 체크)] ──
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.surfaceHigh.withValues(alpha: 0.6),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: AppColors.purple.withValues(alpha: 0.3),
                  width: 1.5,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.tag, size: 18, color: AppColors.purple),
                      const SizedBox(width: 6),
                      Text(
                        '2. 플레이 스타일 해시태그 (최대 3개)',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 13.5,
                          color: AppColors.purple,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: MockData.partyTags.map((t) {
                      final selected = _tags.contains(t);
                      return FilterChip(
                        label: Text(
                          t,
                          style: TextStyle(
                            color: selected ? Colors.white : AppColors.textPrimary,
                            fontWeight:
                                selected ? FontWeight.w800 : FontWeight.w500,
                          ),
                        ),
                        selected: selected,
                        // 해시태그 선택 체크 색상은 보라색으로 차별화
                        selectedColor: AppColors.purple,
                        checkmarkColor: Colors.white,
                        backgroundColor: AppColors.surface,
                        side: BorderSide(
                          color: selected
                              ? AppColors.purple
                              : AppColors.border.withValues(alpha: 0.5),
                        ),
                        onSelected: (v) {
                          setState(() {
                            if (v) {
                              if (_tags.length < 3) _tags.add(t);
                            } else {
                              _tags.remove(t);
                            }
                          });
                        },
                      );
                    }).toList(),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // ── [3구역: 파티 메모 칸] ──
            TextField(
              controller: _memo,
              maxLength: 40,
              decoration: const InputDecoration(
                labelText: '파티 모집 메모',
                hintText: '예) 에란겔 위주, 브리핑/마이크 필수',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 14),

            FilledButton(
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 14),
                backgroundColor: AppColors.teal,
              ),
              onPressed: () {
                AppScope.read(context).createParty(
                  mode: _mode,
                  tags: _tags.toList(),
                  memo: _memo.text.trim().isEmpty
                      ? '같이 치킨 먹어요!'
                      : _memo.text.trim(),
                );
                Navigator.pop(context);
              },
              child: Text(
                '파티 모집 등록',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: AppColors.isDark ? Colors.black : Colors.white,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 인원수(모드) 선택용 커스텀 타일
class _ModeChoiceTile extends StatelessWidget {
  const _ModeChoiceTile({
    required this.title,
    required this.subtitle,
    required this.isSelected,
    required this.activeColor,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final bool isSelected;
  final Color activeColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
        decoration: BoxDecoration(
          color: isSelected
              ? activeColor.withValues(alpha: 0.2)
              : AppColors.surface,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isSelected ? activeColor : AppColors.border,
            width: isSelected ? 2 : 1,
          ),
        ),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  isSelected
                      ? Icons.radio_button_checked
                      : Icons.radio_button_unchecked,
                  size: 16,
                  color: isSelected ? activeColor : AppColors.textSecondary,
                ),
                const SizedBox(width: 6),
                Text(
                  title,
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 13.5,
                    color: isSelected ? activeColor : AppColors.textPrimary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              subtitle,
              style: TextStyle(
                fontSize: 11,
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ════════════════════════════════════════
// 파티 매칭률 & 내 매칭 선호
// ════════════════════════════════════════

Color _matchColor(int percent) {
  if (percent >= 80) return AppColors.teal;
  if (percent >= 65) return AppColors.blue;
  if (percent >= 45) return AppColors.orange;
  return AppColors.coral;
}

/// 파티 카드에 표시하는 한 줄 매칭률 바
class _MatchBar extends StatelessWidget {
  const _MatchBar({required this.result});

  final PartyMatchResult result;

  @override
  Widget build(BuildContext context) {
    final c = _matchColor(result.percent);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Icon(Icons.auto_awesome, size: 16, color: c),
          const SizedBox(width: 6),
          Text('매칭 ${result.percent}%',
              style: TextStyle(fontWeight: FontWeight.w900, color: c, fontSize: 13)),
          const SizedBox(width: 6),
          Text(result.label,
              style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
          const SizedBox(width: 10),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: LinearProgressIndicator(
                value: result.percent / 100,
                minHeight: 5,
                color: c,
                backgroundColor: AppColors.surfaceHigh,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 참가 요청 팝업 상단의 "약 N% 정도로 잘 맞는 파티예요" + 항목별 근거
class _MatchSummary extends StatelessWidget {
  const _MatchSummary({required this.result});

  final PartyMatchResult result;

  @override
  Widget build(BuildContext context) {
    final c = _matchColor(result.percent);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: c.withValues(alpha: 0.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text.rich(
            TextSpan(
              children: [
                const TextSpan(text: '약 '),
                TextSpan(
                  text: '${result.percent}%',
                  style: TextStyle(color: c, fontWeight: FontWeight.w900, fontSize: 20),
                ),
                const TextSpan(text: ' 정도로 잘 맞는 파티예요'),
              ],
            ),
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
          ),
          const SizedBox(height: 2),
          Text(result.label, style: TextStyle(fontSize: 12, color: c, fontWeight: FontWeight.w700)),
          const SizedBox(height: 10),
          for (final f in result.factors)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                children: [
                  SizedBox(
                    width: 44,
                    child: Text(f.label,
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                  ),
                  SizedBox(
                    width: 56,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(3),
                      child: LinearProgressIndicator(
                        value: f.score,
                        minHeight: 5,
                        color: c,
                        backgroundColor: AppColors.surfaceHigh,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(f.detail,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 11.5, color: AppColors.textSecondary)),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// 저장된 내 매칭 선호 요약 + 설정 버튼
class _PreferencesCard extends StatelessWidget {
  const _PreferencesCard();

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final prefs = s.partyPreferences;
    return AccentCard(
      color: AppColors.purple,
      onTap: () => _openPreferences(context),
      child: Row(
        children: [
          Icon(Icons.tune, color: AppColors.purple),
          const SizedBox(width: 10),
          Expanded(
            child: prefs.isCustomized
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${prefs.mode} · ${prefs.role}',
                          style: const TextStyle(fontWeight: FontWeight.w800)),
                      const SizedBox(height: 6),
                      if (prefs.tags.isEmpty)
                        Text('선호 태그 없음',
                            style: TextStyle(fontSize: 12, color: AppColors.textSecondary))
                      else
                        Wrap(
                          spacing: 4,
                          runSpacing: 4,
                          children: [
                            for (final t in prefs.tags) TagChip(t, color: AppColors.purple),
                          ],
                        ),
                    ],
                  )
                : Text(
                    '선호 모드·태그·포지션을 저장하면\n내 전적과 비교해 잘 맞는 파티를 %로 알려드려요',
                    style: TextStyle(fontSize: 12.5, height: 1.45, color: AppColors.textSecondary),
                  ),
          ),
          const SizedBox(width: 8),
          FilledButton.tonal(
            style: FilledButton.styleFrom(minimumSize: const Size(0, 36)),
            onPressed: () => _openPreferences(context),
            child: Text(prefs.isCustomized ? '수정' : '설정'),
          ),
        ],
      ),
    );
  }

  void _openPreferences(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppColors.surface,
      builder: (_) => const SafeArea(child: _PreferencesSheet()),
    );
  }
}

class _PreferencesSheet extends StatefulWidget {
  const _PreferencesSheet();

  @override
  State<_PreferencesSheet> createState() => _PreferencesSheetState();
}

class _PreferencesSheetState extends State<_PreferencesSheet> {
  late String _mode;
  late String _role;
  late Set<String> _tags;
  bool _loaded = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_loaded) return;
    _loaded = true;
    final prefs = AppScope.read(context).partyPreferences;
    _mode = prefs.mode;
    _role = prefs.role;
    _tags = {...prefs.tags};
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 16, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.tune, color: AppColors.purple),
                const SizedBox(width: 8),
                const Text('내 매칭 선호 설정',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
                const Spacer(),
                IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
            Text('티어·딜량은 내 전적에서 자동으로 반영돼요.',
                style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
            const SizedBox(height: 16),
            const Text('선호 모드', style: TextStyle(fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            SegmentedButton<String>(
              segments: [
                for (final m in PartyPreferences.modes) ButtonSegment(value: m, label: Text(m)),
              ],
              selected: {_mode},
              onSelectionChanged: (v) => setState(() => _mode = v.first),
            ),
            const SizedBox(height: 16),
            const Text('내 주 포지션', style: TextStyle(fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final r in PartyPreferences.roles)
                  ChoiceChip(
                    label: Text(r),
                    selected: _role == r,
                    selectedColor: AppColors.blue.withValues(alpha: 0.3),
                    onSelected: (_) => setState(() => _role = r),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            Text('선호 태그 (최대 ${PartyPreferences.maxTags}개)',
                style: const TextStyle(fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final t in MockData.partyTags)
                  FilterChip(
                    label: Text(t),
                    selected: _tags.contains(t),
                    selectedColor: AppColors.purple.withValues(alpha: 0.3),
                    checkmarkColor: AppColors.purple,
                    onSelected: (v) => setState(() {
                      if (!v) {
                        _tags.remove(t);
                      } else if (_tags.length < PartyPreferences.maxTags) {
                        _tags.add(t);
                      } else {
                        showSnack(context, '태그는 최대 ${PartyPreferences.maxTags}개까지 고를 수 있어요');
                      }
                    }),
                  ),
              ],
            ),
            const SizedBox(height: 20),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: AppColors.purple),
              onPressed: () {
                AppScope.read(context).savePartyPreferences(
                  PartyPreferences(mode: _mode, tags: {..._tags}, role: _role),
                );
                Navigator.pop(context);
                showSnack(context, '매칭 선호를 저장했어요. 파티마다 매칭률이 표시돼요!');
              },
              child: const Text('저장', style: TextStyle(fontWeight: FontWeight.w800)),
            ),
          ],
        ),
      ),
    );
  }
}