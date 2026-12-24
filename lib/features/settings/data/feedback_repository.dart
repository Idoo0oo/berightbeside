import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:kabar/core/config/app_config.dart';
import 'package:kabar/features/auth/data/auth_repository.dart';
import 'package:kabar/shared/widgets/kabar_icon_mapper.dart';

class SupporterDonation {
  const SupporterDonation({
    required this.id,
    required this.name,
    required this.message,
    required this.amount,
    this.createdAt,
  });

  final String id;
  final String name;
  final String message;
  final int amount;
  final DateTime? createdAt;

  String get formattedAmount => formatRupiah(amount);

  String get formattedDate {
    final dt = createdAt;
    if (dt == null) return '';
    return '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}';
  }

  static String formatRupiah(int amount) {
    if (amount <= 0) return 'Rp 0';
    final raw = amount.toString();
    final buffer = StringBuffer();
    for (var i = 0; i < raw.length; i++) {
      final posFromEnd = raw.length - i;
      buffer.write(raw[i]);
      if (posFromEnd > 1 && posFromEnd % 3 == 1) {
        buffer.write('.');
      }
    }
    return 'Rp ${buffer.toString()}';
  }
}

class FeedbackRepository {
  FeedbackRepository({http.Client? httpClient})
      : _httpClient = httpClient ?? http.Client();

  final http.Client _httpClient;

  void dispose() => _httpClient.close();

  bool get isFirebaseReady => Firebase.apps.isNotEmpty;
  FirebaseFirestore get _firestore => FirebaseFirestore.instance;
  FirebaseAuth get _auth => FirebaseAuth.instance;

  Future<void> sendFeedback({
    required String category,
    required String message,
    required String displayName,
  }) async {
    final cleanMessage = message.trim();
    if (cleanMessage.length < 3) {
      throw const FormatException('Tulis masukan minimal 3 karakter dulu ya.');
    }

    if (!isFirebaseReady || !AppConfig.hasWorkerUrl) {
      return;
    }

    final idToken = await _auth.currentUser?.getIdToken();
    if (idToken == null || idToken.isEmpty) {
      throw const FormatException('Masuk akun dulu buat kirim masukan ya.');
    }

    final uri = Uri.parse('${AppConfig.workerBaseUrl.trim()}/api/feedback');
    final response = await _httpClient
        .post(
          uri,
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $idToken',
          },
          body: jsonEncode({
            'category': category,
            'message': cleanMessage,
            'displayName': displayName,
            'platform': AuthRepository.currentDeviceKey(),
            'appVersion': AppConfig.appVersionLabel,
          }),
        )
        .timeout(const Duration(seconds: 12));

    if (response.statusCode >= 400) {
      throw const FormatException(
        'Masukan belum terkirim. Cek koneksi lalu coba lagi ya.',
      );
    }
  }

  Stream<List<SupporterDonation>> watchRecentSupporters() {
    if (!isFirebaseReady) {
      return Stream<List<SupporterDonation>>.value(const []);
    }

    return _firestore
        .collection('supporters')
        .orderBy('createdAt', descending: true)
        .limit(20)
        .snapshots()
        .map((snap) {
      return snap.docs.map((doc) {
        final d = doc.data();
        final rawAmount = d['amount'];
        final amount = rawAmount is num ? rawAmount.toInt() : 0;
        final createdTs = d['createdAt'] as Timestamp?;
        return SupporterDonation(
          id: doc.id,
          name: KabarIconMapper.cleanUiText(
            (d['name'] as String?)?.trim().isNotEmpty == true
                ? (d['name'] as String).trim()
                : 'Seseorang',
          ),
          message: KabarIconMapper.cleanUiText((d['message'] as String?) ?? ''),
          amount: amount,
          createdAt: createdTs?.toDate(),
        );
      }).toList();
    });
  }
}

final feedbackRepositoryProvider = Provider<FeedbackRepository>((ref) {
  final repo = FeedbackRepository();
  ref.onDispose(repo.dispose);
  return repo;
});

final supportersProvider =
    StreamProvider.autoDispose<List<SupporterDonation>>((ref) {
  return ref.watch(feedbackRepositoryProvider).watchRecentSupporters();
});
