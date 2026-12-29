import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;
import 'package:kabar/core/config/app_config.dart';
import 'package:kabar/core/utils/boot_metrics.dart';
import 'package:shared_preferences/shared_preferences.dart';

const String _googleWebServerClientId =
    '773511791902-3h84bnukl5n4arpqeeigvu5utl5jn93a.apps.googleusercontent.com';

class AuthRepository {
  AuthRepository();

  bool _googleSignInInitialized = false;

  bool get isFirebaseReady => Firebase.apps.isNotEmpty;

  FirebaseAuth get _auth => FirebaseAuth.instance;
  FirebaseFirestore get _firestore => FirebaseFirestore.instance;

  static String currentDeviceKey() {
    if (!kIsWeb) {
      return defaultTargetPlatform == TargetPlatform.iOS
          ? 'ios_app'
          : 'android_apk';
    }
    final env = detectBootEnvironment();
    if (env.isIosBrowser) return 'ios_pwa';
    if (env.isAndroidBrowser) return 'android_pwa';
    return 'web_browser';
  }

  Stream<User?> authStateChanges() {
    if (!isFirebaseReady) return Stream<User?>.value(null);
    return _auth.authStateChanges();
  }

  User? get currentUser => isFirebaseReady ? _auth.currentUser : null;

  Future<UserCredential> signInWithEmail({
    required String email,
    required String password,
  }) async {
    final cred = await _auth.signInWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
    await ensureUserDocument(cred.user!);
    return cred;
  }

  Future<UserCredential> registerWithEmail({
    required String displayName,
    required String email,
    required String password,
  }) async {
    final cred = await _auth.createUserWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
    final cleanName = displayName.trim();
    if (cleanName.isNotEmpty) {
      await cred.user!.updateDisplayName(cleanName);
    }
    await ensureUserDocument(cred.user!, overrideName: cleanName);
    return cred;
  }

  Future<void> sendPasswordResetEmail(String email) async {
    final clean = email.trim();
    if (clean.isEmpty) {
      throw FirebaseAuthException(
        code: 'invalid-email',
        message: 'Tulis alamat email akunmu dulu ya.',
      );
    }
    if (!isFirebaseReady) return;
    await _auth.sendPasswordResetEmail(email: clean);
  }

  Future<UserCredential?> signInWithGoogle() async {
    if (kIsWeb) {
      final provider = GoogleAuthProvider();
      try {
        final cred = await _auth.signInWithPopup(provider);
        if (cred.user != null) {
          await ensureUserDocument(cred.user!);
        }
        return cred;
      } on FirebaseAuthException catch (e) {
        if (e.code == 'popup-blocked' ||
            e.code == 'operation-not-supported-in-this-environment') {
          await _auth.signInWithRedirect(provider);
          return null;
        }
        rethrow;
      }
    }

    // Native Google Sign-In (Android & iOS) via google_sign_in v7+
    if (!_googleSignInInitialized) {
      await GoogleSignIn.instance.initialize(
        clientId: defaultTargetPlatform == TargetPlatform.iOS
            ? Firebase.app().options.iosClientId
            : null,
        serverClientId: _googleWebServerClientId,
      );
      _googleSignInInitialized = true;
    }

    final googleUser = await GoogleSignIn.instance.authenticate();
    final idToken = googleUser.authentication.idToken;
    if (idToken == null || idToken.isEmpty) {
      throw FirebaseAuthException(
        code: 'missing-id-token',
        message: 'Belum bisa nyambung ke Google. Coba lagi sebentar ya.',
      );
    }

    final credential = GoogleAuthProvider.credential(idToken: idToken);
    final userCred = await _auth.signInWithCredential(credential);
    if (userCred.user != null) {
      await ensureUserDocument(userCred.user!);
    }
    return userCred;
  }

  Future<void> ensureUserDocument(User user, {String? overrideName}) async {
    if (!isFirebaseReady) return;
    final docRef = _firestore.collection('users').doc(user.uid);
    final snapshot = await docRef.get();
    final tzOffsetMinutes = DateTime.now().timeZoneOffset.inMinutes;
    final fallbackName = (overrideName?.trim().isNotEmpty ?? false)
        ? overrideName!.trim()
        : (user.displayName?.trim().isNotEmpty ?? false)
        ? user.displayName!.trim()
        : (user.email?.split('@').first ?? 'Kamu');

    if (!snapshot.exists) {
      await docRef.set({
        'displayName': fallbackName,
        'email': user.email ?? '',
        'coupleId': null,
        'fcmTokens': <String, dynamic>{},
        'quietHours': {
          'enabled': true,
          'start': '23:00',
          'end': '07:30',
          'timezoneOffsetMinutes': tzOffsetMinutes,
        },
        'nudgeSettings': {
          'pausedUntil': null,
          'intensity': 'normal',
          'idleNudgeEnabled': true,
          'idleNudgeHours': 4,
        },
        'updatedAt': FieldValue.serverTimestamp(),
      });
    } else {
      final data = snapshot.data() ?? <String, dynamic>{};
      final patch = <String, dynamic>{};
      if (overrideName != null && overrideName.trim().isNotEmpty) {
        patch['displayName'] = overrideName.trim();
      } else if ((data['displayName'] as String?)?.trim().isEmpty ?? true) {
        patch['displayName'] = fallbackName;
      }
      if (data['quietHours'] == null) {
        patch['quietHours'] = {
          'enabled': true,
          'start': '23:00',
          'end': '07:30',
          'timezoneOffsetMinutes': tzOffsetMinutes,
        };
      } else {
        final qh = data['quietHours'] as Map<String, dynamic>;
        if (qh['timezoneOffsetMinutes'] != tzOffsetMinutes) {
          patch['quietHours'] = {
            ...qh,
            'timezoneOffsetMinutes': tzOffsetMinutes,
          };
        }
      }
      if (data['nudgeSettings'] == null) {
        patch['nudgeSettings'] = {
          'pausedUntil': null,
          'intensity': 'normal',
          'idleNudgeEnabled': true,
          'idleNudgeHours': 4,
        };
      }
      if (patch.isNotEmpty) {
        patch['updatedAt'] = FieldValue.serverTimestamp();
        await docRef.set(patch, SetOptions(merge: true));
      }
    }
  }

  Future<String?> registerPushTokenForCurrentUser({
    bool requestPermissionIfNeeded = false,
  }) async {
    final user = currentUser;
    if (user == null || !isFirebaseReady) return null;

    final messaging = FirebaseMessaging.instance;
    NotificationSettings settings = await messaging.getNotificationSettings();

    final alreadyAllowed =
        settings.authorizationStatus == AuthorizationStatus.authorized ||
        settings.authorizationStatus == AuthorizationStatus.provisional;

    if (!alreadyAllowed) {
      if (!requestPermissionIfNeeded) return null;
      settings = await messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );
      final granted =
          settings.authorizationStatus == AuthorizationStatus.authorized ||
          settings.authorizationStatus == AuthorizationStatus.provisional;
      if (!granted) return null;
    }

    if (kIsWeb && !AppConfig.hasVapidKey) return null;

    // ignore: deprecated_member_use
    final token = await messaging.getToken(
      vapidKey: kIsWeb ? AppConfig.webVapidKey : null,
    );
    if (token == null || token.isEmpty) return null;

    // Skip redundant Firestore write on cold start when this device's token is unchanged
    final deviceKey = currentDeviceKey();
    final cacheKey = 'brb_last_fcm_token_${user.uid}_$deviceKey';
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getString(cacheKey) == token) {
        return token;
      }
    } catch (_) {}

    await saveDeviceToken(uid: user.uid, token: token);
    return token;
  }

  Future<void> saveDeviceToken({
    required String uid,
    required String token,
  }) async {
    final deviceKey = currentDeviceKey();
    await _firestore.collection('users').doc(uid).set(
      {
        'fcmTokens': {
          deviceKey: {
            'token': token,
            'platform': deviceKey,
            'updatedAt': FieldValue.serverTimestamp(),
          },
        },
        'updatedAt': FieldValue.serverTimestamp(),
      },
      SetOptions(merge: true),
    );
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('brb_last_fcm_token_${uid}_$deviceKey', token);
      // Re-enable Cron hasPushTokens flag if user is already paired
      final userSnap = await _firestore.collection('users').doc(uid).get();
      final coupleId = (userSnap.data()?['coupleId'] as String?)?.trim() ?? '';
      if (coupleId.isNotEmpty) {
        await _firestore.collection('couples').doc(coupleId).update({
          'members.$uid.nudgePrefs.hasPushTokens': true,
        });
      }
    } catch (_) {}
  }

  Future<void> signOut() async {
    if (!isFirebaseReady) return;
    final user = _auth.currentUser;
    if (user != null) {
      // Best-effort cleanup of this device's push token before signing out
      try {
        final deviceKey = currentDeviceKey();
        await _firestore.collection('users').doc(user.uid).update({
          'fcmTokens.$deviceKey': FieldValue.delete(),
          'updatedAt': FieldValue.serverTimestamp(),
        });
        final prefs = await SharedPreferences.getInstance();
        await prefs.remove('brb_last_fcm_token_${user.uid}_$deviceKey');
      } catch (_) {}
    }
    if (!kIsWeb && _googleSignInInitialized) {
      try {
        await GoogleSignIn.instance.signOut();
      } catch (_) {}
    }
    await _auth.signOut();
  }

  /// Permanently unpairs, deletes Firestore profile, and deletes Firebase Auth account via Worker.
  Future<void> deleteAccountPermanently() async {
    if (!isFirebaseReady) return;
    final user = _auth.currentUser;
    if (user == null) return;
    if (!AppConfig.hasWorkerUrl) {
      throw const FormatException(
        'Fitur hapus akun lagi belum bisa dipakai. Coba lagi nanti ya.',
      );
    }

    final idToken = await user.getIdToken(true);
    if (idToken == null || idToken.isEmpty) {
      throw const FormatException('Sesi masuknya habis. Coba masuk lagi ya.');
    }

    final uri = Uri.parse('${AppConfig.workerBaseUrl.trim()}/api/account/delete');
    final response = await http
        .post(
          uri,
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $idToken',
          },
          body: jsonEncode(const <String, dynamic>{}),
        )
        .timeout(const Duration(seconds: 15));

    if (response.statusCode >= 400) {
      throw const FormatException(
        'Belum berhasil menghapus akun. Coba lagi sebentar ya.',
      );
    }

    if (!kIsWeb && _googleSignInInitialized) {
      try {
        await GoogleSignIn.instance.signOut();
      } catch (_) {}
    }
    await _auth.signOut();
  }

  static String friendlyError(Object error) {
    if (error is GoogleSignInException) {
      if (error.code == GoogleSignInExceptionCode.canceled) {
        return 'Masuk lewat Google dibatalin.';
      }
      return 'Belum berhasil masuk lewat Google. Coba lagi sebentar ya.';
    }
    if (error is FirebaseAuthException) {
      return switch (error.code) {
        'invalid-email' => 'Format email sepertinya kurang pas nih.',
        'user-not-found' || 'invalid-credential' =>
          'Email atau kata sandinya belum cocok. Coba cek lagi ya.',
        'wrong-password' => 'Kata sandinya belum cocok. Coba lagi ya.',
        'email-already-in-use' =>
          'Email ini udah terdaftar. Pindah ke tab Masuk aja ya.',
        'weak-password' => 'Kata sandi minimal 6 karakter ya.',
        'popup-closed-by-user' => 'Masuk lewat Google dibatalin.',
        'missing-id-token' =>
          'Belum bisa nyambung ke Google. Coba lagi sebentar ya.',
        'too-many-requests' =>
          'Terlalu banyak percobaan. Tunggu sebentar lalu coba lagi ya.',
        _ => 'Belum berhasil masuk. Coba lagi sebentar ya.',
      };
    }
    return 'Ada kendala jaringan. Coba cek sinyal sebentar ya.';
  }
}

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return AuthRepository();
});

final authStateProvider = StreamProvider<User?>((ref) {
  return ref.watch(authRepositoryProvider).authStateChanges();
});
