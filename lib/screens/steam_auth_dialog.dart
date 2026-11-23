import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../models/steam_profile.dart';
import '../services/steam_service.dart';
import '../services/steam_web_auth.dart';
import 'steam_login_webview.dart';

/// 플랫폼(Web Chrome / Android APK) 통합 자동 Steam OpenID 2.0 로그인 헬퍼
/// - 수동 ID 입력 다이얼로그 없이 버튼 클릭 즉시 스팀 공식 로그인 화면으로 직행합니다.
/// - 로그인 완료 시 콜백에서 SteamID64를 자동 감지해 팝업/웹뷰를 닫고 프로필을 연동합니다.
class SteamAuthHelper {
  static Future<SteamProfile?> startLogin(
    BuildContext context, {
    String? currentApiKey,
  }) async {
    final steamService = SteamService(apiKey: currentApiKey);
    String? steamId;

    if (kIsWeb) {
      // Chrome 웹 환경: 버튼 클릭 즉시 스팀 로그인 팝업 오픈 & localStorage/BroadcastChannel로 자동 수신
      final authUrl = SteamService.buildWebAutoOpenIdUrl();
      steamId = await openSteamPopupAndWait(authUrl);
    } else {
      // Android / iOS 네이티브 환경: 인앱 웹뷰로 스팀 공식 로그인 페이지 즉시 오픈 & 리다이렉트 자동 가로채기
      steamId = await SteamLoginWebViewScreen.show(context);
    }

    if (steamId == null || steamId.isEmpty) {
      return null;
    }

    // 발급된 Steam Web API 키를 이용해 닉네임, 아바타, 배그 플레이타임 자동 조회
    final results = await Future.wait([
      steamService.getPlayerSummary(steamId: steamId),
      steamService.getPubgPlaytime(steamId: steamId),
    ]);

    final profile = results[0] as SteamProfile;
    final playtime = results[1] as Map<String, int>;

    return profile.copyWithPlaytime(
      pubgPlaytime2WeeksMin: playtime['2weeks'] ?? 0,
      pubgPlaytimeForeverMin: playtime['forever'] ?? 0,
    );
  }

  static void cancelLogin() {
    if (kIsWeb) {
      cancelSteamPopupWait();
    }
  }
}
