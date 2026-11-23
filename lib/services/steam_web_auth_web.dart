import 'dart:async';
// ignore: avoid_web_libraries_in_flutter, deprecated_member_use
import 'dart:html' as html;

Completer<String?>? _activeCompleter;
Timer? _activeTimer;
StreamSubscription<html.MessageEvent>? _msgSub;
StreamSubscription<html.StorageEvent>? _storageSub;
StreamSubscription<html.MessageEvent>? _bcSub;
html.BroadcastChannel? _bc;
html.WindowBase? _popupWindow;

String getWebEnvSteamApiKey() {
  try {
    final direct = html.window.localStorage['playcash_steam_api_key'];
    if (direct != null && direct.trim().isNotEmpty) {
      return direct.trim();
    }
    final raw = html.window.localStorage['flutter.saved_steam_api_key'];
    if (raw != null && raw.isNotEmpty) {
      return raw.replaceAll('"', '').trim();
    }
  } catch (_) {}
  return '';
}

String? getWebOrigin() {
  try {
    final origin = html.window.location.origin;
    if (origin.isNotEmpty) return origin;
  } catch (_) {}
  return null;
}

void cancelSteamPopupWait() {
  _cleanup();
  if (_activeCompleter != null && !_activeCompleter!.isCompleted) {
    _activeCompleter!.complete(null);
  }
  _activeCompleter = null;
}

void _cleanup() {
  _activeTimer?.cancel();
  _activeTimer = null;
  _msgSub?.cancel();
  _msgSub = null;
  _storageSub?.cancel();
  _storageSub = null;
  _bcSub?.cancel();
  _bcSub = null;
  try {
    _bc?.close();
  } catch (_) {}
  _bc = null;
  try {
    _popupWindow?.close();
  } catch (_) {}
  _popupWindow = null;
}

Future<String?> openSteamPopupAndWait(Uri authUrl) async {
  cancelSteamPopupWait();

  final completer = Completer<String?>();
  _activeCompleter = completer;

  try {
    html.window.localStorage.remove('playcash_steam_auth_id');
  } catch (_) {}

  void completeWithCandidate(String? text) {
    if (text == null || text.isEmpty || completer.isCompleted) return;
    final match = RegExp(r'(7656119\d{10})').firstMatch(text);
    if (match != null) {
      final steamId = match.group(1)!;
      try {
        html.window.localStorage.remove('playcash_steam_auth_id');
      } catch (_) {}
      _cleanup();
      completer.complete(steamId);
    }
  }

  // 1. Storage 이벤트 구독
  _storageSub = html.window.onStorage.listen((event) {
    if (event.key == 'playcash_steam_auth_id') {
      completeWithCandidate(event.newValue);
    }
  });

  // 2. window.postMessage 구독
  _msgSub = html.window.onMessage.listen((event) {
    final data = event.data;
    if (data is Map) {
      if (data['type'] == 'PLAYCASH_STEAM_AUTH') {
        completeWithCandidate(data['steamId']?.toString());
      }
    } else if (data != null) {
      final str = data.toString();
      if (str.contains('PLAYCASH_STEAM_AUTH')) {
        completeWithCandidate(str);
      }
    }
  });

  // 3. BroadcastChannel 구독
  try {
    _bc = html.BroadcastChannel('playcash_steam_auth');
    _bcSub = _bc!.onMessage.listen((event) {
      final data = event.data;
      if (data is Map) {
        completeWithCandidate(data['steamId']?.toString());
      } else if (data != null) {
        completeWithCandidate(data.toString());
      }
    });
  } catch (_) {}

  // 4. 200ms 폴링 (같은 origin의 localStorage 변경 즉시 감지)
  _activeTimer = Timer.periodic(const Duration(milliseconds: 200), (_) {
    try {
      final val = html.window.localStorage['playcash_steam_auth_id'];
      if (val != null && val.isNotEmpty) {
        completeWithCandidate(val);
      }
    } catch (_) {}
  });

  // 5. 스팀 로그인 팝업 창 오픈
  _popupWindow = html.window.open(
    authUrl.toString(),
    'PlayCashSteamLogin',
    'width=560,height=720,left=200,top=100,menubar=no,toolbar=no,location=yes,status=no',
  );

  return completer.future;
}
