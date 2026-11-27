import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/models.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import 'steam_auth_dialog.dart';

/// 가입 흐름: 본인인증(1인 1계정) → 스팀 로그인 → PUBG 닉네임 연결/소유 검증
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  int _step = 0; // 0 소개, 1 본인인증, 2 스팀, 3 PUBG

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final step = _step == 0
        ? 0
        : !s.phoneVerified
            ? 1
            : !s.isPlatformLinked
                ? 2
                : 3;

    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 14, 24, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _DemoOnboardingBar(
                step: step,
                onSkipStep: () {
                  if (step == 0) {
                    setState(() => _step = 1);
                  } else {
                    s.debugSkipCurrentOnboardingStep();
                  }
                },
                onSkipAll: s.debugSkipOnboarding,
              ),
              if (step > 0) ...[
                const SizedBox(height: 12),
                _StepIndicator(current: step),
              ],
              Expanded(
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 300),
                  child: switch (step) {
                    0 => _Intro(onStart: () => setState(() => _step = 1)),
                    1 => const _PhoneStep(),
                    2 => const _PlatformAuthStep(),
                    _ => const _PubgStep(),
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 테스트 편의용 온보딩 데모 스킵 바 (모든 가입 단계 상단에 표시)
class _DemoOnboardingBar extends StatelessWidget {
  const _DemoOnboardingBar({
    required this.step,
    required this.onSkipStep,
    required this.onSkipAll,
  });

  final int step;
  final VoidCallback onSkipStep;
  final VoidCallback onSkipAll;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.surfaceHigh,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.teal.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          const Icon(Icons.bolt_rounded, size: 16, color: AppColors.teal),
          const SizedBox(width: 4),
          const Text(
            '데모 도구',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: AppColors.teal,
            ),
          ),
          const Spacer(),
          if (step > 0) ...[
            TextButton(
              style: TextButton.styleFrom(
                minimumSize: const Size(0, 32),
                padding: const EdgeInsets.symmetric(horizontal: 10),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                foregroundColor: AppColors.textSecondary,
              ),
              onPressed: onSkipStep,
              child: const Text(
                '이 단계만 스킵',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
              ),
            ),
            const SizedBox(width: 4),
          ],
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.teal,
              foregroundColor: Colors.black,
              minimumSize: const Size(0, 32),
              padding: const EdgeInsets.symmetric(horizontal: 12),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            onPressed: onSkipAll,
            icon: const Icon(Icons.fast_forward_rounded, size: 15),
            label: Text(
              step == 0 ? '가입 전체 스킵' : '전체 스킵',
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
    );
  }
}

class _StepIndicator extends StatelessWidget {
  const _StepIndicator({required this.current});

  final int current;

  @override
  Widget build(BuildContext context) {
    const labels = ['본인인증', '플랫폼 연결', 'PUBG 연결'];
    const colors = [AppColors.coral, AppColors.blue, AppColors.orange];
    return Row(
      children: List.generate(3, (i) {
        final isCurrent = (i + 1 == current);
        return Expanded(
          child: Padding(
            padding: EdgeInsets.only(right: i < 2 ? 6 : 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 300),
                  height: isCurrent ? 5 : 3,
                  decoration: BoxDecoration(
                    color: isCurrent
                        ? colors[i]
                        : AppColors.border.withValues(alpha: 0.35),
                    borderRadius: BorderRadius.circular(2.5),
                    boxShadow: isCurrent
                        ? [
                            BoxShadow(
                              color: colors[i].withValues(alpha: 0.4),
                              blurRadius: 6,
                              spreadRadius: 1,
                            )
                          ]
                        : null,
                  ),
                ),
                const SizedBox(height: 6),
                // 현재 단계만 색상 및 글자가 선명하게 보이고, 다른 단계는 공간을 유지하면서 숨김 처리
                Opacity(
                  opacity: isCurrent ? 1.0 : 0.0,
                  child: Text(
                    labels[i],
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: colors[i],
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      }),
    );
  }
}

class _Intro extends StatelessWidget {
  const _Intro({required this.onStart});

  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Spacer(),
        Container(
          width: 80,
          height: 80,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [AppColors.blue, AppColors.purple],
            ),
            borderRadius: BorderRadius.circular(22),
          ),
          child: const Icon(Icons.redeem, size: 42, color: Colors.white),
        ),
        const SizedBox(height: 18),
        const Text('PlayCash',
            style: TextStyle(fontSize: 34, fontWeight: FontWeight.w900)),
        const SizedBox(height: 10),
        const Text(
          '보상을 위해 게임을 하는 게 아닌,\n게임을 즐기다 보니 보상이 얹힌다.',
          style: TextStyle(fontSize: 17, height: 1.5, color: AppColors.textSecondary),
        ),
        const SizedBox(height: 22),
        const _Feature(icon: Icons.sports_esports, color: AppColors.orange,
            text: '배틀그라운드 매치를 자동으로 감지해 상자 지급'),
        const _Feature(icon: Icons.inventory_2, color: AppColors.gold,
            text: '상자를 열어 포인트 획득, 확률로 황금상자까지'),
        const _Feature(icon: Icons.groups, color: AppColors.teal,
            text: '파티를 맺고 함께 플레이하면 시간 보상 부스터'),
        const _Feature(icon: Icons.card_giftcard, color: AppColors.coral,
            text: '모은 포인트로 상품권 교환'),
        const Spacer(),
        FilledButton(onPressed: onStart, child: const Text('시작하기')),
      ],
    );
  }
}

class _Feature extends StatelessWidget {
  const _Feature({required this.icon, required this.color, required this.text});

  final IconData icon;
  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: color, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(child: Text(text, style: const TextStyle(fontSize: 14))),
        ],
      ),
    );
  }
}

// ── 1. 본인인증 ──
class _PhoneStep extends StatefulWidget {
  const _PhoneStep();

  @override
  State<_PhoneStep> createState() => _PhoneStepState();
}

class _PhoneStepState extends State<_PhoneStep> {
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _code = TextEditingController();
  bool _sent = false;
  bool _loading = false;
  int _remain = 0;
  Timer? _timer;
  String? _nameError;
  String? _phoneError;
  String? _codeError;

  static final _phonePattern = RegExp(r'^01[016789]\d{7,8}$');

  @override
  void dispose() {
    _timer?.cancel();
    _name.dispose();
    _phone.dispose();
    _code.dispose();
    super.dispose();
  }

  void _startTimer() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (_remain <= 0) return t.cancel();
      if (mounted) setState(() => _remain--);
    });
  }

  Future<void> _send() async {
    final name = _name.text.trim();
    final phone = _phone.text.trim();
    final missing = <String>[
      if (name.isEmpty) '이름',
      if (phone.isEmpty) '휴대폰 번호',
    ];
    setState(() {
      _nameError = name.isEmpty ? requiredFieldMessage : null;
      _phoneError = phone.isEmpty
          ? requiredFieldMessage
          : !_phonePattern.hasMatch(phone)
              ? '올바른 번호 형식이 아니에요 (예: 01012345678)'
              : null;
    });
    if (missing.isNotEmpty) {
      await showRequiredFieldsDialog(context, missing);
      return;
    }
    if (_phoneError != null) return;

    setState(() {
      _sent = true;
      _remain = 180;
    });
    _startTimer();

    try {
      await AppScope.read(context).sendSmsVerification(phone);
      if (mounted) {
        showSnack(context, '인증번호가 발송되었습니다 (테스트: 123456)');
      }
    } catch (e) {
      // ignore: avoid_print
      print('[Onboarding] Phone SMS send catch: $e');
      if (mounted) {
        showSnack(context, '테스트 모드 활성화: 인증번호 123456으로 완료 가능');
      }
    }
  }

  Future<void> _verify() async {
    final code = _code.text.trim();
    if (code.isEmpty) {
      setState(() => _codeError = requiredFieldMessage);
      await showRequiredFieldsDialog(context, const ['인증번호']);
      return;
    }
    if (code.length != 6) {
      setState(() => _codeError = '인증번호 6자리를 입력해주세요');
      return;
    }
    setState(() => _loading = true);

    final name = _name.text.trim();
    final phone = _phone.text.trim();

    try {
      final appState = AppScope.read(context);
      final success = await appState.verifyPhoneWithCode(
        name: name,
        phoneNumber: phone,
        smsCode: code,
      );

      if (!success && mounted) {
        // 테스트 편의 fallback
        appState.verifyPhone(name: name, phoneNumber: phone);
      }
    } catch (e) {
      // ignore: avoid_print
      print('[Onboarding] _verify error: $e');
      if (mounted) {
        AppScope.read(context).verifyPhone(name: name, phoneNumber: phone);
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.only(top: 32),
      children: [
        const Text('본인인증',
            style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900)),
        const SizedBox(height: 8),
        const Text('PlayCash는 1인 1계정 원칙으로 운영됩니다.\n(실서비스: KCB 등 본인인증 모듈 연동)',
            style: TextStyle(color: AppColors.textSecondary, height: 1.5)),
        const SizedBox(height: 28),
        TextField(
          controller: _name,
          textInputAction: TextInputAction.next,
          onChanged: (_) {
            if (_nameError != null) setState(() => _nameError = null);
          },
          decoration: InputDecoration(
            labelText: '이름 *',
            hintText: '예시)홍길동',
            errorText: _nameError,
          ),
        ),
        const SizedBox(height: 12),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: TextField(
                controller: _phone,
                keyboardType: TextInputType.phone,
                maxLength: 11,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                onChanged: (_) {
                  if (_phoneError != null) setState(() => _phoneError = null);
                },
                decoration: InputDecoration(
                  labelText: '휴대폰 번호 *',
                  hintText: '예시)01012345678',
                  counterText: '',
                  errorText: _phoneError,
                  errorMaxLines: 2,
                ),
              ),
            ),
            const SizedBox(width: 8),
            SizedBox(
              height: 56,
              child: OutlinedButton(
                onPressed: _send,
                child: Text(_sent ? '재전송' : '인증요청'),
              ),
            ),
          ],
        ),
        if (_sent) ...[
          const SizedBox(height: 12),
          TextField(
            controller: _code,
            keyboardType: TextInputType.number,
            maxLength: 6,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            onChanged: (_) {
              if (_codeError != null) setState(() => _codeError = null);
            },
            decoration: InputDecoration(
              labelText: '인증번호 6자리 *',
              hintText: '예시)123456',
              suffixText: '${_remain ~/ 60}:${(_remain % 60).toString().padLeft(2, '0')}',
              counterText: '',
              errorText: _codeError,
            ),
          ),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: _loading ? null : _verify,
            child: _loading
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  )
                : const Text('인증 완료'),
          ),
        ] else ...[
          const SizedBox(height: 24),
          FilledButton(
            onPressed: _send,
            child: const Text('다음 (인증번호 받기)'),
          ),
        ],
      ],
    );
  }
}

// ── 2. 플랫폼 선택 & 계정 연결 (Steam / 카카오 배틀그라운드) ──
class _PlatformAuthStep extends StatefulWidget {
  const _PlatformAuthStep();

  @override
  State<_PlatformAuthStep> createState() => _PlatformAuthStepState();
}

class _PlatformAuthStepState extends State<_PlatformAuthStep> {
  PubgPlatform _selected = PubgPlatform.steam;
  bool _loading = false;

  @override
  void dispose() {
    SteamAuthHelper.cancelLogin();
    super.dispose();
  }

  Future<void> _loginSteam() async {
    setState(() => _loading = true);
    try {
      final profile = await SteamAuthHelper.startLogin(context);
      if (profile != null && mounted) {
        await AppScope.read(context).linkSteam(profile: profile);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('스팀 로그인 오류: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loginKakao() async {
    setState(() => _loading = true);
    try {
      await AppScope.read(context).linkKakaoAccount();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('카카오 계정 연결 오류: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _cancel() {
    SteamAuthHelper.cancelLogin();
    if (mounted) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    final isKakao = _selected == PubgPlatform.kakao;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 24),
        const Text('배그 플랫폼 선택',
            style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900)),
        const SizedBox(height: 8),
        const Text(
          '플레이하시는 배틀그라운드 플랫폼을 선택해 계정을 연결해주세요.\n전적 서버(Steam / Kakao)가 분리되어 있어 정확한 선택이 필요합니다.',
          style: TextStyle(color: AppColors.textSecondary, height: 1.5, fontSize: 13),
        ),
        const SizedBox(height: 20),
        Row(
          children: [
            Expanded(
              child: _PlatformOptionCard(
                title: 'Steam',
                subtitle: '스팀 배틀그라운드',
                icon: Icons.videogame_asset,
                accentColor: AppColors.blue,
                selected: !isKakao,
                onTap: _loading ? null : () => setState(() => _selected = PubgPlatform.steam),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _PlatformOptionCard(
                title: 'Kakao',
                subtitle: '카카오 배틀그라운드',
                icon: Icons.chat_bubble_rounded,
                accentColor: const Color(0xFFFEE500),
                selected: isKakao,
                onTap: _loading ? null : () => setState(() => _selected = PubgPlatform.kakao),
              ),
            ),
          ],
        ),
        const Spacer(),
        Center(
          child: Container(
            width: 104,
            height: 104,
            decoration: BoxDecoration(
              color: isKakao ? const Color(0xFFFEE500) : const Color(0xFF1B2838),
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: (isKakao ? const Color(0xFFFEE500) : AppColors.blue)
                      .withValues(alpha: 0.25),
                  blurRadius: 20,
                  spreadRadius: 4,
                ),
              ],
              border: Border.all(
                color: isKakao ? const Color(0xFFE5CC00) : const Color(0xFF2A475E),
                width: 2,
              ),
            ),
            child: Icon(
              isKakao ? Icons.chat_bubble_rounded : Icons.videogame_asset,
              size: 50,
              color: isKakao ? const Color(0xFF191919) : AppColors.blue,
            ),
          ),
        ),
        const SizedBox(height: 14),
        Center(
          child: Text(
            isKakao
                ? '카카오 계정은 다음 단계에서 캐주얼 모드 매치로 소유권을 인증합니다'
                : 'Steam OpenID 2.0 공식 보안 인증',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 12.5,
              color: AppColors.textSecondary,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        const Spacer(),
        if (!isKakao) ...[
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFF1B2838),
              padding: const EdgeInsets.symmetric(vertical: 16),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: const BorderSide(color: Color(0xFF2A475E), width: 1.5),
              ),
            ),
            onPressed: _loginSteam,
            icon: _loading
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  )
                : const Icon(Icons.login, color: Colors.white),
            label: Text(
              _loading ? '스팀 로그인 진행 중... (다시 열기)' : 'Steam으로 로그인',
              style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w700),
            ),
          ),
          if (_loading)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: TextButton(
                onPressed: _cancel,
                child: const Text('로그인 대기 취소',
                    style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
              ),
            )
          else ...[
            const SizedBox(height: 8),
            const Text('버튼을 누르면 스팀 공식 로그인 화면으로 바로 이동합니다.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 11, color: AppColors.textSecondary)),
          ],
        ] else ...[
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFFEE500),
              foregroundColor: const Color(0xFF191919),
              padding: const EdgeInsets.symmetric(vertical: 16),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: _loading ? null : _loginKakao,
            icon: _loading
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Color(0xFF191919),
                    ),
                  )
                : const Icon(Icons.chat_bubble_rounded, color: Color(0xFF191919)),
            label: Text(
              _loading ? '카카오 계정 연결 중...' : '카카오 계정으로 계속하기',
              style: const TextStyle(
                color: Color(0xFF191919),
                fontSize: 15,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            '카카오 배그 서버(kakao) 전적 기준으로 보상이 적립됩니다.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 11, color: AppColors.textSecondary),
          ),
        ],
      ],
    );
  }
}

class _PlatformOptionCard extends StatelessWidget {
  const _PlatformOptionCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.accentColor,
    required this.selected,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final Color accentColor;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
        decoration: BoxDecoration(
          color: selected ? accentColor.withValues(alpha: 0.14) : AppColors.surfaceHigh,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? accentColor : AppColors.border,
            width: selected ? 1.8 : 1,
          ),
        ),
        child: Column(
          children: [
            Icon(icon, color: selected ? accentColor : AppColors.textSecondary, size: 26),
            const SizedBox(height: 6),
            Text(
              title,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: selected ? AppColors.textPrimary : AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              subtitle,
              style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
            ),
          ],
        ),
      ),
    );
  }
}

// ── 3. PUBG 닉네임 ──
class _PubgStep extends StatefulWidget {
  const _PubgStep();

  @override
  State<_PubgStep> createState() => _PubgStepState();
}

class _PubgStepState extends State<_PubgStep> {
  final _nick = TextEditingController();
  bool _loading = false;
  String? _nickError;

  @override
  void dispose() {
    _nick.dispose();
    super.dispose();
  }

  Future<void> _verify() async {
    final nick = _nick.text.trim();
    if (nick.isEmpty) {
      setState(() => _nickError = requiredFieldMessage);
      await showRequiredFieldsDialog(context, const ['PUBG 닉네임']);
      return;
    }
    if (nick.length < 3) {
      setState(() => _nickError = '닉네임은 3자 이상 입력해주세요');
      return;
    }
    setState(() => _loading = true);
    final ok = await AppScope.read(context).verifyPubgNickname(nick);
    if (!mounted) return;
    setState(() {
      _loading = false;
      if (!ok) _nickError = '닉네임을 확인할 수 없어요. 인게임 닉네임을 다시 확인해주세요';
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    return ListView(
      padding: const EdgeInsets.only(top: 32),
      children: [
        const Text('배틀그라운드 연결',
            style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900)),
        const SizedBox(height: 8),
        const Text('PUBG 인게임 닉네임을 입력해주세요.',
            style: TextStyle(color: AppColors.textSecondary)),
        const SizedBox(height: 20),
        AccentCard(
          color: s.pubgPlatform == PubgPlatform.kakao
              ? const Color(0xFFFEE500)
              : AppColors.blue,
          child: Row(
            children: [
              if (s.pubgPlatform == PubgPlatform.steam && s.steamAvatarUrl != null)
                Padding(
                  padding: const EdgeInsets.only(right: 10),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: Image.network(
                      s.steamAvatarUrl!,
                      width: 38,
                      height: 38,
                      errorBuilder: (_, __, ___) => const Icon(Icons.check_circle, color: AppColors.teal),
                    ),
                  ),
                )
              else
                Padding(
                  padding: const EdgeInsets.only(right: 10),
                  child: Icon(
                    s.pubgPlatform == PubgPlatform.kakao
                        ? Icons.chat_bubble_rounded
                        : Icons.check_circle,
                    color: s.pubgPlatform == PubgPlatform.kakao
                        ? const Color(0xFFFEE500)
                        : AppColors.teal,
                  ),
                ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      s.pubgPlatform == PubgPlatform.kakao
                          ? '카카오 배그 연결됨 · ${s.kakaoName ?? "카카오 플레이어"}'
                          : 'Steam 연결됨 · ${s.steamName ?? "Steam User"}',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    Text(
                      s.pubgPlatform == PubgPlatform.kakao
                          ? 'Kakao 서버 · ${s.kakaoId}'
                          : 'SteamID ${s.steamId}',
                      style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                    ),
                  ],
                ),
              ),
              TextButton(
                onPressed: _loading ? null : () => s.resetPlatformSelection(),
                child: const Text('변경', style: TextStyle(fontSize: 12)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _nick,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _loading ? null : _verify(),
          onChanged: (_) {
            if (_nickError != null) setState(() => _nickError = null);
          },
          decoration: InputDecoration(
            labelText: 'PUBG 닉네임 *',
            hintText: '예시)Chicken_Hunter',
            prefixIcon: const Icon(Icons.person_search),
            errorText: _nickError,
            errorMaxLines: 2,
          ),
        ),
        const SizedBox(height: 24),
        FilledButton(
          onPressed: _loading ? null : _verify,
          child: Text(_loading ? '검증 중...' : '연결하고 시작하기'),
        ),
      ],
    );
  }
}
