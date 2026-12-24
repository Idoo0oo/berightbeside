import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:kabar/core/config/app_config.dart';
import 'package:kabar/features/photos/data/android_widget_sync.dart';

const String _inviteAlphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';

class PairingRepository {
  PairingRepository({http.Client? httpClient})
      : _httpClient = httpClient ?? http.Client();

  final http.Client _httpClient;

  void dispose() => _httpClient.close();

  FirebaseFirestore get _firestore => FirebaseFirestore.instance;
  FirebaseAuth get _auth => FirebaseAuth.instance;

  static String generateSixCharCode([Random? random]) {
    final rng = random ?? Random.secure();
    return List.generate(
      6,
      (_) => _inviteAlphabet[rng.nextInt(_inviteAlphabet.length)],
    ).join();
  }

  Future<String> createCoupleAndInvite({
    required String uid,
    required String displayName,
  }) async {
    final coupleRef = _firestore.collection('couples').doc();
    final code = generateSixCharCode();
    final expiresAt = Timestamp.fromDate(
      DateTime.now().add(const Duration(hours: 24)),
    );
    final tzOffsetMinutes = DateTime.now().timeZoneOffset.inMinutes;

    final batch = _firestore.batch();

    batch.set(coupleRef, {
      'memberUids': [uid],
      'createdAt': FieldValue.serverTimestamp(),
      'agreement': {
        'defaultCheckInHours': 4,
        'reminderGraceMinutes': 10,
      },
      'members': {
        uid: {
          'displayName': displayName,
          'mode': 'idle',
          'statusLabel': 'Baru gabung di brb!',
          'statusEmoji': 'wave',
          'etaAt': null,
          'lastCheckInAt': FieldValue.serverTimestamp(),
          'nudgeLevel': 0,
          'nudgeReason': null,
          'lastNudgeAt': null,
          'lastRequestAt': null,
          'extendedCount': 0,
          'nudgePrefs': {
            'pausedUntil': null,
            'idleNudgeEnabled': true,
            'idleNudgeHours': 4,
            'intensity': 'normal',
            'quietHours': {
              'enabled': true,
              'start': '23:00',
              'end': '07:30',
              'timezoneOffsetMinutes': tzOffsetMinutes,
            },
          },
        },
      },
      'pet': {
        'name': 'Mochi',
        'species': 'mochi_cat',
        'mood': 'happy',
        'vitality': 80,
        'stage': 'kitten',
        'totalCheckIns': 0,
        'lastInteractionAt': FieldValue.serverTimestamp(),
      },
    });

    batch.set(_firestore.collection('inviteCodes').doc(code), {
      'creatorUid': uid,
      'coupleId': coupleRef.id,
      'expiresAt': expiresAt,
      'used': false,
    });

    batch.set(
      _firestore.collection('users').doc(uid),
      {
        'coupleId': coupleRef.id,
        'activeInviteCode': code,
        'updatedAt': FieldValue.serverTimestamp(),
      },
      SetOptions(merge: true),
    );

    await batch.commit();
    return code;
  }

  /// Joins an existing 1-member couple via server-verified Worker endpoint `/api/pair/join`.
  Future<void> joinWithInviteCode({
    required String rawCode,
    required String uid,
    required String displayName,
  }) async {
    final code =
        rawCode.trim().toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
    if (code.length != 6) {
      throw const FormatException('Kode undangan harus 6 huruf/angka ya.');
    }
    if (!AppConfig.hasWorkerUrl) {
      throw const FormatException(
        'Fitur sambung pasangan lagi belum siap. Coba lagi nanti ya.',
      );
    }
    final idToken = await _auth.currentUser?.getIdToken();
    if (idToken == null || idToken.isEmpty) {
      throw const FormatException('Akunmu perlu masuk ulang dulu ya.');
    }

    final uri = Uri.parse('${AppConfig.workerBaseUrl.trim()}/api/pair/join');
    final response = await _httpClient
        .post(
          uri,
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $idToken',
          },
          body: jsonEncode({
            'code': code,
            'displayName': displayName,
          }),
        )
        .timeout(const Duration(seconds: 12));

    if (response.statusCode >= 400) {
      String message = 'Kode belum bisa dihubungkan. Cek lagi kodenya ya.';
      try {
        final decoded = jsonDecode(response.body) as Map<String, dynamic>;
        final err = decoded['error'] as String?;
        if (err != null && err.trim().isNotEmpty) {
          message = err;
        }
      } catch (_) {}
      throw FormatException(message);
    }
  }

  /// Safely unpairs both members via server-verified Worker endpoint `/api/pair/unpair`.
  Future<void> unpairCouple() async {
    if (!AppConfig.hasWorkerUrl) return;
    final idToken = await _auth.currentUser?.getIdToken();
    if (idToken == null || idToken.isEmpty) {
      throw const FormatException('Akunmu perlu masuk ulang dulu ya.');
    }

    final uri = Uri.parse('${AppConfig.workerBaseUrl.trim()}/api/pair/unpair');
    final response = await _httpClient
        .post(
          uri,
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $idToken',
          },
          body: jsonEncode(const <String, dynamic>{}),
        )
        .timeout(const Duration(seconds: 12));

    if (response.statusCode >= 400) {
      throw const FormatException('Belum bisa melepas koneksi. Coba lagi ya.');
    }
    unawaited(clearAndroidWidgetPhoto());
  }
}

final pairingRepositoryProvider = Provider<PairingRepository>((ref) {
  final repo = PairingRepository();
  ref.onDispose(repo.dispose);
  return repo;
});
