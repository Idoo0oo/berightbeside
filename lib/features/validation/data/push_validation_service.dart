import 'dart:convert';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:kabar/core/config/app_config.dart';

class PushPermissionResult {
  const PushPermissionResult({
    required this.isGranted,
    required this.statusMessage,
    this.fcmToken,
  });

  final bool isGranted;
  final String statusMessage;
  final String? fcmToken;
}

class PushTestResult {
  const PushTestResult({required this.success, required this.message});

  final bool success;
  final String message;
}

class PushValidationService {
  const PushValidationService();

  bool get isFirebaseReady => Firebase.apps.isNotEmpty;

  Future<PushPermissionResult> requestPermissionAndToken() async {
    if (!isFirebaseReady) {
      return const PushPermissionResult(
        isGranted: false,
        statusMessage:
            'Firebase belum terhubung. Ikuti SETUP_INFRA.md Bagian 1 lalu jalankan ulang.',
      );
    }

    try {
      final messaging = FirebaseMessaging.instance;
      final settings = await messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );

      final allowed =
          settings.authorizationStatus == AuthorizationStatus.authorized ||
          settings.authorizationStatus == AuthorizationStatus.provisional;

      if (!allowed) {
        return const PushPermissionResult(
          isGranted: false,
          statusMessage:
              'Izin notifikasi belum aktif. Aktifkan di Pengaturan HP lalu coba lagi.',
        );
      }

      if (kIsWeb && !AppConfig.hasVapidKey) {
        return const PushPermissionResult(
          isGranted: true,
          statusMessage:
              'Izin aktif, tapi KABAR_VAPID_KEY belum diisi (--dart-define).',
        );
      }

      // ignore: deprecated_member_use
      final token = await messaging.getToken(
        vapidKey: kIsWeb ? AppConfig.webVapidKey : null,
      );

      if (token == null || token.isEmpty) {
        return const PushPermissionResult(
          isGranted: true,
          statusMessage:
              'Izin aktif, tapi token belum muncul. Pastikan dibuka dari ikon Home Screen (iOS).',
        );
      }

      return PushPermissionResult(
        isGranted: true,
        fcmToken: token,
        statusMessage: 'Notifikasi aktif dan token perangkat siap diuji.',
      );
    } catch (e) {
      return PushPermissionResult(
        isGranted: false,
        statusMessage: 'Gagal meminta izin push: $e',
      );
    }
  }

  Future<PushTestResult> sendSelfTestPush({
    required String fcmToken,
    int delaySeconds = 6,
  }) async {
    if (!AppConfig.hasWorkerUrl) {
      return const PushTestResult(
        success: false,
        message: 'KABAR_WORKER_URL belum diisi.',
      );
    }

    final user = isFirebaseReady ? FirebaseAuth.instance.currentUser : null;
    final idToken = await user?.getIdToken();
    if (idToken == null || idToken.isEmpty) {
      return const PushTestResult(
        success: false,
        message: 'Harap login terlebih dahulu sebelum mengirim tes push.',
      );
    }

    final uri = Uri.parse('${AppConfig.workerBaseUrl.trim()}/api/test-push');
    try {
      final response = await http
          .post(
            uri,
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $idToken',
            },
            body: jsonEncode({
              'token': fcmToken,
              'title': 'Tes brb! dari Mochi 🐱',
              'body': 'Push masuk! Layar kunci berhasil ditembus.',
              'action': 'extend',
              'delaySeconds': delaySeconds,
            }),
          )
          .timeout(const Duration(seconds: 10));

      if (response.statusCode >= 200 && response.statusCode < 300) {
        return PushTestResult(
          success: true,
          message: delaySeconds > 0
              ? 'Terjadwal! Langsung keluar & kunci layar HP sekarang — push masuk dalam $delaySeconds detik.'
              : 'Push tes terkirim! Cek notifikasi HP kamu sekarang.',
        );
      }
      return PushTestResult(
        success: false,
        message: 'Server menolak (${response.statusCode}). Coba lagi sebentar.',
      );
    } catch (e) {
      return PushTestResult(
        success: false,
        message: 'Gagal menghubungi server: $e',
      );
    }
  }

  static String maskToken(String token) {
    if (token.length <= 16) return '***';
    return '${token.substring(0, 8)}...${token.substring(token.length - 6)}';
  }
}
