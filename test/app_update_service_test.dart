import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:playcash/services/app_update_service.dart';

void main() {
  group('AppUpdateService', () {
    test('AppUpdateInfo.fromJson 및 버전 비교가 정상 동작한다', () {
      final newer = AppUpdateInfo.fromJson({
        'version': '0.1.5',
        'buildNumber': AppUpdateService.currentBuildNumber + 1,
        'downloadUrl': 'https://playcash-app.web.app/downloads/playcash-latest.apk',
        'releaseNotes': '새 기능 업데이트',
      });
      expect(newer.version, '0.1.5');
      expect(newer.isNewerThan(AppUpdateService.currentBuildNumber), isTrue);

      final same = AppUpdateInfo.fromJson({
        'version': AppUpdateService.currentVersion,
        'buildNumber': AppUpdateService.currentBuildNumber,
        'downloadUrl': 'https://playcash-app.web.app/downloads/playcash-latest.apk',
      });
      expect(same.isNewerThan(AppUpdateService.currentBuildNumber), isFalse);
    });

    test('fetchLatest가 latest.json 응답을 파싱한다', () async {
      final mockClient = MockClient((req) async {
        expect(req.url.path, '/downloads/latest.json');
        return http.Response(
          utf8.encode(
            jsonEncode({
              'version': '0.1.5',
              'buildNumber': 99,
              'downloadUrl': 'https://playcash-app.web.app/downloads/playcash-latest.apk',
              'releaseNotes': '버그 수정',
            }),
          ).toString(),
          200,
        );
      });

      final client = MockClient((req) async {
        return http.Response.bytes(
          utf8.encode(
            jsonEncode({
              'version': '0.1.5',
              'buildNumber': 99,
              'downloadUrl': 'https://playcash-app.web.app/downloads/playcash-latest.apk',
              'releaseNotes': '버그 수정',
            }),
          ),
          200,
        );
      });

      final info = await AppUpdateService.fetchLatest(client: client);
      expect(info, isNotNull);
      expect(info!.version, '0.1.5');
      expect(info.buildNumber, 99);
      expect(info.releaseNotes, '버그 수정');
      mockClient.close();
    });

    testWidgets('강제 업데이트 팝업에는 나중에 버튼이 없고 뒤로가기·바깥 터치·다운로드 후에도 닫히지 않는다',
        (tester) async {
      Uri? launchedUri;
      const info = AppUpdateInfo(
        version: '9.9.9',
        buildNumber: 999,
        downloadUrl: 'https://playcash-app.web.app/downloads/playcash-latest.apk',
        releaseNotes: '필수 보안 업데이트',
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: ElevatedButton(
                onPressed: () => AppUpdateService.showForceUpdateDialog(
                  context,
                  info,
                  onLaunchDownload: (uri) async {
                    launchedUri = uri;
                    return true;
                  },
                ),
                child: const Text('열기'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('열기'));
      await tester.pumpAndSettle();

      // '나중에' 버튼 없음, '업데이트 받기' 버튼만 존재
      expect(find.text('나중에'), findsNothing);
      expect(find.text('업데이트 받기'), findsOneWidget);

      // 바깥 배경(배리어) 터치 시 닫히지 않음
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(find.text('업데이트 받기'), findsOneWidget);

      // 뒤로가기(maybePop) 시도 시에도 닫히지 않음
      final navigator = tester.state<NavigatorState>(find.byType(Navigator));
      await navigator.maybePop();
      await tester.pumpAndSettle();
      expect(find.text('업데이트 받기'), findsOneWidget);

      // 업데이트 받기 탭 시 다운로드 URL만 실행하고 팝업은 유지
      await tester.tap(find.text('업데이트 받기'));
      await tester.pumpAndSettle();
      expect(
        launchedUri?.toString(),
        'https://playcash-app.web.app/downloads/playcash-latest.apk',
      );
      expect(find.text('업데이트 받기'), findsOneWidget);
    });
  });
}
