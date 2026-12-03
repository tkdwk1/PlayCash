import 'dart:convert';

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
  });
}
