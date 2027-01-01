import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

import '../config/economy.dart';
import '../data/legal_content.dart';
import '../models/models.dart';
import '../services/fcm_service.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import '../utils/reset_cycle.dart';
import '../widgets/common.dart';
import '../widgets/legal_sheet.dart';
import 'admin_screen.dart';
import 'point_history_screen.dart';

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
                  CircleAvatar(
                    radius: 28,
                    backgroundColor: AppColors.purple,
                    child: const Icon(Icons.person, color: Colors.white, size: 30),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(s.userName ?? '',
                            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                        Text(_maskPhone(s.phone ?? ''),
                            style: TextStyle(color: AppColors.textSecondary)),
                      ],
                    ),
                  ),
                  TagChip('본인인증 완료', color: AppColors.teal),
                ],
              ),
            ),
          ),
          const SectionTitle('포인트 & 활동'),
          Card(
            clipBehavior: Clip.antiAlias,
            child: ListTile(
              leading: const PointCoinIcon(size: 26),
              title: const Text(
                '포인트 적립·사용 내역',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
              ),
              subtitle: Text(
                '보유 ${fmtNum(s.points)} P · 최근 기록 ${s.logs.length}건',
                style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
              ),
              trailing:
                  Icon(Icons.chevron_right, color: AppColors.textSecondary),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const PointHistoryScreen(),
                ),
              ),
            ),
          ),
          const SectionTitle('앱 설정'),
          Card(
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                SwitchListTile(
                  secondary: Icon(
                    s.isDarkMode ? Icons.dark_mode_rounded : Icons.light_mode_rounded,
                    color: s.isDarkMode ? AppColors.purple : AppColors.orange,
                  ),
                  title: const Text(
                    '다크 모드',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                  ),
                  subtitle: Text(
                    s.isDarkMode
                        ? '어두운 다크 네이비 테마 사용 중'
                        : '밝은 화이트 모드(기본) 사용 중',
                    style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
                  ),
                  value: s.isDarkMode,
                  onChanged: (v) => s.setDarkMode(v),
                ),
                Divider(height: 1, indent: 16, endIndent: 16, color: AppColors.border),
                SwitchListTile(
                  secondary: Icon(
                    s.pushEnabled
                        ? Icons.notifications_active_rounded
                        : Icons.notifications_off_outlined,
                    color: s.pushEnabled ? AppColors.teal : AppColors.textSecondary,
                  ),
                  title: const Text(
                    '푸시 알림',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                  ),
                  subtitle: Text(
                    s.pushEnabled
                        ? '매치 정산 · 보급상자 · 상품권 발급 알림 수신 중'
                        : '모든 푸시 알림이 꺼져 있습니다',
                    style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
                  ),
                  value: s.pushEnabled,
                  onChanged: (v) => s.setPushEnabled(v),
                ),
                Divider(height: 1, indent: 16, endIndent: 16, color: AppColors.border),
                SwitchListTile(
                  secondary: Icon(
                    s.alarmPopupEnabled
                        ? Icons.mark_chat_unread_outlined
                        : Icons.notifications_paused_outlined,
                    color: (s.pushEnabled && s.alarmPopupEnabled)
                        ? AppColors.blue
                        : AppColors.textSecondary,
                  ),
                  title: const Text(
                    '알람 팝업',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                  ),
                  subtitle: Text(
                    !s.pushEnabled
                        ? '푸시 알림이 꺼져 있어 비활성화됨'
                        : (s.alarmPopupEnabled
                            ? '앱 내 상단 팝업 및 헤드업 알림 표시'
                            : '상단 팝업 없이 조용히 알림만 저장'),
                    style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
                  ),
                  value: s.alarmPopupEnabled,
                  onChanged: s.pushEnabled ? (v) => s.setAlarmPopupEnabled(v) : null,
                ),
                Divider(height: 1, indent: 16, endIndent: 16, color: AppColors.border),
                SwitchListTile(
                  secondary: Icon(
                    s.alarmVibrationEnabled
                        ? Icons.vibration_rounded
                        : Icons.smartphone_rounded,
                    color: (s.pushEnabled && s.alarmVibrationEnabled)
                        ? AppColors.gold
                        : AppColors.textSecondary,
                  ),
                  title: const Text(
                    '진동 알람',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                  ),
                  subtitle: Text(
                    !s.pushEnabled
                        ? '푸시 알림이 꺼져 있어 비활성화됨'
                        : (s.alarmVibrationEnabled
                            ? '알림 수신 시 진동 울림 사용 중'
                            : '진동 알람 꺼짐 (무진동)'),
                    style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
                  ),
                  value: s.alarmVibrationEnabled,
                  onChanged:
                      s.pushEnabled ? (v) => s.setAlarmVibrationEnabled(v) : null,
                ),
                Divider(height: 1, indent: 16, endIndent: 16, color: AppColors.border),
                ListTile(
                  leading: Icon(Icons.campaign_outlined, color: AppColors.purple),
                  title: const Text(
                    '알림 미리보기',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                  ),
                  subtitle: Text(
                    '현재 알람 팝업·진동 설정으로 테스트 알림 확인',
                    style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
                  ),
                  trailing: Icon(Icons.chevron_right, color: AppColors.textSecondary),
                  onTap: () {
                    if (!s.pushEnabled) {
                      showSnack(context, '🔕 푸시 알림이 꺼져 있어 테스트 알림이 표시되지 않습니다.');
                      return;
                    }
                    FcmService.emitTestAlarm();
                    if (!s.alarmPopupEnabled) {
                      showSnack(
                        context,
                        s.alarmVibrationEnabled
                            ? '📳 알람 팝업 꺼짐 · 진동 알람만 실행되었어요.'
                            : '🔕 알람 팝업과 진동이 모두 꺼져 있습니다.',
                      );
                    }
                  },
                ),
              ],
            ),
          ),
          const SectionTitle('연결된 계정 (배틀그라운드 집중)'),
          _LinkedTile(
            icon: s.pubgPlatform == PubgPlatform.kakao
                ? Icons.chat_bubble_rounded
                : Icons.videogame_asset,
            color: s.pubgPlatform == PubgPlatform.kakao
                ? (AppColors.isDark
                    ? const Color(0xFFFEE500)
                    : const Color(0xFF9E7400))
                : AppColors.blue,
            title: s.pubgPlatform == PubgPlatform.kakao
                ? '카카오 배틀그라운드'
                : 'Steam (OpenID 2.0)',
            subtitle: s.pubgPlatform == PubgPlatform.kakao
                ? '${s.kakaoName ?? "카카오 플레이어"} · 카카오 샤드(kakao)'
                : '${s.steamName} · ${s.steamId}',
            badgeText: '연동됨',
            badgeColor: AppColors.teal,
          ),
          const SizedBox(height: 8),
          _LinkedTile(
            icon: Icons.sports_esports,
            color: AppColors.orange,
            title: 'PUBG: BATTLEGROUNDS',
            subtitle: s.ownershipVerified
                ? '${s.pubgNickname ?? ''} · 캐주얼 모드 5분 인증 완료 (모든 기능 활성화)'
                : '${s.pubgNickname ?? ''} · 캐주얼 모드 5분 인증 대기 중 (적립·파티 제한)',
            badgeText: s.ownershipVerified ? '정식 인증' : '미인증',
            badgeColor: s.ownershipVerified ? AppColors.teal : AppColors.orange,
          ),
          const SectionTitle('이코노미 파라미터 (흑자 개편안)'),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                children: [
                  _param('일일 플레이시간 보상 한도', '기본 ${Economy.dailyPlayMinutesCap}분 (광고 시 +${Economy.dailyExtraPlayMinutesBonus}분 × 최대 ${Economy.dailyExtraPlayMinutesMaxCount}회 = ${Economy.dailyPlayMinutesCap + Economy.dailyExtraPlayMinutesMaxTotal}분)'),
                  _param('일일 미션 8종 상자', '총 ${Economy.dailyMissionTotalBoxes}개'),
                  _param('주간 미션 7종 상자', '총 ${Economy.weeklyMissionTotalBoxes}개'),
                  _param('상자 유효기간', '받은 후 ${Economy.boxLifetime.inHours}시간 (개별 소멸)'),
                  _param('일일 미션 초기화', ResetCycle.dailyLabel),
                  _param('주간 미션 초기화', ResetCycle.weeklyLabel),
                  _param('보급상자 포인트', '${Economy.normalBoxMin}~${Economy.normalBoxMax}P (평균 2.0P)'),
                  _param('보급상자 팝업 광고 확률', '${(Economy.popupAdChance * 100).round()}%'),
                  _param('선택형 보너스 광고 제안', '매 개봉 시 ${(Economy.adOfferChance * 100).round()}% (+${Economy.adOfferReward}P)'),
                  _param('비밀의 방 열쇠 드롭률 · 보상', '${(Economy.goldenDropRate * 100).round()}% · ${Economy.goldenBoxMin}~${Economy.goldenBoxMax}P'),
                  _param('일일 출석 룰렛', '${Economy.dailyRouletteRewards.first}~${fmtNum(Economy.dailyRouletteRewards.last)}P (평균 4.46P)'),
                  _param('특별 룰렛 티켓 드롭', '연속 ${Economy.minStreakForSpecialTicket}일+ 시 ${(Economy.specialTicketDropRate * 100).round()}% 확률'),
                  _param('특별 룰렛 포인트', '${Economy.specialRouletteRewards.first}~${fmtNum(Economy.specialRouletteRewards.last)}P (평균 19.64P)'),
                  _param('파티 부스터', 'x${Economy.partyBoosterMultiplier}'),
                  _param('최소 생존 시간', '${Economy.minMatchMinutes}분 (캐주얼 본인인증 5분)'),
                  _param('보상율', '${(Economy.rewardRate * 100).round()}%'),
                ],
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(4, 6, 4, 0),
            child: Text('lib/config/economy.dart 에서 수정할 수 있어요.',
                style: TextStyle(fontSize: 11, color: AppColors.textSecondary)),
          ),
          const SectionTitle('약관 및 정책 (P1-14)'),
          Card(
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                ListTile(
                  leading: Icon(Icons.description_outlined, color: AppColors.blue),
                  title: const Text('서비스 이용약관', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                  subtitle: Text('제정일자: 2026년 11월 30일 · 보상 적립 및 교환 정책', style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                  trailing: Icon(Icons.chevron_right, color: AppColors.textSecondary),
                  onTap: () => showLegalSheet(context, initialIsPrivacy: false),
                ),
                Divider(height: 1, indent: 16, endIndent: 16, color: AppColors.border),
                ListTile(
                  leading: Icon(Icons.privacy_tip_outlined, color: AppColors.teal),
                  title: const Text('개인정보 처리방침', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                  subtitle: Text('수집 항목, 보유 기간, 파기 절차 및 권리 안내', style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                  trailing: Icon(Icons.chevron_right, color: AppColors.textSecondary),
                  onTap: () => showLegalSheet(context, initialIsPrivacy: true),
                ),
                Divider(height: 1, indent: 16, endIndent: 16, color: AppColors.border),
                Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.info_outline, size: 16, color: AppColors.textSecondary),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          LegalContent.disclaimer,
                          style: TextStyle(fontSize: 11, height: 1.45, color: AppColors.textSecondary),
                        ),
                      ),
                    ],
                  ),
                ),
                Divider(height: 1, color: AppColors.border),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('앱 버전', style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                      Text(LegalContent.appVersion, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.textPrimary)),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SectionTitle('계정 관리 (P2-12)'),
          Card(
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                ListTile(
                  leading: Icon(Icons.logout, color: AppColors.textSecondary),
                  title: const Text('로그아웃', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                  subtitle: Text('현재 기기에서 세션을 종료하고 가입 화면으로 이동', style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                  trailing: Icon(Icons.chevron_right, color: AppColors.textSecondary),
                  onTap: () => _confirmLogout(context, s),
                ),
                Divider(height: 1, indent: 16, endIndent: 16, color: AppColors.border),
                ListTile(
                  leading: const Icon(Icons.person_remove_outlined, color: Colors.redAccent),
                  title: const Text('회원 탈퇴', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: Colors.redAccent)),
                  subtitle: Text('계정 및 모든 적립 포인트·상자·전적 영구 삭제 (복구 불가)', style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                  trailing: const Icon(Icons.chevron_right, color: Colors.redAccent),
                  onTap: () => _confirmDeleteAccount(context, s),
                ),
              ],
            ),
          ),
          const SectionTitle('데모 도구'),
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.coral,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: () {
                  unawaited(s.debugResetAllProgress());
                  showSnack(
                    context,
                    '🔄 [데모] 미션·플레이시간 구간·룰렛·퀴즈 진행도가 모두 초기화되었어요! (포인트·상자 유지)',
                  );
                },
                icon: const Icon(Icons.restart_alt_rounded, size: 19),
                label: const Text(
                  '전체 진행도 한번에 초기화 (미션·시간·룰렛·퀴즈)',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
                ),
              ),
            ),
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.tonalIcon(
                style: FilledButton.styleFrom(
                  backgroundColor: s.ownershipVerified
                      ? AppColors.teal.withValues(alpha: 0.25)
                      : AppColors.orange.withValues(alpha: 0.25),
                ),
                onPressed: () {
                  s.debugToggleOwnership();
                  showSnack(
                    context,
                    s.ownershipVerified
                        ? '✅ 인증 유저로 전환되었습니다! (상자 적립 및 파티 기능 오픈)'
                        : '🔒 미인증 유저로 전환되었습니다. (적립·파티 잠금)',
                  );
                },
                icon: Icon(
                  s.ownershipVerified ? Icons.verified : Icons.lock_clock,
                  size: 16,
                  color: s.ownershipVerified ? AppColors.teal : AppColors.orange,
                ),
                label: Text(
                  s.ownershipVerified ? '인증 유저 (미인증으로 전환)' : '미인증 유저 (인증으로 전환)',
                  style: TextStyle(
                    color: s.ownershipVerified ? AppColors.teal : AppColors.orange,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              OutlinedButton.icon(
                onPressed: () {
                  s.debugSimulateCasualMatchPass();
                  showSnack(context, '⚡ [데모] 캐주얼 5분 매치 감지 완료 -> 정식 인증 승격!');
                },
                icon: Icon(Icons.flash_on, size: 16, color: AppColors.teal),
                label: const Text('캐주얼 5분 매치 감지 완료'),
              ),
              OutlinedButton.icon(
                onPressed: () {
                  s.debugAddPlayMinutes(15);
                  showSnack(context, '⏱ [데모] 오늘 플레이시간 +15분이 누적되었어요.');
                },
                icon: Icon(Icons.timer_outlined, size: 16, color: AppColors.teal),
                label: const Text('플레이시간 +15분'),
              ),
              OutlinedButton(onPressed: () => s.debugAddBoxes(5), child: const Text('보급상자 +5')),
              OutlinedButton.icon(
                onPressed: () {
                  s.debugAddGoldenBoxes(1);
                  showSnack(context, '🔑 [데모] 비밀의 방 열쇠 +1개가 지급되었어요.');
                },
                icon: Icon(Icons.vpn_key_rounded, size: 16, color: AppColors.gold),
                label: const Text('비밀의 방 열쇠 +1'),
              ),
              OutlinedButton(onPressed: s.debugCompleteAllMissions, child: const Text('일일 미션 전체 달성')),
              OutlinedButton(onPressed: s.debugCompleteWeeklyMissions, child: const Text('주간 미션 전체 달성')),
              OutlinedButton(onPressed: () => s.debugAddPoints(5000), child: const Text('포인트 +5,000')),
              OutlinedButton(onPressed: s.debugSetStreak3, child: const Text('연속출석 3일 세팅')),
              OutlinedButton(onPressed: s.debugGiveTicket, child: const Text('특별 티켓 +1')),
              OutlinedButton(onPressed: () => s.debugAdvanceTime(const Duration(hours: 24)), child: const Text('24시간 경과 (상자 소멸)')),
              OutlinedButton(onPressed: s.debugResetDaily, child: const Text('하루 경과 (06:00 초기화)')),
              OutlinedButton(onPressed: s.debugResetWeekly, child: const Text('주간 초기화로 이동')),
              OutlinedButton.icon(
                onPressed: s.debugLogout,
                icon: const Icon(Icons.logout, size: 16),
                label: const Text('🚪 로그아웃 (온보딩 재실행)'),
              ),
              FilledButton.tonalIcon(
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.teal.withValues(alpha: 0.2),
                ),
                onPressed: () => _checkFirebaseConnection(context),
                icon: Icon(Icons.cloud_done, size: 16, color: AppColors.teal),
                label: Text('🔥 Firebase 연동 확인',
                    style: TextStyle(
                        color: AppColors.teal, fontWeight: FontWeight.w700)),
              ),
              if (s.isAdmin)
                FilledButton.tonalIcon(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.purple.withValues(alpha: 0.22),
                  ),
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const AdminScreen(),
                      ),
                    );
                  },
                  icon: Icon(
                    Icons.admin_panel_settings,
                    size: 16,
                    color: AppColors.purple,
                  ),
                  label: Text(
                    '운영자 어드민 (P1-13)',
                    style: TextStyle(
                      color: AppColors.purple,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  /// Firebase 실제 연동 상태를 확인하는 진단 팝업
  static Future<void> _checkFirebaseConnection(BuildContext context) async {
    String statusMessage;
    bool isConnected = false;

    try {
      final app = Firebase.app();
      final auth = FirebaseAuth.instance;
      final currentUser = auth.currentUser;
      final appState = AppScope.read(context);

      isConnected = true;

      String authStatus;
      if (currentUser == null) {
        authStatus = '❌ 미로그인 (게스트)\n'
            '   → 온보딩에서 인증번호를 완료하면 Firebase에 로그인됩니다.\n'
            '   → "익명 로그인" 또는 "전화번호 인증"이 콘솔에 활성화되어 있어야 합니다.';
      } else if (currentUser.isAnonymous) {
        authStatus = '✅ 익명 로그인됨 (개발/테스트 모드)\n'
            '   UID: ${currentUser.uid}';
      } else {
        authStatus = '✅ 전화번호 인증 로그인됨\n'
            '   UID: ${currentUser.uid}\n'
            '   전화: ${currentUser.phoneNumber ?? "(없음)"}';
      }

      statusMessage = '✅ Firebase 연결 성공!\n\n'
          '• 프로젝트 ID: ${app.options.projectId}\n'
          '• 앱 내부 인증: ${appState.phoneVerified ? "완료 (${appState.userName})" : "미완료"}\n\n'
          '• $authStatus';
    } catch (e) {
      statusMessage = '⚠️ Firebase가 아직 완전히 연결되지 않았습니다.\n\n'
          '사유: $e\n\n'
          '팁: flutterfire configure 명령어를 실행했는지, 또는 설정 파일(google-services.json 등)이 올바른 위치에 있는지 확인해주세요.';
    }

    if (context.mounted) {
      showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: AppColors.surface,
          title: Row(
            children: [
              Icon(
                isConnected ? Icons.check_circle : Icons.warning_amber_rounded,
                color: isConnected ? AppColors.teal : AppColors.orange,
              ),
              const SizedBox(width: 8),
              const Text('Firebase 연결 상태'),
            ],
          ),
          content: Text(
            statusMessage,
            style: const TextStyle(height: 1.5, fontSize: 13.5),
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('확인'),
            ),
          ],
        ),
      );
    }
  }

  /// 로그아웃 확인 팝업
  static Future<void> _confirmLogout(BuildContext context, AppState s) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: const Text('로그아웃'),
        content: const Text(
          '현재 기기에서 로그아웃하시겠습니까?\n온보딩 첫 화면으로 이동합니다.',
          style: TextStyle(height: 1.5, fontSize: 13.5),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('취소', style: TextStyle(color: AppColors.textSecondary)),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('로그아웃'),
          ),
        ],
      ),
    );

    if (confirmed == true && context.mounted) {
      showSnack(context, '로그아웃되었습니다.');
      await s.debugLogout();
    }
  }

  /// 회원 탈퇴 확인 다이얼로그 (P2-12 스토어 필수 요건)
  static Future<void> _confirmDeleteAccount(BuildContext context, AppState s) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: const Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: Colors.redAccent),
            SizedBox(width: 8),
            Text('정말 탈퇴하시겠습니까?'),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.redAccent.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.redAccent.withValues(alpha: 0.3)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '• 보유 포인트: ${fmtNum(s.points)} P',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '• 보유 아이템: 보급상자 ${s.normalBoxes}개 / 비밀의 방 열쇠 ${s.goldenBoxes}개',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Text(
              '⚠️ 탈퇴 시 유의사항:\n'
              '1. 적립된 모든 포인트와 보급상자·열쇠는 즉시 소멸되며 복구할 수 없습니다.\n'
              '2. 배틀그라운드 연동 정보 및 전적 기록이 영구히 삭제됩니다.\n'
              '3. 구글 플레이/앱스토어 정책에 따라 계정 정보가 즉시 완전 파기됩니다.',
              style: TextStyle(
                fontSize: 12,
                height: 1.5,
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('취소', style: TextStyle(color: AppColors.textSecondary)),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Colors.redAccent,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('영구 탈퇴하기'),
          ),
        ],
      ),
    );

    if (confirmed == true && context.mounted) {
      showSnack(context, '회원 탈퇴가 완료되었습니다. 이용해 주셔서 감사합니다.');
      await s.deleteAccount();
    }
  }

  static String _maskPhone(String p) =>
      p.length < 8 ? p : '${p.substring(0, 3)}-****-${p.substring(p.length - 4)}';

  Widget _param(String k, String v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(
          children: [
            Text(k, style: TextStyle(color: AppColors.textSecondary)),
            const SizedBox(width: 12),
            Expanded(
              child: Text(v,
                  textAlign: TextAlign.end,
                  style: const TextStyle(fontWeight: FontWeight.w700)),
            ),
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
    required this.badgeText,
    required this.badgeColor,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final String badgeText;
  final Color badgeColor;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        leading: Icon(icon, color: color),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text(subtitle,
            style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
        trailing: TagChip(badgeText, color: badgeColor),
      ),
    );
  }
}
