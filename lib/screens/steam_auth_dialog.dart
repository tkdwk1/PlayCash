import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/steam_profile.dart';
import '../services/steam_service.dart';
import '../theme/app_theme.dart';
import 'steam_login_webview.dart';

/// 플랫폼(Web / Android APK) 통합 Steam 인증 헬퍼
class SteamAuthHelper {
  static Future<SteamProfile?> startLogin(
    BuildContext context, {
    String? currentApiKey,
  }) async {
    final steamService = SteamService(apiKey: currentApiKey);

    if (kIsWeb) {
      // 웹(Chrome) 환경: 다이얼로그 기반 인증 & SteamID64 확인
      return showDialog<SteamProfile>(
        context: context,
        barrierDismissible: false,
        builder: (_) => SteamWebAuthDialog(steamService: steamService),
      );
    } else {
      // Android / iOS 네이티브 환경: 인앱 웹뷰로 스팀 공식 페이지 오픈
      try {
        final steamId = await SteamLoginWebViewScreen.show(context);
        if (steamId == null) return null;

        // 프로필 정보 조회
        final profile = await steamService.getPlayerSummary(steamId: steamId);
        final playtime = await steamService.getPubgPlaytime(steamId: steamId);
        return profile?.copyWithPlaytime(
          pubgPlaytime2WeeksMin: playtime['2weeks'] ?? 0,
          pubgPlaytimeForeverMin: playtime['forever'] ?? 0,
        );
      } catch (e) {
        if (kDebugMode) {
          print('[SteamAuthHelper] WebView error, fallback to Dialog: $e');
        }
        if (context.mounted) {
          return showDialog<SteamProfile>(
            context: context,
            barrierDismissible: false,
            builder: (_) => SteamWebAuthDialog(steamService: steamService),
          );
        }
        return null;
      }
    }
  }
}

/// 웹(Chrome) 환경 및 네이티브 Fallback용 스팀 인증 다이얼로그
class SteamWebAuthDialog extends StatefulWidget {
  const SteamWebAuthDialog({super.key, required this.steamService});

  final SteamService steamService;

  @override
  State<SteamWebAuthDialog> createState() => _SteamWebAuthDialogState();
}

class _SteamWebAuthDialogState extends State<SteamWebAuthDialog> {
  final _inputController = TextEditingController();
  final _apiKeyController = TextEditingController();
  bool _showApiKeyInput = false;
  bool _loading = false;
  String? _error;
  SteamProfile? _previewProfile;

  @override
  void initState() {
    super.initState();
    SteamService.getEffectiveApiKey(widget.steamService.currentApiKey).then((key) {
      if (mounted && key.isNotEmpty) {
        setState(() {
          _apiKeyController.text = key;
          _showApiKeyInput = false;
        });
      } else if (mounted) {
        setState(() => _showApiKeyInput = true);
      }
    });
  }

  @override
  void dispose() {
    _inputController.dispose();
    _apiKeyController.dispose();
    super.dispose();
  }

  Future<void> _openSteamLoginPage() async {
    final url = SteamService.buildOpenIdUrl();
    try {
      final canLaunch = await canLaunchUrl(url);
      if (canLaunch) {
        await launchUrl(url, mode: LaunchMode.externalApplication);
      } else {
        await launchUrl(url);
      }
    } catch (e) {
      setState(() => _error = '브라우저 열기 실패: $e');
    }
  }

  Future<void> _fetchAndPreview([String? explicitId]) async {
    final rawText = explicitId ?? _inputController.text.trim();
    final steamId = SteamService.extractSteamId(rawText);

    if (steamId == null) {
      setState(() {
        _error = '17자리 SteamID64 또는 스팀 리다이렉트 URL을 입력해주세요.';
        _previewProfile = null;
      });
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final key = _apiKeyController.text.trim();
      if (key.isNotEmpty) {
        SteamService.persistApiKey(key);
      }
      final profile = await widget.steamService.getPlayerSummary(
        steamId: steamId,
        customApiKey: key.isNotEmpty ? key : null,
      );

      final playtime = await widget.steamService.getPubgPlaytime(
        steamId: steamId,
        customApiKey: key.isNotEmpty ? key : null,
      );

      final fullProfile = (profile ??
              SteamProfile(
                steamId: steamId,
                personaName: 'Steam Player ($steamId)',
                isPublic: true,
              ))
          .copyWithPlaytime(
        pubgPlaytime2WeeksMin: playtime['2weeks'] ?? 0,
        pubgPlaytimeForeverMin: playtime['forever'] ?? 0,
      );

      if (mounted) {
        setState(() {
          _previewProfile = fullProfile;
          _inputController.text = steamId;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = '조회 실패: $e');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: const Color(0xFF1E232D),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 헤더
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: const Color(0xFF171A21),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(Icons.videogame_asset, color: AppColors.blue, size: 24),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Steam 계정 연동',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                        SizedBox(height: 2),
                        Text(
                          'Steam OpenID 2.0 공식 연동',
                          style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, color: Colors.white60, size: 20),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 20),

              // 가이드 박스
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.blue.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppColors.blue.withValues(alpha: 0.25)),
                ),
                child: const Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.info_outline, color: AppColors.blue, size: 18),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '1. 아래 버튼을 눌러 스팀 로그인 창을 엽니다.\n'
                        '2. 로그인 완료 후 주소창의 URL이나 17자리 SteamID64를 붙여넣으세요.',
                        style: TextStyle(fontSize: 12, color: Colors.white70, height: 1.45),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // 스팀 공식 로그인 버튼
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF171A21),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                    side: const BorderSide(color: Color(0xFF2A475E)),
                  ),
                ),
                onPressed: _openSteamLoginPage,
                icon: const Icon(Icons.open_in_new, size: 18, color: AppColors.blue),
                label: const Text(
                  'Steam 공식 로그인창 열기 (새 탭)',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                ),
              ),
              const SizedBox(height: 16),

              // 구분선
              const Row(
                children: [
                  Expanded(child: Divider(color: Colors.white24)),
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: 10),
                    child: Text('또는 직접 입력', style: TextStyle(fontSize: 11, color: Colors.white38)),
                  ),
                  Expanded(child: Divider(color: Colors.white24)),
                ],
              ),
              const SizedBox(height: 14),

              // SteamID / URL 입력창
              TextField(
                controller: _inputController,
                style: const TextStyle(fontSize: 13, color: Colors.white),
                decoration: InputDecoration(
                  labelText: 'SteamID64 또는 리다이렉트 URL',
                  labelStyle: const TextStyle(color: Colors.white70, fontSize: 12),
                  hintText: '예시) 76561198000000000',
                  hintStyle: const TextStyle(color: Colors.white30, fontSize: 12),
                  filled: true,
                  fillColor: const Color(0xFF14171E),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(color: Colors.white24),
                  ),
                  suffixIcon: IconButton(
                    icon: const Icon(Icons.search, color: AppColors.blue),
                    onPressed: _loading ? null : () => _fetchAndPreview(),
                  ),
                ),
                onSubmitted: (_) => _fetchAndPreview(),
              ),

              // API Key 토글 (개발용 편의)
              const SizedBox(height: 8),
              InkWell(
                onTap: () => setState(() => _showApiKeyInput = !_showApiKeyInput),
                child: Row(
                  children: [
                    Icon(
                      _showApiKeyInput ? Icons.arrow_drop_down : Icons.arrow_right,
                      color: Colors.white54,
                      size: 18,
                    ),
                    const Text(
                      'Steam Web API Key 설정 (선택: 프로필 사진/전적 연동용)',
                      style: TextStyle(fontSize: 11, color: Colors.white54),
                    ),
                  ],
                ),
              ),
              if (_showApiKeyInput) ...[
                const SizedBox(height: 8),
                TextField(
                  controller: _apiKeyController,
                  obscureText: true,
                  style: const TextStyle(fontSize: 12, color: Colors.white),
                  decoration: InputDecoration(
                    labelText: 'Steam Web API Key (32자리)',
                    labelStyle: const TextStyle(color: Colors.white70, fontSize: 11),
                    hintText: '발급받은 키를 입력하세요',
                    hintStyle: const TextStyle(color: Colors.white30, fontSize: 11),
                    filled: true,
                    fillColor: const Color(0xFF14171E),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: const BorderSide(color: Colors.white24),
                    ),
                  ),
                ),
              ],

              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(
                  _error!,
                  style: const TextStyle(color: AppColors.coral, fontSize: 12),
                ),
              ],

              // 프로필 미리보기 카드
              if (_previewProfile != null) ...[
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFF14171E),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Row(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: _previewProfile!.avatarUrl != null
                            ? Image.network(
                                _previewProfile!.avatarUrl!,
                                width: 48,
                                height: 48,
                                errorBuilder: (_, __, ___) => Container(
                                  width: 48,
                                  height: 48,
                                  color: const Color(0xFF2A475E),
                                  child: const Icon(Icons.person, color: Colors.white70),
                                ),
                              )
                            : Container(
                                width: 48,
                                height: 48,
                                color: const Color(0xFF2A475E),
                                child: const Icon(Icons.person, color: Colors.white70),
                              ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _previewProfile!.personaName,
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 14,
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'ID: ${_previewProfile!.steamId}',
                              style: const TextStyle(fontSize: 11, color: Colors.white54),
                            ),
                            if (_previewProfile!.pubgPlaytimeForeverMin > 0)
                              Text(
                                '배틀그라운드 총 ${_previewProfile!.pubgPlaytimeForeverMin ~/ 60}시간 플레이',
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: AppColors.blue,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                          ],
                        ),
                      ),
                      const Icon(Icons.check_circle, color: AppColors.teal, size: 24),
                    ],
                  ),
                ),
              ],

              const SizedBox(height: 20),

              // 하단 버튼
              Row(
                children: [
                  // 빠른 테스트 샘플 채우기 버튼 (개발 편의)
                  TextButton(
                    onPressed: () {
                      _inputController.text = '76561198034201089'; // 예시 샘플 ID
                      _fetchAndPreview('76561198034201089');
                    },
                    child: const Text('테스트 ID 입력', style: TextStyle(fontSize: 12, color: Colors.white54)),
                  ),
                  const Spacer(),
                  FilledButton(
                    onPressed: (_previewProfile != null && !_loading)
                        ? () => Navigator.of(context).pop(_previewProfile)
                        : (_loading ? null : () => _fetchAndPreview()),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.blue,
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                    ),
                    child: _loading
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                          )
                        : Text(
                            _previewProfile != null ? '이 계정으로 연동 완료' : '확인 및 조회',
                            style: const TextStyle(fontWeight: FontWeight.w800),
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
