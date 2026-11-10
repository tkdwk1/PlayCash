import 'package:flutter/material.dart';

import '../models/models.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import '../widgets/common.dart';

class MatchesScreen extends StatelessWidget {
  const MatchesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final st = s.myStats;
    return Scaffold(
      appBar: AppBar(title: const Text('매치 기록')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          if (st != null)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const CircleAvatar(
                          backgroundColor: AppColors.orange,
                          child: Icon(Icons.person, color: Colors.white),
                        ),
                        const SizedBox(width: 12),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(st.nickname,
                                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                            Text('스쿼드 FPP · ${st.tier}',
                                style: const TextStyle(color: AppColors.textSecondary, fontSize: 12)),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: [
                        StatColumn(label: 'KDA', value: st.kda.toStringAsFixed(2)),
                        StatColumn(label: '평균 딜량', value: '${st.avgDamage}'),
                        StatColumn(label: '최근 20판 평균', value: '#${st.avgRank.toStringAsFixed(1)}'),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          const SectionTitle('감지된 매치'),
          if (s.matches.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 40),
              child: Column(
                children: [
                  Icon(Icons.sports_esports, size: 48, color: AppColors.border),
                  SizedBox(height: 12),
                  Text('아직 감지된 매치가 없어요.\n홈에서 "게임 시작 감지"로 체험해보세요.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppColors.textSecondary, height: 1.5)),
                ],
              ),
            ),
          ...s.matches.map((m) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _MatchTile(m: m),
              )),
        ],
      ),
    );
  }
}

class _MatchTile extends StatelessWidget {
  const _MatchTile({required this.m});

  final MatchRecord m;

  @override
  Widget build(BuildContext context) {
    final color = m.rank == 1
        ? AppColors.gold
        : m.rank <= 10
            ? AppColors.teal
            : AppColors.textSecondary;
    return AccentCard(
      color: color,
      child: Row(
        children: [
          SizedBox(
            width: 56,
            child: Column(
              children: [
                Text('#${m.rank}',
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: color)),
                Text('/${m.totalTeams}',
                    style: const TextStyle(fontSize: 11, color: AppColors.textSecondary)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text('${m.map} · ${m.mode}',
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                    if (m.partyVerified) ...[
                      const SizedBox(width: 6),
                      const TagChip('파티 검증', color: AppColors.teal),
                    ],
                  ],
                ),
                const SizedBox(height: 4),
                Text('${m.kills}킬 · 딜량 ${m.damage} · 생존 ${m.survived.inMinutes}분',
                    style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                Text(fmtTime(m.playedAt),
                    style: const TextStyle(fontSize: 11, color: AppColors.textSecondary)),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Row(
                children: [
                  const Icon(Icons.inventory_2, size: 16, color: AppColors.blue),
                  const SizedBox(width: 4),
                  Text('+${m.boxesAwarded}',
                      style: const TextStyle(fontWeight: FontWeight.w800)),
                ],
              ),
              if (m.rejectReason != null)
                const Text('보상 제외', style: TextStyle(fontSize: 11, color: AppColors.coral)),
            ],
          ),
        ],
      ),
    );
  }
}
