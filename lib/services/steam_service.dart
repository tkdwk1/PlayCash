import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../models/steam_profile.dart';

/// Steam OpenID 2.0 및 Steam Web API 서비스 (P1-05, P1-06)
class SteamService {
  SteamService({String? apiKey})
      : _apiKey = apiKey ?? const String.fromEnvironment('STEAM_API_KEY', defaultValue: '');

  final String _apiKey;

  static const String steamOpenIdEndpoint = 'https://steamcommunity.com/openid/login';
  static const String defaultReturnTo = 'https://playcash-app.web.app/auth/steam/callback';
  static const String defaultRealm = 'https://playcash-app.web.app';
  static const String pubgAppId = '578080';
  static const String _prefKeySteamApi = 'saved_steam_api_key';

  String get currentApiKey => _apiKey;
  bool get hasApiKey => _apiKey.isNotEmpty;

  /// 로컬 저장소(SharedPreferences) 또는 환경변수에서 API 키 자동 조회
  static Future<String> getEffectiveApiKey([String? explicitKey]) async {
    if (explicitKey != null && explicitKey.trim().isNotEmpty) {
      return explicitKey.trim();
    }
    const envKey = String.fromEnvironment('STEAM_API_KEY', defaultValue: '');
    if (envKey.isNotEmpty) return envKey;

    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getString(_prefKeySteamApi) ?? '';
    } catch (_) {
      return '';
    }
  }

  /// 사용자가 입력한 API 키 로컬에 영구 저장 (다음번 실행 시 자동 사용)
  static Future<void> persistApiKey(String key) async {
    final cleanKey = key.trim();
    if (cleanKey.isEmpty) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefKeySteamApi, cleanKey);
    } catch (_) {}
  }

  /// Steam OpenID 2.0 공식 로그인 인증 URL 생성
  static Uri buildOpenIdUrl({
    String returnTo = defaultReturnTo,
    String realm = defaultRealm,
  }) {
    return Uri.parse(steamOpenIdEndpoint).replace(
      queryParameters: {
        'openid.ns': 'http://specs.openid.net/auth/2.0',
        'openid.mode': 'checkid_setup',
        'openid.return_to': returnTo,
        'openid.realm': realm,
        'openid.identity': 'http://specs.openid.net/auth/2.0/identifier_select',
        'openid.claimed_id': 'http://specs.openid.net/auth/2.0/identifier_select',
      },
    );
  }

  /// Redirect URL 또는 텍스트에서 17자리 SteamID64 추출
  static String? extractSteamId(String text) {
    if (text.isEmpty) return null;

    // 1. claimed_id 패턴: /openid/id/76561198...
    final matchClaimed = RegExp(r'/openid/id/(\d{17})').firstMatch(text);
    if (matchClaimed != null) return matchClaimed.group(1);

    // 2. 파라미터 파싱 (URL 형태인 경우)
    try {
      final uri = Uri.parse(text);
      final claimedId = uri.queryParameters['openid.claimed_id'];
      if (claimedId != null) {
        final m = RegExp(r'/openid/id/(\d{17})').firstMatch(claimedId);
        if (m != null) return m.group(1);
      }
    } catch (_) {}

    // 3. 17자리 숫자가 직접 입력된 경우 (7656119로 시작하는 SteamID64)
    final directMatch = RegExp(r'(7656119\d{10})').firstMatch(text);
    if (directMatch != null) return directMatch.group(1);

    return null;
  }

  /// Steam Web API: 유저 프로필 요약 조회 (닉네임, 아바타, 현재 플레이 게임 등)
  Future<SteamProfile?> getPlayerSummary({
    required String steamId,
    String? customApiKey,
  }) async {
    final key = await getEffectiveApiKey(customApiKey ?? _apiKey);
    if (key.isEmpty) {
      if (kDebugMode) {
        print('[SteamService] API Key가 설정되지 않아 기본 프로필을 생성합니다.');
      }
      return SteamProfile(
        steamId: steamId,
        personaName: 'Steam User ($steamId)',
        isPublic: true,
      );
    }

    final url = Uri.parse(
      'https://api.steampowered.com/ISteamUser/GetPlayerSummaries/v0002/?key=$key&steamids=$steamId',
    );

    try {
      final res = await http.get(url).timeout(const Duration(seconds: 7));
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        final players = (data['response']?['players'] as List<dynamic>?) ?? [];
        if (players.isNotEmpty) {
          final profile = SteamProfile.fromJson(players.first as Map<String, dynamic>);
          return profile;
        }
      } else {
        if (kDebugMode) {
          print('[SteamService] GetPlayerSummaries failed status=${res.statusCode}');
        }
      }
    } catch (e) {
      if (kDebugMode) {
        print('[SteamService] GetPlayerSummaries error: $e');
        if (kIsWeb) {
          print('[SteamService] 참고: 웹(Chrome) 브라우저에서는 Steam API의 CORS 정책으로 인해 클라이언트 직접 호출이 차단될 수 있습니다. (APK 네이티브에서는 정상 작동)');
        }
      }
    }

    return SteamProfile(
      steamId: steamId,
      personaName: 'Steam Player',
      isPublic: true,
    );
  }

  /// Steam Web API: 최근 플레이한 게임 목록 (배틀그라운드 2주 플레이타임 조회)
  Future<Map<String, int>> getPubgPlaytime({
    required String steamId,
    String? customApiKey,
  }) async {
    final key = await getEffectiveApiKey(customApiKey ?? _apiKey);
    if (key.isEmpty) return {'2weeks': 0, 'forever': 0};

    final url = Uri.parse(
      'https://api.steampowered.com/IPlayerService/GetRecentlyPlayedGames/v0001/?key=$key&steamid=$steamId&format=json',
    );

    try {
      final res = await http.get(url).timeout(const Duration(seconds: 7));
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        final games = (data['response']?['games'] as List<dynamic>?) ?? [];
        for (final g in games) {
          final map = g as Map<String, dynamic>;
          if (map['appid']?.toString() == pubgAppId) {
            return {
              '2weeks': (map['playtime_2weeks'] as num?)?.toInt() ?? 0,
              'forever': (map['playtime_forever'] as num?)?.toInt() ?? 0,
            };
          }
        }
      }
    } catch (e) {
      if (kDebugMode) {
        print('[SteamService] getPubgPlaytime error: $e');
      }
    }

    return {'2weeks': 0, 'forever': 0};
  }
}
