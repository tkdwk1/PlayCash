import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../models/steam_profile.dart';
import 'steam_web_auth.dart';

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

  /// 로컬 저장소(SharedPreferences), 웹 로컬 환경(env.local.js) 또는 환경변수에서 API 키 자동 조회
  static Future<String> getEffectiveApiKey([String? explicitKey]) async {
    if (explicitKey != null && explicitKey.trim().isNotEmpty) {
      return explicitKey.trim();
    }
    const envKey = String.fromEnvironment('STEAM_API_KEY', defaultValue: '');
    if (envKey.isNotEmpty) return envKey;

    final webEnvKey = getWebEnvSteamApiKey();
    if (webEnvKey.isNotEmpty) return webEnvKey;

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

  /// 현재 웹 브라우저(Chrome)의 origin에 맞춘 자동 복귀용 OpenID URL 생성
  static Uri buildWebAutoOpenIdUrl() {
    final origin = getWebOrigin();
    if (origin != null && origin.isNotEmpty) {
      return buildOpenIdUrl(
        returnTo: '$origin/steam_callback.html',
        realm: origin,
      );
    }
    return buildOpenIdUrl();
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
      final paramId = uri.queryParameters['steamId'];
      if (paramId != null) {
        final m = RegExp(r'(7656119\d{10})').firstMatch(paramId);
        if (m != null) return m.group(1);
      }
    } catch (_) {}

    // 3. 17자리 숫자가 직접 포함된 경우 (7656119로 시작하는 SteamID64)
    final directMatch = RegExp(r'(7656119\d{10})').firstMatch(text);
    if (directMatch != null) return directMatch.group(1);

    return null;
  }

  /// HTTP GET 요청 (웹 Chrome 환경에서 Steam API CORS 제한 시 자동 프록시 폴백)
  Future<Map<String, dynamic>?> _getJson(Uri targetUrl) async {
    // 1. 직접 호출 시도 (Android APK / iOS / Desktop 네이티브에서 즉시 성공)
    if (!kIsWeb) {
      try {
        final res = await http.get(targetUrl).timeout(const Duration(seconds: 6));
        if (res.statusCode == 200) {
          return jsonDecode(res.body) as Map<String, dynamic>;
        }
      } catch (_) {}
      return null;
    }

    // 2. Web(Chrome) 환경: CORS 우회 프록시 순차 시도
    final encoded = Uri.encodeComponent(targetUrl.toString());
    final candidates = <Uri>[
      Uri.parse('https://api.allorigins.win/raw?url=$encoded'),
      Uri.parse('https://api.codetabs.com/v1/proxy?quest=$encoded'),
      Uri.parse('https://corsproxy.io/?$encoded'),
    ];

    for (final proxyUrl in candidates) {
      try {
        final res = await http.get(proxyUrl).timeout(const Duration(seconds: 5));
        if (res.statusCode == 200 && res.body.trim().startsWith('{')) {
          return jsonDecode(res.body) as Map<String, dynamic>;
        }
      } catch (_) {}
    }

    return null;
  }

  /// Steam Web API: 유저 프로필 요약 조회 (닉네임, 아바타, 현재 플레이 게임 등)
  Future<SteamProfile> getPlayerSummary({
    required String steamId,
    String? customApiKey,
  }) async {
    final key = await getEffectiveApiKey(customApiKey ?? _apiKey);
    if (key.isEmpty) {
      return SteamProfile(
        steamId: steamId,
        personaName: 'Steam User ($steamId)',
        isPublic: true,
      );
    }

    final url = Uri.parse(
      'https://api.steampowered.com/ISteamUser/GetPlayerSummaries/v0002/?key=$key&steamids=$steamId',
    );

    final data = await _getJson(url);
    if (data != null) {
      final players = (data['response']?['players'] as List<dynamic>?) ?? [];
      if (players.isNotEmpty) {
        return SteamProfile.fromJson(players.first as Map<String, dynamic>);
      }
    }

    return SteamProfile(
      steamId: steamId,
      personaName: 'Steam Player ($steamId)',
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

    final data = await _getJson(url);
    if (data != null) {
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

    return {'2weeks': 0, 'forever': 0};
  }
}
