import 'package:flutter/material.dart';

import '../config/economy.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('내 정보')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  const CircleAvatar(
                    radius: 28,
                    backgroundColor: AppColors.purple,
                    child: Icon(Icons.person, color: Colors.white, size: 30),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(s.userName ?? '',
                            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                        Text(_maskPhone(s.phone ?? ''),
                            style: const TextStyle(color: AppColors.textSecondary)),
                      ],
                    ),
                  ),
                  const TagChip('본인인증 완료', color: AppColors.teal),
                ],
              ),
            ),
          ),
          const SectionTitle('연결된 계정'),
          _LinkedTile(
            icon: Icons.videogame_asset,
            color: AppColors.blue,
            title: 'Steam',
            subtitle: '${s.steamName} · ${s.steamId}',
            linked: true,
          ),
          const SizedBox(height: 8),
          _LinkedTile(
            icon: Icons.sports_esports,
            color: AppColors.orange,
            title: 'PUBG: BATTLEGROUNDS',
            subtitle: s.pubgNickname ?? '',
            linked: true,
          ),
          const SizedBox(height: 8),
          const _LinkedTile(
            icon: Icons.gps_fixed,
            color: AppColors.coral,
            title: 'VALORANT (Riot)',
            subtitle: '추후 지원 예정',
            linked: false,
          ),
          const SectionTitle('이코노미 파라미터 (가정값)'),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                children: [
                  _param('일일 상자 한도', '${Economy.dailyBoxCap}개'),
                  _param('시간 보상', '${Economy.minutesPerBox}분당 1개'),
                  _param('일반 상자 포인트', '${Economy.normalBoxMin}~${Economy.normalBoxMax}P'),
                  _param('황금상자 드롭률', '${(Economy.goldenDropRate * 100).round()}%'),
                  _param('황금상자 포인트', '${Economy.goldenBoxMin}~${Economy.goldenBoxMax}P'),
                  _param('일반 상자 팝업 광고 확률', '${(Economy.popupAdChance * 100).round()}%'),
                  _param('보너스 광고 제안', '${Economy.adOfferEvery}회 개봉마다'),
                  _param('파티 부스터', 'x${Economy.partyBoosterMultiplier}'),
                  _param('최소 매치 시간', '${Economy.minMatchMinutes}분'),
                  _param('보상율', '${(Economy.rewardRate * 100).round()}%'),
                ],
              ),
            ),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(4, 6, 4, 0),
            child: Text('lib/config/economy.dart 에서 수정할 수 있어요.',
                style: TextStyle(fontSize: 11, color: AppColors.textSecondary)),
          ),
          const SectionTitle('데모 도구'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton(onPressed: () => s.debugAddBoxes(5), child: const Text('상자 +5')),
              OutlinedButton(onPressed: () => s.debugAddPoints(5000), child: const Text('포인트 +5,000')),
              OutlinedButton(onPressed: s.debugGiveTicket, child: const Text('룰렛 티켓 +1')),
              OutlinedButton(onPressed: s.debugResetDaily, child: const Text('하루 경과')),
            ],
          ),
        ],
      ),
    );
  }

  static String _maskPhone(String p) =>
      p.length < 8 ? p : '${p.substring(0, 3)}-****-${p.substring(p.length - 4)}';

  Widget _param(String k, String v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(
          children: [
            Text(k, style: const TextStyle(color: AppColors.textSecondary)),
            const Spacer(),
            Text(v, style: const TextStyle(fontWeight: FontWeight.w700)),
          ],
        ),
      );
}

class _LinkedTile extends StatelessWidget {
  const _LinkedTile({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.linked,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final bool linked;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        leading: Icon(icon, color: linked ? color : AppColors.border),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text(subtitle,
            style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
        trailing: linked
            ? const Icon(Icons.check_circle, color: AppColors.teal)
            : const TagChip('준비 중', color: AppColors.textSecondary),
      ),
    );
  }
}
