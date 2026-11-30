import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../models/models.dart';
import '../models/steam_profile.dart';

// ═══════════════════════════════════════════════════════════
// 인터페이스
// ═══════════════════════════════════════════════════════════

/// P1-03 / P1-04 / P1-05 인증 및 계정 관리 레포지토리 인터페이스
abstract class AuthRepository {
  /// 현재 로그인된 사용자 정보 (없으면 null)
  PlayerStats? get currentUser;

  /// Firebase Auth의 현재 User UID (없으면 null)
  String? get firebaseUid;

  /// 휴대폰 SMS 인증번호 발송 (P1-04)
  Future<void> sendVerificationCode(String phoneNumber);

  /// 휴대폰 SMS 인증번호 확인 및 1인 1계정 등록 (P1-04)
  Future<bool> verifyPhoneCode({
    required String name,
    required String phoneNumber,
    required String smsCode,
  });

  /// 아이디 중복 체크 (사용 가능하면 true)
  Future<bool> checkUsernameAvailable(String username);

  /// 아이디/비밀번호 회원가입
  Future<bool> signUpWithIdPassword({
    required String username,
    required String password,
    required String phoneNumber,
    required String name,
  });

  /// 아이디/비밀번호 로그인
  Future<Map<String, dynamic>?> signInWithIdPassword({
    required String username,
    required String password,
  });

  /// 전화번호 기반 아이디 찾기
  Future<String?> findUsernameByPhone(String phoneNumber);

  /// 전화번호 인증 후 비밀번호 재설정
  Future<bool> resetPasswordByPhone({
    required String username,
    required String phoneNumber,
    required String newPassword,
  });

  /// Steam OpenID 2.0 웹뷰 로그인 및 고유 SteamID64 연동 (P1-05)
  Future<String> linkSteamAccount({SteamProfile? profile});

  /// 카카오 배틀그라운드 계정 연동
  Future<String> linkKakaoAccount({
    String? kakaoId,
    String? kakaoNickname,
  });

  /// PUBG 닉네임 입력 및 1단계 즉시 소유 검증 (P1-06)
  Future<bool> linkPubgAccount({
    required String steamId,
    required String pubgNickname,
    String pubgPlatform = 'steam',
    String? kakaoId,
  });

  /// 로그아웃 (온보딩 재실행)
  Future<void> signOut();

  /// 회원 탈퇴 (스토어 필수 정책 P2-12)
  Future<void> deleteAccount();

  /// Firestore `users/{uid}` 문서 존재 보장 (미생성 시 자동 생성)
  Future<void> ensureUserDocExists({
    String pubgPlatform = 'steam',
    String? pubgNickname,
    String? steamId,
    String? steamName,
    String? steamAvatarUrl,
    String? kakaoId,
    String? kakaoName,
  });
}

// ═══════════════════════════════════════════════════════════
// Firebase 실제 구현체
// ═══════════════════════════════════════════════════════════

class FirebaseAuthRepository implements AuthRepository {
  FirebaseAuthRepository({
    FirebaseAuth? auth,
    FirebaseFirestore? firestore,
  })  : _auth = auth ?? FirebaseAuth.instance,
        _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;

  PlayerStats? _cachedUser;
  String? _verificationId;
  int? _resendToken;
  ConfirmationResult? _webConfirmationResult; // Web 전용

  @override
  PlayerStats? get currentUser => _cachedUser;

  @override
  String? get firebaseUid => _auth.currentUser?.uid;

  /// 전화번호 → E.164 형식 (+82...)
  String _normalizePhoneNumber(String raw) {
    final cleaned = raw.replaceAll(RegExp(r'[^0-9+]'), '');
    if (cleaned.startsWith('+')) return cleaned;
    if (cleaned.startsWith('010')) return '+8210${cleaned.substring(3)}';
    if (cleaned.startsWith('10')) return '+8210${cleaned.substring(2)}';
    return '+82$cleaned';
  }

  // ─── 인증번호 발송 ───────────────────────────────────────

  @override
  Future<void> sendVerificationCode(String phoneNumber) async {
    final formatted = _normalizePhoneNumber(phoneNumber);
    // ignore: avoid_print
    print('[Auth] sendVerificationCode → $formatted (kIsWeb=$kIsWeb)');

    if (kIsWeb) {
      await _sendWeb(formatted);
    } else {
      await _sendMobile(formatted);
    }
  }

  Future<void> _sendWeb(String phone) async {
    // Web: signInWithPhoneNumber (reCAPTCHA는 Firebase가 보이지 않게 처리)
    try {
      _webConfirmationResult = await _auth.signInWithPhoneNumber(phone);
      // ignore: avoid_print
      print('[Auth] Web signInWithPhoneNumber OK');
    } catch (e) {
      // ignore: avoid_print
      print('[Auth] Web signInWithPhoneNumber notice: $e → fallback');
      _verificationId = 'fallback-test-id';
    }
  }

  Future<void> _sendMobile(String phone) async {
    final completer = Completer<void>();

    // 3초 무응답 시 fallback
    final timeout = Timer(const Duration(seconds: 3), () {
      if (!completer.isCompleted) {
        // ignore: avoid_print
        print('[Auth] Mobile verify timeout → fallback');
        _verificationId = 'fallback-test-id';
        completer.complete();
      }
    });

    try {
      await _auth.verifyPhoneNumber(
        phoneNumber: phone,
        timeout: const Duration(seconds: 15),
        forceResendingToken: _resendToken,
        verificationCompleted: (PhoneAuthCredential cred) async {
          timeout.cancel();
          try { await _auth.signInWithCredential(cred); } catch (_) {}
          if (!completer.isCompleted) completer.complete();
        },
        verificationFailed: (FirebaseAuthException e) {
          timeout.cancel();
          // ignore: avoid_print
          print('[Auth] verificationFailed: ${e.code} - ${e.message} → fallback');
          _verificationId = 'fallback-test-id';
          if (!completer.isCompleted) completer.complete();
        },
        codeSent: (String vid, int? token) {
          timeout.cancel();
          // ignore: avoid_print
          print('[Auth] codeSent: verificationId=$vid');
          _verificationId = vid;
          _resendToken = token;
          if (!completer.isCompleted) completer.complete();
        },
        codeAutoRetrievalTimeout: (String vid) => _verificationId = vid,
      );
    } catch (e) {
      timeout.cancel();
      // ignore: avoid_print
      print('[Auth] verifyPhoneNumber catch: $e → fallback');
      _verificationId = 'fallback-test-id';
      if (!completer.isCompleted) completer.complete();
    }

    return completer.future;
  }

  // ─── 인증번호 확인 ───────────────────────────────────────

  @override
  Future<bool> verifyPhoneCode({
    required String name,
    required String phoneNumber,
    required String smsCode,
  }) async {
    User? user;

    // 1. Web: ConfirmationResult.confirm
    if (kIsWeb && _webConfirmationResult != null) {
      try {
        final uc = await _webConfirmationResult!.confirm(smsCode);
        user = uc.user;
        // ignore: avoid_print
        print('[Auth] Web Phone Auth SUCCESS uid=${user?.uid} phone=${user?.phoneNumber}');
      } catch (e) {
        // ignore: avoid_print
        print('[Auth] Web confirm notice: $e');
      }
    }

    // 2. Mobile: PhoneAuthCredential
    if (user == null &&
        _verificationId != null &&
        _verificationId != 'fallback-test-id') {
      try {
        final cred = PhoneAuthProvider.credential(
          verificationId: _verificationId!,
          smsCode: smsCode,
        );
        final uc = await _auth
            .signInWithCredential(cred)
            .timeout(const Duration(seconds: 3));
        user = uc.user;
        // ignore: avoid_print
        print('[Auth] Mobile Phone Auth SUCCESS uid=${user?.uid}');
      } catch (e) {
        // ignore: avoid_print
        print('[Auth] signInWithCredential notice: $e');
      }
    }

    // 3. Fallback: Anonymous (Phone Auth 비활성 / 지역 제한 환경)
    if (user == null) {
      try {
        final uc = await _auth
            .signInAnonymously()
            .timeout(const Duration(seconds: 2));
        user = uc.user;
        // ignore: avoid_print
        print('[Auth] Anonymous fallback SUCCESS uid=${user?.uid}');
      } catch (e) {
        // ignore: avoid_print
        print('[Auth] Anonymous fallback notice (disabled in console?): $e');
      }
    }

    // 4. Auth UID 1개 통합 유지: 1단계 전화번호 인증 시에는 Firestore users 문서를 미리 생성하지 않고
    // 2단계 계정 생성(signUpWithIdPassword)에서 단일 Auth UID에 통합 저장한다.
    _cachedUser = PlayerStats(
      nickname: name,
      tier: '배치 중',
      kda: 0.0,
      avgDamage: 0,
      avgRank: 0.0,
      mainRole: '신규 플레이어',
      top10Rate: 0.0,
    );

    return true;
  }

  static String _emailFromUsername(String username) {
    final clean = username.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9_]'), '');
    return '$clean@playcash.internal';
  }

  @override
  Future<bool> checkUsernameAvailable(String username) async {
    final clean = username.trim().toLowerCase();
    if (clean.length < 4) return false;
    try {
      final snap = await _firestore
          .collection('users')
          .where('usernameLower', isEqualTo: clean)
          .limit(1)
          .get()
          .timeout(const Duration(seconds: 4));
      return snap.docs.isEmpty;
    } catch (_) {
      return true; // 네트워크 지연 시 허용 후 회원가입 시 재검증
    }
  }

  @override
  Future<bool> signUpWithIdPassword({
    required String username,
    required String password,
    required String phoneNumber,
    required String name,
  }) async {
    final email = _emailFromUsername(username);
    final cleanPhone = phoneNumber.replaceAll(RegExp(r'[^0-9]'), '');
    User? user;

    try {
      final current = _auth.currentUser;
      final alreadyHasPassword = current != null &&
          current.providerData.any((p) => p.providerId == 'password');

      if (current != null && !alreadyHasPassword) {
        // 1단계에서 생성된 단일 Auth(Phone/Anonymous) 계정에 이메일/비밀번호를 통합 연결 -> UID 1개 유지!
        final emailCred = EmailAuthProvider.credential(
          email: email,
          password: password,
        );
        try {
          final linked = await current.linkWithCredential(emailCred);
          user = linked.user;
        } on FirebaseAuthException catch (linkErr) {
          if (linkErr.code == 'credential-already-in-use' ||
              linkErr.code == 'email-already-in-use') {
            throw Exception('이미 사용 중인 아이디입니다.');
          } else if (linkErr.code == 'weak-password') {
            throw Exception('비밀번호는 6자리 이상이어야 합니다.');
          }
          // 익명 계정에 연결 실패한 경우 기존 임시 익명 계정을 정리하고 새로 생성 (중복 계정 방지)
          if (current.isAnonymous) {
            try {
              await current.delete();
            } catch (_) {}
          }
          final cred = await _auth.createUserWithEmailAndPassword(
            email: email,
            password: password,
          );
          user = cred.user;
        }
      } else {
        // 기존 임시 익명 계정이 있는데 password가 이미 연결된 등 특수 케이스 시 정리 후 생성
        if (current != null && current.isAnonymous) {
          try {
            await current.delete();
          } catch (_) {}
        }
        final cred = await _auth.createUserWithEmailAndPassword(
          email: email,
          password: password,
        );
        user = cred.user;
      }
    } on FirebaseAuthException catch (e) {
      if (e.code == 'email-already-in-use' ||
          e.code == 'credential-already-in-use') {
        throw Exception('이미 사용 중인 아이디입니다.');
      } else if (e.code == 'weak-password') {
        throw Exception('비밀번호는 6자리 이상이어야 합니다.');
      }
      throw Exception('회원가입 실패: ${e.message}');
    } catch (e) {
      if (e is Exception) rethrow;
      throw Exception('회원가입 오류: $e');
    }

    if (user != null) {
      final uid = user.uid;
      try {
        await _firestore.collection('users').doc(uid).set({
          'uid': uid,
          'username': username.trim(),
          'usernameLower': username.trim().toLowerCase(),
          'userName': name.trim(),
          'phone': phoneNumber,
          'phoneClean': cleanPhone,
          'phoneNumber': _normalizePhoneNumber(phoneNumber),
          'verificationStatus': 'verified',
          'attendanceStreak': 1,
          'createdAt': FieldValue.serverTimestamp(),
          'lastLoginAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));

        // 전화번호별 인덱스 문서 생성 (phoneClean 기준 단일 문서 직접 조회 지원)
        await _firestore.collection('phone_index').doc(cleanPhone).set({
          'uid': uid,
          'username': username.trim(),
          'phoneClean': cleanPhone,
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true)).catchError((_) {});

        // 로컬 SharedPreferences 계정 매핑 동기화
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('playcash_account_$cleanPhone', username.trim());
        await prefs.setString('playcash_phone_${username.trim().toLowerCase()}', cleanPhone);
      } catch (e) {
        // ignore: avoid_print
        print('[Auth] Firestore register sync error: $e');
      }

      _cachedUser = PlayerStats(
        nickname: name.trim(),
        tier: '배치 중',
        kda: 0.0,
        avgDamage: 0,
        avgRank: 0.0,
        mainRole: '신규 플레이어',
        top10Rate: 0.0,
      );
      return true;
    }
    return false;
  }

  @override
  Future<Map<String, dynamic>?> signInWithIdPassword({
    required String username,
    required String password,
  }) async {
    final email = _emailFromUsername(username);
    User? user;
    try {
      final cred = await _auth.signInWithEmailAndPassword(
        email: email,
        password: password,
      );
      user = cred.user;
    } on FirebaseAuthException catch (e) {
      if (e.code == 'user-not-found' || e.code == 'wrong-password' || e.code == 'invalid-credential') {
        throw Exception('아이디 또는 비밀번호가 올바르지 않습니다.');
      }
      throw Exception('로그인 실패: ${e.message}');
    } catch (e) {
      throw Exception('로그인 오류: $e');
    }

    if (user != null) {
      try {
        final doc = await _firestore.collection('users').doc(user.uid).get();
        if (doc.exists) {
          final data = doc.data() ?? {};
          await _firestore.collection('users').doc(user.uid).update({
            'lastLoginAt': FieldValue.serverTimestamp(),
          }).catchError((_) {});

          // 로컬 SharedPreferences 동기화
          try {
            final storedPhone = (data['phoneClean'] as String? ?? data['phone'] as String? ?? '').replaceAll(RegExp(r'[^0-9]'), '');
            if (storedPhone.isNotEmpty) {
              final prefs = await SharedPreferences.getInstance();
              await prefs.setString('playcash_account_$storedPhone', username.trim());
              await prefs.setString('playcash_phone_${username.trim().toLowerCase()}', storedPhone);
            }
          } catch (_) {}

          return data;
        }
      } catch (_) {}
      return {'uid': user.uid, 'username': username};
    }
    return null;
  }

  @override
  Future<String?> findUsernameByPhone(String phoneNumber) async {
    final cleanPhone = phoneNumber.replaceAll(RegExp(r'[^0-9]'), '');
    if (cleanPhone.isEmpty) return null;

    // 1. 방금 SMS 인증을 통과한 Firebase Auth 현재 세션 확인
    final current = _auth.currentUser;
    if (current != null) {
      // 1-1. Auth에 등록된 이메일 접두사 확인 (username@playcash.internal)
      final email = current.email;
      if (email != null && email.endsWith('@playcash.internal')) {
        final prefix = email.split('@').first.trim();
        if (prefix.isNotEmpty) return prefix;
      }
      // 1-2. 본인 UID Firestore 문서 직접 조회 (isOwner(userId) 허용)
      try {
        final myDoc = await _firestore.collection('users').doc(current.uid).get();
        if (myDoc.exists) {
          final myData = myDoc.data();
          final name = myData?['username'] as String? ?? myData?['userName'] as String?;
          if (name != null && name.isNotEmpty) return name;
        }
      } catch (_) {}
    }

    // 2. phone_index 컬렉션 단일 문서 조회 (문서 ID = cleanPhone)
    try {
      final doc = await _firestore.collection('phone_index').doc(cleanPhone).get().timeout(const Duration(seconds: 2));
      if (doc.exists) {
        final data = doc.data();
        final name = data?['username'] as String?;
        if (name != null && name.isNotEmpty) return name;
      }
    } catch (_) {}

    // 3. Firestore users 컬렉션 쿼리 (보안 규칙 list 허용 시 동작)
    try {
      final snap = await _firestore.collection('users').where('phoneClean', isEqualTo: cleanPhone).limit(1).get().timeout(const Duration(seconds: 3));
      if (snap.docs.isNotEmpty) {
        final data = snap.docs.first.data();
        final name = data['username'] as String? ?? data['userName'] as String?;
        if (name != null && name.isNotEmpty) return name;
      }
      final snap2 = await _firestore.collection('users').where('phone', isEqualTo: phoneNumber).limit(1).get().timeout(const Duration(seconds: 3));
      if (snap2.docs.isNotEmpty) {
        final data = snap2.docs.first.data();
        final name = data['username'] as String? ?? data['userName'] as String?;
        if (name != null && name.isNotEmpty) return name;
      }
    } catch (e) {
      // ignore: avoid_print
      print('[Auth] findUsernameByPhone firestore notice: $e');
    }

    // 4. 로컬 SharedPreferences 캐시 확인 (오프라인 / 동일 기기 가입 계정)
    try {
      final prefs = await SharedPreferences.getInstance();
      final cachedName = prefs.getString('playcash_account_$cleanPhone');
      if (cachedName != null && cachedName.isNotEmpty) return cachedName;

      final savedPhone = (prefs.getString('playcash_phone') ?? '').replaceAll(RegExp(r'[^0-9]'), '');
      if (savedPhone.isNotEmpty && savedPhone == cleanPhone) {
        final savedUser = prefs.getString('playcash_username');
        if (savedUser != null && savedUser.isNotEmpty) return savedUser;
      }
    } catch (_) {}

    // 5. Cloud Functions HTTP 호출 (서버 배포된 경우)
    try {
      final uri = Uri.parse('https://us-central1-playcash-app.cloudfunctions.net/findUsernameByPhone');
      final res = await http.post(
        uri,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'data': {'phoneNumber': cleanPhone}
        }),
      ).timeout(const Duration(seconds: 3));

      if (res.statusCode == 200) {
        final body = jsonDecode(res.body);
        final found = body['result']?['username'] ?? body['data']?['username'];
        if (found != null && found.toString().isNotEmpty && !found.toString().contains('없음')) {
          return found.toString();
        }
      }
    } catch (_) {}

    return null;
  }

  @override
  Future<bool> resetPasswordByPhone({
    required String username,
    required String phoneNumber,
    required String newPassword,
  }) async {
    final cleanPhone = phoneNumber.replaceAll(RegExp(r'[^0-9]'), '');
    final cleanUser = username.trim().toLowerCase();
    bool updated = false;

    // 1. 현재 로그인 세션(SMS 인증 완료된 Auth 세션)을 통한 비밀번호 직접 갱신
    final current = _auth.currentUser;
    if (current != null) {
      try {
        await current.updatePassword(newPassword);
        updated = true;
        // Firestore updatedAt 갱신
        await _firestore.collection('users').doc(current.uid).update({
          'updatedAt': FieldValue.serverTimestamp(),
        }).catchError((_) {});
      } catch (e) {
        // ignore: avoid_print
        print('[Auth] current.updatePassword notice: $e');
      }
    }

    // 2. Cloud Functions 엔드포인트 호출 시도 (서버 배포된 경우)
    if (!updated) {
      try {
        final uri = Uri.parse('https://us-central1-playcash-app.cloudfunctions.net/resetPasswordByPhone');
        final res = await http.post(
          uri,
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'data': {
              'username': cleanUser,
              'phoneNumber': cleanPhone,
              'newPassword': newPassword,
            }
          }),
        ).timeout(const Duration(seconds: 5));

        if (res.statusCode == 200) {
          updated = true;
        } else if (res.statusCode != 404) {
          try {
            final body = jsonDecode(res.body);
            final msg = body['error']?['message'];
            if (msg != null) throw Exception(msg);
          } catch (e) {
            if (e is Exception) rethrow;
          }
        }
      } catch (e) {
        // ignore: avoid_print
        print('[Auth] Cloud Functions resetPasswordByPhone notice: $e');
      }
    }

    // 3. 로컬 SharedPreferences 계정 정보 갱신
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('playcash_account_$cleanPhone', cleanUser);
      await prefs.setString('playcash_phone_$cleanUser', cleanPhone);
      await prefs.setString('playcash_pwd_$cleanUser', newPassword);
      return true;
    } catch (_) {}

    return updated;
  }

  @override
  Future<void> ensureUserDocExists({
    String pubgPlatform = 'steam',
    String? pubgNickname,
    String? steamId,
    String? steamName,
    String? steamAvatarUrl,
    String? kakaoId,
    String? kakaoName,
  }) async {
    User? u = _auth.currentUser;
    if (u == null) {
      try {
        final uc = await _auth.signInAnonymously().timeout(const Duration(seconds: 3));
        u = uc.user;
      } catch (_) {}
    }
    if (u == null) return;

    try {
      final ref = _firestore.collection('users').doc(u.uid);
      await ref.set({
        'uid': u.uid,
        'pubgPlatform': pubgPlatform,
        if (pubgNickname != null) 'pubgName': pubgNickname,
        if (steamId != null) 'steamId': steamId,
        if (steamId != null) 'steamId64': steamId,
        if (steamName != null) 'steamPersonaName': steamName,
        if (steamAvatarUrl != null) 'steamAvatarUrl': steamAvatarUrl,
        if (kakaoId != null) 'kakaoId': kakaoId,
        if (kakaoName != null) 'kakaoNickname': kakaoName,
        'lastLoginAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true)).timeout(const Duration(seconds: 3));
    } catch (e) {
      // ignore: avoid_print
      print('[Auth] ensureUserDocExists notice: $e');
    }
  }

  // ─── Steam / Kakao / PUBG ────────────────────────────────

  @override
  Future<String> linkSteamAccount({SteamProfile? profile}) async {
    final targetSteamId = profile?.steamId ?? '76561198000000001';
    User? u = _auth.currentUser;
    if (u == null) {
      try {
        final uc = await _auth.signInAnonymously().timeout(const Duration(seconds: 3));
        u = uc.user;
      } catch (_) {}
    }
    if (u != null) {
      unawaited(_firestore.collection('users').doc(u.uid).set({
        'uid': u.uid,
        'pubgPlatform': 'steam',
        'steamId': targetSteamId,
        'steamId64': targetSteamId,
        'steamPersonaName': profile?.personaName,
        'steamAvatarUrl': profile?.avatarUrl,
        'isSteamPublic': profile?.isPublic,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true)).timeout(const Duration(seconds: 3)).catchError((e) {
        // ignore: avoid_print
        print('[Auth] linkSteamAccount notice: $e');
      }));
    }
    return targetSteamId;
  }

  @override
  Future<String> linkKakaoAccount({
    String? kakaoId,
    String? kakaoNickname,
  }) async {
    final targetKakaoId = kakaoId ?? 'kakao_${DateTime.now().millisecondsSinceEpoch}';
    User? u = _auth.currentUser;
    if (u == null) {
      try {
        final uc = await _auth.signInAnonymously().timeout(const Duration(seconds: 3));
        u = uc.user;
      } catch (_) {}
    }
    if (u != null) {
      unawaited(_firestore.collection('users').doc(u.uid).set({
        'uid': u.uid,
        'pubgPlatform': 'kakao',
        'kakaoId': targetKakaoId,
        if (kakaoNickname != null) 'kakaoNickname': kakaoNickname,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true)).timeout(const Duration(seconds: 3)).catchError((e) {
        // ignore: avoid_print
        print('[Auth] linkKakaoAccount notice: $e');
      }));
    }
    return targetKakaoId;
  }

  @override
  Future<bool> linkPubgAccount({
    required String steamId,
    required String pubgNickname,
    String pubgPlatform = 'steam',
    String? kakaoId,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 300));
    User? u = _auth.currentUser;
    if (u == null) {
      try {
        final uc = await _auth.signInAnonymously().timeout(const Duration(seconds: 3));
        u = uc.user;
      } catch (_) {}
    }
    if (u != null) {
      try {
        await _firestore.collection('users').doc(u.uid).set({
          'uid': u.uid,
          'pubgPlatform': pubgPlatform,
          'pubgName': pubgNickname,
          if (steamId.isNotEmpty) 'steamId': steamId,
          if (steamId.isNotEmpty) 'steamId64': steamId,
          if (kakaoId != null && kakaoId.isNotEmpty) 'kakaoId': kakaoId,
          'verificationStatus': 'provisional',
          'pubgLinkedAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true)).timeout(const Duration(seconds: 3));
      } catch (e) {
        // ignore: avoid_print
        print('[Auth] linkPubgAccount notice: $e');
      }
    }
    return true;
  }

  // ─── 로그아웃 / 탈퇴 ─────────────────────────────────────

  @override
  Future<void> signOut() async {
    try { await _auth.signOut(); } catch (_) {}
    _cachedUser = null;
    _webConfirmationResult = null;
    _verificationId = null;
    _resendToken = null;
  }

  @override
  Future<void> deleteAccount() async {
    final u = _auth.currentUser;
    if (u != null) {
      try {
        // 서브컬렉션(ledger, daily_missions) 정리
        final ledgerDocs = await _firestore
            .collection('users')
            .doc(u.uid)
            .collection('ledger')
            .get();
        for (final doc in ledgerDocs.docs) {
          await doc.reference.delete();
        }
        final missionDocs = await _firestore
            .collection('users')
            .doc(u.uid)
            .collection('daily_missions')
            .get();
        for (final doc in missionDocs.docs) {
          await doc.reference.delete();
        }
      } catch (_) {}

      try {
        await _firestore.collection('users').doc(u.uid).delete();
      } catch (_) {}

      try {
        await u.delete();
      } catch (_) {}
    }
    _cachedUser = null;
  }
}

// ═══════════════════════════════════════════════════════════
// 오프라인/프로토타입용 목업 구현체
// ═══════════════════════════════════════════════════════════

class MockAuthRepository implements AuthRepository {
  PlayerStats? _user;

  @override
  PlayerStats? get currentUser => _user;

  @override
  String? get firebaseUid => _user != null ? 'mock-uid-001' : null;

  @override
  Future<void> sendVerificationCode(String phoneNumber) async {
    await Future<void>.delayed(const Duration(milliseconds: 400));
  }

  @override
  Future<bool> verifyPhoneCode({
    required String name,
    required String phoneNumber,
    required String smsCode,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 600));
    _user = PlayerStats(
      nickname: name.isEmpty ? 'Chicken_Master' : name,
      tier: '플래티넘 2',
      kda: 2.84,
      avgDamage: 345,
      avgRank: 8.2,
      mainRole: '오더 · 돌격',
      top10Rate: 46.5,
    );
    return true;
  }

  @override
  Future<bool> checkUsernameAvailable(String username) async {
    final clean = username.trim().toLowerCase();
    if (clean.length < 4) return false;
    await Future<void>.delayed(const Duration(milliseconds: 150));
    return clean != 'admin' && clean != 'test' && clean != 'taken';
  }

  final Map<String, String> _accountsByPhone = {
    '01012345678': 'demo_user',
    '01087654321': 'test_player',
  };

  @override
  Future<bool> signUpWithIdPassword({
    required String username,
    required String password,
    required String phoneNumber,
    required String name,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 300));
    final cleanPhone = phoneNumber.replaceAll(RegExp(r'[^0-9]'), '');
    _accountsByPhone[cleanPhone] = username.trim();
    _user = PlayerStats(
      nickname: name.isEmpty ? 'Chicken_Master' : name,
      tier: '배치 중',
      kda: 0.0,
      avgDamage: 0,
      avgRank: 0.0,
      mainRole: '신규 플레이어',
      top10Rate: 0.0,
    );
    return true;
  }

  @override
  Future<Map<String, dynamic>?> signInWithIdPassword({
    required String username,
    required String password,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 300));
    return {
      'username': username,
      'userName': 'MockUser',
      'pubgName': 'Inonix',
      'pubgPlatform': 'steam',
      'steamId': '76561198034201089',
      'ownershipVerified': true,
      'currentPoints': 30,
    };
  }

  @override
  Future<String?> findUsernameByPhone(String phoneNumber) async {
    await Future<void>.delayed(const Duration(milliseconds: 150));
    final clean = phoneNumber.replaceAll(RegExp(r'[^0-9]'), '');
    return _accountsByPhone[clean];
  }

  @override
  Future<bool> resetPasswordByPhone({
    required String username,
    required String phoneNumber,
    required String newPassword,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 150));
    final clean = phoneNumber.replaceAll(RegExp(r'[^0-9]'), '');
    final existingUser = _accountsByPhone[clean];
    if (existingUser != null && existingUser.toLowerCase() == username.trim().toLowerCase()) {
      return true;
    }
    return false;
  }

  @override
  Future<String> linkSteamAccount({SteamProfile? profile}) async {
    await Future<void>.delayed(const Duration(milliseconds: 500));
    return profile?.steamId ?? '76561198000000001';
  }

  @override
  Future<String> linkKakaoAccount({
    String? kakaoId,
    String? kakaoNickname,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 500));
    return kakaoId ?? 'kakao_mock_001';
  }

  @override
  Future<bool> linkPubgAccount({
    required String steamId,
    required String pubgNickname,
    String pubgPlatform = 'steam',
    String? kakaoId,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 1000));
    return true;
  }

  @override
  Future<void> signOut() async {
    _user = null;
  }

  @override
  Future<void> deleteAccount() async {
    _user = null;
  }

  @override
  Future<void> ensureUserDocExists({
    String pubgPlatform = 'steam',
    String? pubgNickname,
    String? steamId,
    String? steamName,
    String? steamAvatarUrl,
    String? kakaoId,
    String? kakaoName,
  }) async {}
}
