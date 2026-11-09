import 'package:flutter/material.dart';

import '../config/economy.dart';
import '../data/mock_data.dart';
import '../models/models.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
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

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final list = s.parties.where((p) {
      if (p.isMine) return false;
      if (_mode != '전체' && p.mode != _mode) return false;
      if (_tags.isNotEmpty && !p.tags.any(_tags.contains)) return false;
      return true;
    }).toList();

    return Scaffold(
      appBar: AppBar(title: const Text('파티 찾기')),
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
                const Icon(Icons.bolt, color: AppColors.teal),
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
            const SectionTitle('내 파티'),
            _MyPartyCard(party: s.joinedParty!),
            ...s.incomingRequests.map((r) => _RequestCard(p: r)),
          ],
          const SectionTitle('모집 중인 파티'),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final m in ['전체', '듀오', '스쿼드'])
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: Text(m),
                      selected: _mode == m,
                      onSelected: (_) => setState(() => _mode = m),
                    ),
                  ),
                const SizedBox(width: 6),
                for (final t in MockData.partyTags)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: FilterChip(
                      label: Text(t),
                      selected: _tags.contains(t),
                      onSelected: (v) => setState(() => v ? _tags.add(t) : _tags.remove(t)),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (list.isEmpty)
            const Padding(
              padding: EdgeInsets.all(32),
              child: Text('조건에 맞는 파티가 없어요',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.textSecondary)),
            ),
          ...list.map((p) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _PartyCard(post: p),
              )),
        ],
      ),
    );
  }

  void _openCreate(BuildContext context) {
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

class _PartyCard extends StatelessWidget {
  const _PartyCard({required this.post});

  final PartyPost post;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final canRequest = s.joinedParty == null && !post.requested && !post.isFull;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                TagChip(post.mode, color: post.mode == '듀오' ? AppColors.purple : AppColors.orange),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(post.leader.nickname,
                      style: const TextStyle(fontWeight: FontWeight.w800)),
                ),
                Text('${post.currentMembers}/${post.maxMembers}',
                    style: const TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(width: 8),
                Text(timeAgo(post.createdAt),
                    style: const TextStyle(fontSize: 11, color: AppColors.textSecondary)),
              ],
            ),
            const SizedBox(height: 12),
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
                  child: Text(post.isFull
                      ? '마감'
                      : post.requested
                          ? (s.joinedParty == post ? '참여 중' : '수락 대기')
                          : '참가 요청'),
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
    final me = s.myStats!;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: const Text('참가 요청'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${post.leader.nickname}님에게 아래 정보가 전송돼요.',
                style: const TextStyle(color: AppColors.textSecondary)),
            const SizedBox(height: 16),
            Text(me.nickname, style: const TextStyle(fontWeight: FontWeight.w800)),
            const SizedBox(height: 10),
            _PlayerStatsRow(p: me),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('취소')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('요청 보내기')),
        ],
      ),
    );
    if (ok == true) {
      s.requestJoin(post);
      if (context.mounted) showSnack(context, '참가 요청을 보냈어요. 모집자가 수락하면 초대됩니다.');
    }
  }
}

class _MyPartyCard extends StatelessWidget {
  const _MyPartyCard({required this.party});

  final PartyPost party;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    return AccentCard(
      color: s.boosterActive ? AppColors.teal : AppColors.blue,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('${party.isMine ? '내가 모집한' : '참여한'} ${party.mode} 파티',
                  style: const TextStyle(fontWeight: FontWeight.w800)),
              const Spacer(),
              Text('${party.currentMembers}/${party.maxMembers}명'),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            s.boosterActive
                ? '부스터 준비 완료! 같은 매치에 참여하면 시간 보상이 빨라져요.'
                : '파티원을 기다리는 중... (2명 이상부터 부스터)',
            style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
          ),
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerRight,
            child: OutlinedButton(
              onPressed: s.leaveParty,
              child: Text(party.isMine ? '모집 종료' : '파티 나가기'),
            ),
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
                  const Icon(Icons.person_add, color: AppColors.blue, size: 20),
                  const SizedBox(width: 8),
                  Text('${p.nickname}님의 참가 요청',
                      style: const TextStyle(fontWeight: FontWeight.w700)),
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

class _CreatePartySheet extends StatefulWidget {
  const _CreatePartySheet();

  @override
  State<_CreatePartySheet> createState() => _CreatePartySheetState();
}

class _CreatePartySheetState extends State<_CreatePartySheet> {
  String _mode = '스쿼드';
  final Set<String> _tags = {'#즐겜'};
  final _memo = TextEditingController();

  @override
  void dispose() {
    _memo.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('파티 모집하기',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
          const SizedBox(height: 16),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: '듀오', label: Text('듀오')),
              ButtonSegment(value: '스쿼드', label: Text('스쿼드')),
            ],
            selected: {_mode},
            onSelectionChanged: (v) => setState(() => _mode = v.first),
          ),
          const SizedBox(height: 16),
          const Text('태그', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: MockData.partyTags
                .map((t) => FilterChip(
                      label: Text(t),
                      selected: _tags.contains(t),
                      onSelected: (v) => setState(() => v ? _tags.add(t) : _tags.remove(t)),
                    ))
                .toList(),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _memo,
            maxLength: 40,
            decoration: const InputDecoration(labelText: '메모', hintText: '예) 에란겔 위주, 마이크 필수'),
          ),
          const SizedBox(height: 8),
          FilledButton(
            onPressed: () {
              AppScope.read(context).createParty(
                mode: _mode,
                tags: _tags.toList(),
                memo: _memo.text.trim().isEmpty ? '같이 치킨 먹어요!' : _memo.text.trim(),
              );
              Navigator.pop(context);
            },
            child: const Text('모집 시작'),
          ),
        ],
      ),
    );
  }
}
