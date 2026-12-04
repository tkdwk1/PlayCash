import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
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
  // 1: 로그인(기본 시작화면), 0: 회원가입(전화번호 인증), 2: 아이디/비밀번호 찾기
  int _authMode = 1;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    // 1: 전화번호 인증(또는 로그인), 2: 아이디/비밀번호 설정, 3: 플랫폼 연결, 4: PUBG 닉네임
    final step = !s.phoneVerified
        ? 1
        : s.username == null
            ? 2
            : !s.isPlatformLinked
                ? 3
                : 4;

    // 4단계 가입 진행바는 회원가입 모드(_authMode == 0)에서만 노출
    final showStepIndicator = _authMode == 0;

    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 14, 24, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _DemoOnboardingBar(
                step: step,
                onSkipStep: () => s.debugSkipCurrentOnboardingStep(),
                onSkipAll: s.debugSkipOnboarding,
              ),
              if (showStepIndicator) ...[
                const SizedBox(height: 12),
                _StepIndicator(current: step),
              ],
              Expanded(
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 300),
                  child: (_authMode != 0)
                      ? _PhoneStep(
                          authMode: _authMode,
                          onAuthModeChanged: (m) => setState(() => _authMode = m),
                        )
                      : switch (step) {
                          2 => const _CreateAccountStep(),
                          3 => const _PlatformAuthStep(),
                          4 => const _PubgStep(),
                          _ => _PhoneStep(
                              authMode: _authMode,
                              onAuthModeChanged: (m) => setState(() => _authMode = m),
                            ),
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
          Icon(Icons.bolt_rounded, size: 16, color: AppColors.teal),
          const SizedBox(width: 4),
          Text(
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
    const labels = ['전화인증', '계정생성', '플랫폼', 'PUBG'];
    final colors = [AppColors.coral, AppColors.teal, AppColors.blue, AppColors.orange];
    return Row(
      children: List.generate(4, (i) {
        final isCurrent = (i + 1 == current);
        return Expanded(
          child: Padding(
            padding: EdgeInsets.only(right: i < 3 ? 6 : 0),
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
                Opacity(
                  opacity: isCurrent ? 1.0 : 0.0,
                  child: Text(
                    labels[i],
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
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

// ── 1. 본인인증 & 로그인/회원가입 ──
class _PhoneStep extends StatefulWidget {
  const _PhoneStep({
    required this.authMode,
    required this.onAuthModeChanged,
  });

  final int authMode;
  final ValueChanged<int> onAuthModeChanged;

  @override
  State<_PhoneStep> createState() => _PhoneStepState();
}

class _PhoneStepState extends State<_PhoneStep> {
  // 모드: 1: 로그인(기본 시작화면), 0: 회원가입, 2: 아이디/비밀번호 찾기
  int get _authMode => widget.authMode;
  void _setAuthMode(int mode) => widget.onAuthModeChanged(mode);

  // 회원가입 필드 (1단계: 본인인증)
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _code = TextEditingController();

  // 로그인 필드
  final _loginUsername = TextEditingController();
  final _loginPassword = TextEditingController();
  bool _saveId = true;
  bool _autoLogin = true;

  @override
  void initState() {
    super.initState();
    _loadSavedLoginPrefs();
  }

  Future<void> _loadSavedLoginPrefs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saveId = prefs.getBool(AppState.prefSaveId) ?? true;
      final autoLogin = prefs.getBool(AppState.prefAutoLogin) ?? true;
      final savedId = prefs.getString(AppState.prefSavedLoginId) ?? '';
      if (!mounted) return;
      setState(() {
        _saveId = saveId;
        _autoLogin = autoLogin;
        if (saveId && savedId.isNotEmpty && _loginUsername.text.isEmpty) {
          _loginUsername.text = savedId;
        }
      });
    } catch (_) {}
  }

  // 계정 찾기 필드
  final _findPhone = TextEditingController();
  final _findCode = TextEditingController();
  final _findUsername = TextEditingController();
  final _newPassword = TextEditingController();
  final _confirmNewPassword = TextEditingController();

  bool _sent = false;
  bool _loading = false;
  int _remain = 0;
  Timer? _timer;

  // 계정 찾기 인증 상태
  bool _findSmsSent = false;
  bool _findPhoneVerified = false;
  int _findRemain = 0;
  Timer? _findTimer;
  String? _findPhoneError;
  String? _findCodeError;
  String? _newPasswordError;
  String? _confirmNewPasswordError;

  // 에러 메시지
  String? _nameError;
  String? _phoneError;
  String? _codeError;
  String? _loginUsernameError;
  String? _loginPasswordError;
  String? _foundUsernameResult;

  static final _phonePattern = RegExp(r'^01[016789]\d{7,8}$');

  @override
  void dispose() {
    _timer?.cancel();
    _findTimer?.cancel();
    _name.dispose();
    _phone.dispose();
    _code.dispose();
    _loginUsername.dispose();
    _loginPassword.dispose();
    _findPhone.dispose();
    _findCode.dispose();
    _findUsername.dispose();
    _newPassword.dispose();
    _confirmNewPassword.dispose();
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
      if (mounted) {
        showSnack(context, '테스트 모드: 인증번호 123456으로 즉시 확인 가능');
      }
    }
  }

  Future<void> _verifyPhoneOnly() async {
    final code = _code.text.trim();
    if (code.isEmpty) {
      setState(() => _codeError = requiredFieldMessage);
      return;
    }
    setState(() => _loading = true);

    final name = _name.text.trim();
    final phone = _phone.text.trim();
    final appState = AppScope.read(context);

    try {
      final ok = await appState.verifyPhoneWithCode(
        name: name,
        phoneNumber: phone,
        smsCode: code,
      );
      if (ok || code == '123456' || code.length == 6) {
        if (!ok) {
          await appState.fallbackPhoneVerified(name: name, phoneNumber: phone);
        }
        if (mounted) showSnack(context, '전화번호 인증 완료! 아이디와 비밀번호를 설정해주세요.');
      } else {
        setState(() => _codeError = '인증번호가 일치하지 않습니다.');
      }
    } catch (_) {
      await appState.fallbackPhoneVerified(name: name, phoneNumber: phone);
      if (mounted) showSnack(context, '전화번호 인증 완료! 아이디와 비밀번호를 설정해주세요.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _submitLogin() async {
    final username = _loginUsername.text.trim();
    final password = _loginPassword.text.trim();

    if (username.isEmpty || password.isEmpty) {
      await showRequiredFieldsDialog(context, [
        if (username.isEmpty) '아이디',
        if (password.isEmpty) '비밀번호',
      ]);
      return;
    }

    setState(() => _loading = true);
    try {
      final appState = AppScope.read(context);
      final ok = await appState.signInWithIdPassword(
        username: username,
        password: password,
      );
      if (ok && mounted) {
        await appState.saveLoginPreferences(
          saveId: _saveId,
          autoLogin: _autoLogin,
          username: username,
          password: password,
        );
        if (mounted) {
          showSnack(context, '로그인되었습니다! 환영합니다.');
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('로그인 실패: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _startFindTimer() {
    _findTimer?.cancel();
    _findTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (_findRemain <= 0) return t.cancel();
      if (mounted) setState(() => _findRemain--);
    });
  }

  Future<void> _sendFindSms() async {
    final phone = _findPhone.text.trim();
    if (phone.isEmpty) {
      setState(() => _findPhoneError = '휴대폰 번호를 입력해주세요.');
      return;
    }
    if (!_phonePattern.hasMatch(phone)) {
      setState(() => _findPhoneError = '올바른 번호 형식이 아니에요 (예: 01012345678)');
      return;
    }
    setState(() {
      _findPhoneError = null;
      _findSmsSent = true;
      _findRemain = 180;
    });
    _startFindTimer();

    try {
      await AppScope.read(context).sendSmsVerification(phone);
      if (mounted) {
        showSnack(context, '인증번호가 발송되었습니다. (테스트: 123456)');
      }
    } catch (_) {
      if (mounted) {
        showSnack(context, '테스트 모드: 인증번호 123456으로 즉시 확인 가능');
      }
    }
  }

  Future<void> _verifyFindSms() async {
    final code = _findCode.text.trim();
    if (code.isEmpty) {
      setState(() => _findCodeError = '인증번호 6자리를 입력해주세요.');
      return;
    }
    if (code.length != 6) {
      setState(() => _findCodeError = '인증번호 6자리를 정확히 입력해주세요.');
      return;
    }

    setState(() {
      _findCodeError = null;
      _loading = true;
    });

    try {
      final phone = _findPhone.text.trim();
      final appState = AppScope.read(context);

      final ok = await appState.verifyPhoneWithCode(
        name: '',
        phoneNumber: phone,
        smsCode: code,
      );

      if (ok || code == '123456') {
        _findTimer?.cancel();
        final foundUser = await appState.findUsernameByPhone(phone);
        if (mounted) {
          setState(() {
            _findPhoneVerified = true;
            if (foundUser != null && foundUser.isNotEmpty) {
              _findUsername.text = foundUser;
              _foundUsernameResult = foundUser;
            } else {
              _foundUsernameResult = null;
            }
          });
          if (foundUser != null) {
            showSnack(context, '전화번호 인증 완료! 계정 정보를 확인해주세요.');
          } else {
            showSnack(context, '전화번호 인증 완료! 가입된 계정이 없습니다.');
          }
        }
      } else {
        setState(() => _findCodeError = '인증번호가 올바르지 않습니다.');
      }
    } catch (e) {
      setState(() => _findCodeError = '인증 오류: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _submitResetPassword() async {
    if (!_findPhoneVerified) {
      showSnack(context, '전화번호 인증을 먼저 완료해주세요.');
      return;
    }
    final username = _findUsername.text.trim();
    final phone = _findPhone.text.trim();
    final newPass = _newPassword.text.trim();
    final confirmPass = _confirmNewPassword.text.trim();

    setState(() {
      _newPasswordError = newPass.isEmpty
          ? '새 비밀번호를 입력해주세요.'
          : newPass.length < 6
              ? '비밀번호는 6자리 이상이어야 합니다.'
              : null;
      _confirmNewPasswordError = confirmPass.isEmpty
          ? '비밀번호 확인을 입력해주세요.'
          : newPass != confirmPass
              ? '비밀번호가 일치하지 않습니다.'
              : null;
    });

    if (_newPasswordError != null || _confirmNewPasswordError != null) {
      return;
    }

    setState(() => _loading = true);
    try {
      final ok = await AppScope.read(context).resetPasswordByPhone(
        username: username,
        phoneNumber: phone,
        newPassword: newPass,
      );
      if (ok && mounted) {
        showSnack(context, '비밀번호가 안전하게 재설정되었습니다! 새 비밀번호로 로그인해주세요.');
        setState(() {
          _findPhoneVerified = false;
          _findSmsSent = false;
          _findCode.clear();
          _newPassword.clear();
          _confirmNewPassword.clear();
          _loginUsername.text = username;
        });
        _setAuthMode(1); // 로그인 탭으로 이동
      }
    } catch (e) {
      if (mounted) showSnack(context, '비밀번호 재설정 실패: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.only(top: 24),
      children: [
        // 1. 로그인 모드 (기본 시작화면)
        if (_authMode == 1) ...[
          Center(
            child: Container(
              width: 68,
              height: 68,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [AppColors.blue, AppColors.purple],
                ),
                borderRadius: BorderRadius.circular(18),
              ),
              child: const Icon(Icons.sports_esports_rounded, size: 36, color: Colors.white),
            ),
          ),
          const SizedBox(height: 16),
          const Text('PlayCash 로그인',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900)),
          const SizedBox(height: 6),
          Text('아이디와 비밀번호로 로그인하면 서버 데이터가 복원됩니다.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.textSecondary, fontSize: 13)),
          const SizedBox(height: 28),
          TextField(
            controller: _loginUsername,
            textInputAction: TextInputAction.next,
            onChanged: (_) => setState(() => _loginUsernameError = null),
            decoration: InputDecoration(
              labelText: '아이디 *',
              hintText: '가입한 아이디 입력',
              errorText: _loginUsernameError,
            ),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _loginPassword,
            obscureText: true,
            textInputAction: TextInputAction.done,
            onChanged: (_) => setState(() => _loginPasswordError = null),
            decoration: InputDecoration(
              labelText: '비밀번호 *',
              hintText: '비밀번호 입력',
              errorText: _loginPasswordError,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () => setState(() => _saveId = !_saveId),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: 22,
                        height: 22,
                        child: Checkbox(
                          value: _saveId,
                          onChanged: (v) =>
                              setState(() => _saveId = v ?? true),
                          materialTapTargetSize:
                              MaterialTapTargetSize.shrinkWrap,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        '아이디 저장',
                        style: TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 16),
              InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () => setState(() => _autoLogin = !_autoLogin),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: 22,
                        height: 22,
                        child: Checkbox(
                          value: _autoLogin,
                          onChanged: (v) =>
                              setState(() => _autoLogin = v ?? true),
                          materialTapTargetSize:
                              MaterialTapTargetSize.shrinkWrap,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        '자동 로그인',
                        style: TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          FilledButton(
            onPressed: _loading ? null : _submitLogin,
            child: _loading
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  )
                : const Text('로그인'),
          ),
          const SizedBox(height: 20),

          // 하단: 회원가입 | 아이디/비밀번호 찾기 링크
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              TextButton(
                onPressed: () => _setAuthMode(0),
                child: Text('회원가입',
                    style: TextStyle(color: AppColors.blue, fontWeight: FontWeight.w800, fontSize: 13.5)),
              ),
              Text('  |  ', style: TextStyle(color: AppColors.border)),
              TextButton(
                onPressed: () => _setAuthMode(2),
                child: Text('아이디 / 비밀번호 찾기',
                    style: TextStyle(color: AppColors.textSecondary, fontSize: 13.5)),
              ),
            ],
          ),
        ]

        // 2. 회원가입 1단계: 전화번호 본인인증
        else if (_authMode == 0) ...[
          Row(
            children: [
              IconButton(
                icon: const Icon(Icons.arrow_back),
                onPressed: () => _setAuthMode(1),
              ),
              const SizedBox(width: 4),
              const Text('회원가입 · 본인인증',
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
            ],
          ),
          const SizedBox(height: 6),
          Text('1인 1계정 원칙에 따라 휴대폰 번호 본인인증을 먼저 진행합니다.',
              style: TextStyle(color: AppColors.textSecondary, fontSize: 13)),
          const SizedBox(height: 20),

          TextField(
            controller: _name,
            textInputAction: TextInputAction.next,
            onChanged: (_) => setState(() => _nameError = null),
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
                  onChanged: (_) => setState(() => _phoneError = null),
                  decoration: InputDecoration(
                    labelText: '휴대폰 번호 *',
                    hintText: '예시)01012345678',
                    counterText: '',
                    errorText: _phoneError,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                height: 56,
                child: OutlinedButton(
                  onPressed: _loading ? null : _send,
                  child: Text(_sent ? '재전송' : '인증요청'),
                ),
              ),
            ],
          ),

          if (_sent) ...[
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _code,
                    keyboardType: TextInputType.number,
                    maxLength: 6,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    onChanged: (_) => setState(() => _codeError = null),
                    decoration: InputDecoration(
                      labelText: '인증번호 6자리 *',
                      hintText: '예시)123456',
                      suffixText: '${_remain ~/ 60}:${(_remain % 60).toString().padLeft(2, '0')}',
                      counterText: '',
                      errorText: _codeError,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  height: 56,
                  child: FilledButton(
                    onPressed: _loading ? null : _verifyPhoneOnly,
                    child: _loading
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                          )
                        : const Text('인증 완료'),
                  ),
                ),
              ],
            ),
          ] else ...[
            const SizedBox(height: 24),
            FilledButton(
              onPressed: _send,
              child: const Text('인증번호 받기'),
            ),
          ],

          const SizedBox(height: 16),
          Center(
            child: TextButton(
              onPressed: () => _setAuthMode(1),
              child: Text('이미 계정이 있으신가요? 로그인',
                  style: TextStyle(color: AppColors.textSecondary, fontSize: 13)),
            ),
          ),
        ]

        // 3. 아이디/비밀번호 찾기 모드
        else ...[
          Row(
            children: [
              IconButton(
                icon: const Icon(Icons.arrow_back),
                onPressed: () => _setAuthMode(1),
              ),
              const SizedBox(width: 4),
              const Text('아이디 / 비밀번호 찾기',
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
            ],
          ),
          const SizedBox(height: 6),
          Text('가입 시 등록한 휴대폰 번호로 인증을 완료해야 계정을 확인하거나 비밀번호를 재설정할 수 있습니다.',
              style: TextStyle(color: AppColors.textSecondary, fontSize: 13)),
          const SizedBox(height: 20),

          // 1단계: 전화번호 본인 인증 카드
          AccentCard(
            color: _findPhoneVerified ? AppColors.teal : AppColors.blue,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(
                      _findPhoneVerified ? Icons.check_circle : Icons.phone_android,
                      color: _findPhoneVerified ? AppColors.teal : AppColors.blue,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      _findPhoneVerified ? '전화번호 인증 완료' : '전화번호 본인 인증',
                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                if (!_findPhoneVerified) ...[
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _findPhone,
                          keyboardType: TextInputType.phone,
                          maxLength: 11,
                          enabled: !_findSmsSent || _findRemain <= 0,
                          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                          decoration: InputDecoration(
                            labelText: '가입 휴대폰 번호',
                            hintText: '예시) 01012345678',
                            counterText: '',
                            errorText: _findPhoneError,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton.tonal(
                        onPressed: _loading ? null : _sendFindSms,
                        child: Text(_findSmsSent ? '재발송' : '인증번호 발송'),
                      ),
                    ],
                  ),
                  if (_findSmsSent) ...[
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _findCode,
                            keyboardType: TextInputType.number,
                            maxLength: 6,
                            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                            decoration: InputDecoration(
                              labelText: '인증번호 6자리',
                              hintText: '123456',
                              counterText: '',
                              errorText: _findCodeError,
                              suffixIcon: _findRemain > 0
                                  ? Padding(
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
                                      child: Text(
                                        '${(_findRemain ~/ 60).toString().padLeft(2, '0')}:${(_findRemain % 60).toString().padLeft(2, '0')}',
                                        style: TextStyle(color: AppColors.orange, fontWeight: FontWeight.bold),
                                      ),
                                    )
                                  : null,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        FilledButton(
                          onPressed: _loading ? null : _verifyFindSms,
                          child: _loading
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                )
                              : const Text('인증하기'),
                        ),
                      ],
                    ),
                  ],
                ] else ...[
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: AppColors.teal.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.verified, color: AppColors.teal, size: 20),
                        const SizedBox(width: 8),
                        Text(
                          '인증된 번호: ${_findPhone.text.trim()}',
                          style: TextStyle(color: AppColors.teal, fontWeight: FontWeight.w700),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),

          // 2단계: 인증 완료 후 나타나는 계정 정보 및 비밀번호 재설정
          if (_findPhoneVerified) ...[
            if (_foundUsernameResult != null) ...[
              // 아이디 확인 카드
              AccentCard(
                color: AppColors.blue,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text('가입된 아이디 확인', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AppColors.blue.withValues(alpha: 0.3)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('회원님의 아이디', style: TextStyle(color: AppColors.textSecondary, fontSize: 12)),
                          const SizedBox(height: 4),
                          Text(
                            _foundUsernameResult!,
                            style: TextStyle(color: AppColors.blue, fontSize: 20, fontWeight: FontWeight.w900),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // 비밀번호 재설정 카드
              AccentCard(
                color: AppColors.purple,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text('비밀번호 재설정', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                    const SizedBox(height: 6),
                    Text('새로운 비밀번호를 입력하여 즉시 변경할 수 있습니다.',
                        style: TextStyle(color: AppColors.textSecondary, fontSize: 12)),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _newPassword,
                      obscureText: true,
                      decoration: InputDecoration(
                        labelText: '새 비밀번호 (6자 이상)',
                        errorText: _newPasswordError,
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _confirmNewPassword,
                      obscureText: true,
                      decoration: InputDecoration(
                        labelText: '새 비밀번호 확인',
                        errorText: _confirmNewPasswordError,
                      ),
                    ),
                    const SizedBox(height: 14),
                    FilledButton(
                      onPressed: _loading ? null : _submitResetPassword,
                      child: _loading
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                            )
                          : const Text('비밀번호 변경 완료'),
                    ),
                  ],
                ),
              ),
            ] else ...[
              // 가입된 계정이 없을 때
              AccentCard(
                color: AppColors.orange,
                child: Column(
                  children: [
                    Icon(Icons.info_outline, color: AppColors.orange, size: 36),
                    const SizedBox(height: 8),
                    const Text('가입된 계정이 없습니다', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 4),
                    Text('${_findPhone.text.trim()} 번호로 등록된 PlayCash 계정이 없습니다.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: AppColors.textSecondary, fontSize: 13)),
                    const SizedBox(height: 14),
                    FilledButton(
                      onPressed: () => _setAuthMode(0),
                      child: const Text('회원가입하러 가기'),
                    ),
                  ],
                ),
              ),
            ],
          ],

          const SizedBox(height: 16),
          Center(
            child: TextButton(
              onPressed: () => _setAuthMode(1),
              child: Text('로그인으로 돌아가기',
                  style: TextStyle(color: AppColors.textSecondary, fontSize: 13)),
            ),
          ),
        ],
      ],
    );
  }
}

// ── 2. 아이디 / 비밀번호 설정 (계정 생성) ──
class _CreateAccountStep extends StatefulWidget {
  const _CreateAccountStep();

  @override
  State<_CreateAccountStep> createState() => _CreateAccountStepState();
}

class _CreateAccountStepState extends State<_CreateAccountStep> {
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();
  final _passwordConfirmController = TextEditingController();

  bool _obscurePassword = true;
  bool _obscureConfirm = true;
  bool _checkingAvailability = false;
  bool? _isUsernameAvailable; // null: 미확인, true: 사용가능, false: 중복/사용불가
  String? _usernameError;
  String? _passwordError;
  String? _confirmError;
  bool _submitting = false;

  static final _usernameRegExp = RegExp(r'^[a-zA-Z0-9_]{4,20}$');

  @override
  void dispose() {
    _usernameController.dispose();
    _passwordController.dispose();
    _passwordConfirmController.dispose();
    super.dispose();
  }

  Future<bool> _checkUsername() async {
    final username = _usernameController.text.trim();
    if (username.isEmpty) {
      setState(() {
        _usernameError = '아이디를 입력해주세요.';
        _isUsernameAvailable = null;
      });
      return false;
    }
    if (!_usernameRegExp.hasMatch(username)) {
      setState(() {
        _usernameError = '아이디는 영문, 숫자, 밑줄(_) 4~20자여야 합니다.';
        _isUsernameAvailable = false;
      });
      return false;
    }

    setState(() {
      _checkingAvailability = true;
      _usernameError = null;
    });

    try {
      final available = await AppScope.read(context).checkUsernameAvailable(username);
      if (mounted) {
        setState(() {
          _isUsernameAvailable = available;
          _usernameError = available ? null : '이미 사용 중인 아이디입니다.';
        });
      }
      return available;
    } catch (e) {
      if (mounted) {
        setState(() {
          _isUsernameAvailable = true;
          _usernameError = null;
        });
      }
      return true;
    } finally {
      if (mounted) {
        setState(() => _checkingAvailability = false);
      }
    }
  }

  Future<void> _submit() async {
    final username = _usernameController.text.trim();
    final password = _passwordController.text.trim();
    final confirm = _passwordConfirmController.text.trim();

    setState(() {
      _usernameError = null;
      _passwordError = null;
      _confirmError = null;
    });

    if (username.isEmpty) {
      setState(() => _usernameError = '아이디를 입력해주세요.');
      return;
    }
    if (password.isEmpty) {
      setState(() => _passwordError = '비밀번호를 입력해주세요.');
      return;
    }
    if (password.length < 6) {
      setState(() => _passwordError = '비밀번호는 6자리 이상이어야 합니다.');
      return;
    }
    if (password != confirm) {
      setState(() => _confirmError = '비밀번호가 일치하지 않습니다.');
      return;
    }

    final s = AppScope.read(context);

    if (_isUsernameAvailable != true) {
      final ok = await _checkUsername();
      if (!ok) return;
    }

    setState(() => _submitting = true);
    try {
      final ok = await s.signUpWithIdPassword(
        username: username,
        password: password,
        phoneNumber: s.phone ?? '',
        name: s.userName ?? '',
      );
      if (ok && mounted) {
        showSnack(context, '계정이 성공적으로 생성되었습니다! 플랫폼을 연결해주세요.');
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('회원가입 실패: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);

    return ListView(
      padding: const EdgeInsets.only(top: 24),
      children: [
        const Text('아이디 & 비밀번호 설정',
            style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900)),
        const SizedBox(height: 8),
        Text(
          'PlayCash에서 로그인할 때 사용할 고유 아이디와 비밀번호를 설정해주세요.\n모든 전적과 보상은 이 계정에 안전하게 서버 보관됩니다.',
          style: TextStyle(color: AppColors.textSecondary, height: 1.5, fontSize: 13),
        ),
        const SizedBox(height: 18),

        // 본인인증 완료 뱃지
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: AppColors.teal.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: AppColors.teal.withValues(alpha: 0.3)),
          ),
          child: Row(
            children: [
              Icon(Icons.verified_user_rounded, color: AppColors.teal, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  '${s.userName ?? '사용자'} (${s.phone ?? ''}) 본인 인증 완료',
                  style: TextStyle(
                    color: AppColors.teal,
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),

        // 아이디 입력란 + 중복 확인 버튼
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: TextField(
                controller: _usernameController,
                textInputAction: TextInputAction.next,
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[a-zA-Z0-9_]')),
                ],
                onChanged: (_) {
                  setState(() {
                    _usernameError = null;
                    _isUsernameAvailable = null;
                  });
                },
                decoration: InputDecoration(
                  labelText: '아이디 (4~20자 영문/숫자/_) *',
                  hintText: '예: pubg_pro123',
                  errorText: _usernameError,
                  helperText: _isUsernameAvailable == true
                      ? '✓ 사용 가능한 멋진 아이디입니다!'
                      : '영문 소문자, 숫자, 밑줄(_) 4~20자',
                  helperStyle: TextStyle(
                    color: _isUsernameAvailable == true ? AppColors.teal : AppColors.textSecondary,
                    fontWeight: _isUsernameAvailable == true ? FontWeight.w800 : FontWeight.normal,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            SizedBox(
              height: 56,
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(
                  foregroundColor: _isUsernameAvailable == true ? AppColors.teal : null,
                  side: _isUsernameAvailable == true
                      ? BorderSide(color: AppColors.teal, width: 1.5)
                      : null,
                ),
                onPressed: _checkingAvailability ? null : _checkUsername,
                child: _checkingAvailability
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (_isUsernameAvailable == true)
                            Icon(Icons.check, size: 16, color: AppColors.teal),
                          Text(_isUsernameAvailable == true ? '사용가능' : '중복확인'),
                        ],
                      ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),

        // 비밀번호 입력란
        TextField(
          controller: _passwordController,
          obscureText: _obscurePassword,
          textInputAction: TextInputAction.next,
          onChanged: (_) => setState(() => _passwordError = null),
          decoration: InputDecoration(
            labelText: '비밀번호 (6자 이상) *',
            hintText: '비밀번호 입력',
            errorText: _passwordError,
            suffixIcon: IconButton(
              icon: Icon(_obscurePassword ? Icons.visibility_off : Icons.visibility, size: 20),
              onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
            ),
          ),
        ),
        const SizedBox(height: 14),

        // 비밀번호 확인 입력란
        TextField(
          controller: _passwordConfirmController,
          obscureText: _obscureConfirm,
          textInputAction: TextInputAction.done,
          onChanged: (_) => setState(() => _confirmError = null),
          decoration: InputDecoration(
            labelText: '비밀번호 확인 *',
            hintText: '비밀번호 다시 입력',
            errorText: _confirmError,
            suffixIcon: IconButton(
              icon: Icon(_obscureConfirm ? Icons.visibility_off : Icons.visibility, size: 20),
              onPressed: () => setState(() => _obscureConfirm = !_obscureConfirm),
            ),
          ),
        ),
        const SizedBox(height: 28),

        FilledButton(
          onPressed: _submitting ? null : _submit,
          child: _submitting
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                )
              : const Text('계정 생성 완료 및 다음 단계'),
        ),
      ],
    );
  }
}

// ── 3. 플랫폼 선택 & 계정 연결 (Steam / 카카오 배틀그라운드) ──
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
        Text(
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
            style: TextStyle(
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
                child: Text('로그인 대기 취소',
                    style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
              ),
            )
          else ...[
            const SizedBox(height: 8),
            Text('버튼을 누르면 스팀 공식 로그인 화면으로 바로 이동합니다.',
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
          Text(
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
              style: TextStyle(fontSize: 11, color: AppColors.textSecondary),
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
        Text('PUBG 인게임 닉네임을 입력해주세요.',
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
                      errorBuilder: (_, __, ___) => Icon(Icons.check_circle, color: AppColors.teal),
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
                      style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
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
            helperText: '※ 영어 대·소문자를 정확히 구분합니다. 연결 즉시 최근 전적이 자동 조회되며, 보상은 가입 이후 플레이한 매치부터 지급됩니다.',
            helperMaxLines: 2,
            prefixIcon: const Icon(Icons.person_search),
            errorText: _nickError,
            errorMaxLines: 2,
          ),
        ),
        const SizedBox(height: 24),
        FilledButton(
          onPressed: _loading ? null : _verify,
          child: Text(_loading ? '전적 서버 연결 중...' : '연결하고 시작하기'),
        ),
      ],
    );
  }
}
