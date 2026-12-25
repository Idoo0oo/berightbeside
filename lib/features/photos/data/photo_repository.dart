import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:kabar/core/config/app_config.dart';
import 'package:kabar/features/photos/data/photo_disk_cache.dart';
import 'package:kabar/features/photos/domain/photo_models.dart';

class PhotoRepository {
  PhotoRepository({http.Client? httpClient})
      : _httpClient = httpClient ?? http.Client();

  static const int _maxCachedPhotos = 24;

  final http.Client _httpClient;
  final LinkedHashMap<String, Uint8List> _memoryCache =
      LinkedHashMap<String, Uint8List>();
  final Map<String, Future<Uint8List?>> _inFlight = {};

  bool get isReady => Firebase.apps.isNotEmpty && AppConfig.hasWorkerUrl;

  void clearMemoryCache() {
    _memoryCache.clear();
    unawaited(clearPhotoDiskCache());
  }

  void dispose() {
    _memoryCache.clear();
    _inFlight.clear();
    _httpClient.close();
  }

  String _cacheKey(String coupleId, String photoId) => '$coupleId/$photoId';

  void _putCache(String coupleId, String photoId, Uint8List bytes) {
    final key = _cacheKey(coupleId, photoId);
    _memoryCache.remove(key);
    _memoryCache[key] = bytes;
    while (_memoryCache.length > _maxCachedPhotos) {
      _memoryCache.remove(_memoryCache.keys.first);
    }
  }

  Uint8List? getCachedBytes(String coupleId, String photoId) {
    final key = _cacheKey(coupleId, photoId);
    final bytes = _memoryCache.remove(key);
    if (bytes != null) {
      _memoryCache[key] = bytes;
    }
    return bytes;
  }

  Stream<List<PolaroidPhoto>> watchGalleryPhotos({
    required String coupleId,
    int limit = 20,
  }) {
    if (Firebase.apps.isEmpty || coupleId.isEmpty) {
      return Stream<List<PolaroidPhoto>>.value(const []);
    }
    return FirebaseFirestore.instance
        .collection('couples')
        .doc(coupleId)
        .collection('photos')
        .orderBy('createdAt', descending: true)
        .limit(limit)
        .snapshots()
        .map((snap) {
      return snap.docs
          .map(
            (doc) => PolaroidPhoto.fromMap(
              id: doc.id,
              coupleId: coupleId,
              map: doc.data(),
            ),
          )
          .toList(growable: false);
    });
  }

  Future<Uint8List?> fetchPhotoBytes({
    required String coupleId,
    required String photoId,
  }) async {
    final cached = getCachedBytes(coupleId, photoId);
    if (cached != null) return cached;

    final key = _cacheKey(coupleId, photoId);
    final existing = _inFlight[key];
    if (existing != null) return existing;

    final future = _fetchPhotoBytesWithDiskCache(
      coupleId: coupleId,
      photoId: photoId,
    );
    _inFlight[key] = future;
    try {
      return await future;
    } finally {
      _inFlight.remove(key);
    }
  }

  Future<Uint8List?> _fetchPhotoBytesWithDiskCache({
    required String coupleId,
    required String photoId,
  }) async {
    final diskBytes = await readPhotoFromDiskCache(coupleId, photoId);
    if (diskBytes != null && diskBytes.isNotEmpty) {
      _putCache(coupleId, photoId, diskBytes);
      return diskBytes;
    }
    if (!isReady) return null;
    return _fetchPhotoBytesNetwork(coupleId: coupleId, photoId: photoId);
  }

  Future<Uint8List?> _fetchPhotoBytesNetwork({
    required String coupleId,
    required String photoId,
  }) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return null;
    final idToken = await user.getIdToken();
    if (idToken == null || idToken.isEmpty) return null;

    final uri = Uri.parse(
      '${AppConfig.workerBaseUrl.trim()}/api/photos/${Uri.encodeComponent(coupleId)}/${Uri.encodeComponent(photoId)}',
    );
    final response = await _httpClient
        .get(uri, headers: {'Authorization': 'Bearer $idToken'})
        .timeout(const Duration(seconds: 15));

    if (response.statusCode != 200 || response.bodyBytes.isEmpty) {
      return null;
    }
    _putCache(coupleId, photoId, response.bodyBytes);
    unawaited(writePhotoToDiskCache(coupleId, photoId, response.bodyBytes));
    return response.bodyBytes;
  }

  Future<PolaroidPhoto> uploadPolaroid({
    required String coupleId,
    required String displayName,
    required Uint8List jpegBytes,
    String caption = '',
  }) async {
    if (!isReady) {
      throw StateError('Fitur foto lagi belum bisa dipakai sekarang.');
    }
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      throw StateError('Coba masuk ulang dulu sebelum kirim foto ya.');
    }
    final idToken = await user.getIdToken();
    if (idToken == null || idToken.isEmpty) {
      throw StateError('Coba masuk ulang dulu sebelum kirim foto ya.');
    }

    final uri = Uri.parse('${AppConfig.workerBaseUrl.trim()}/api/photos/upload');
    final request = http.MultipartRequest('POST', uri)
      ..headers['Authorization'] = 'Bearer $idToken'
      ..fields['coupleId'] = coupleId
      ..fields['displayName'] = displayName
      ..fields['caption'] = caption.trim()
      ..fields['timezoneOffsetMinutes'] =
          DateTime.now().timeZoneOffset.inMinutes.toString()
      ..files.add(
        http.MultipartFile.fromBytes(
          'photo',
          jpegBytes,
          filename: 'polaroid.jpg',
        ),
      );

    final streamed = await _httpClient
        .send(request)
        .timeout(const Duration(seconds: 25));
    final response = await http.Response.fromStream(streamed);

    Map<String, dynamic> decoded = const {};
    try {
      decoded = jsonDecode(response.body) as Map<String, dynamic>;
    } catch (_) {}

    if (response.statusCode >= 400) {
      final serverErr = decoded['error'] as String?;
      throw StateError(
        serverErr ?? 'Belum berhasil kirim foto. Coba lagi sebentar ya.',
      );
    }

    final rawPhoto = decoded['photo'] as Map<String, dynamic>? ?? const {};
    final photoId = (rawPhoto['id'] as String?) ?? '';
    if (photoId.isEmpty) {
      throw StateError('Belum berhasil kirim foto. Coba lagi ya.');
    }

    _putCache(coupleId, photoId, jpegBytes);
    unawaited(writePhotoToDiskCache(coupleId, photoId, jpegBytes));
    return PolaroidPhoto.fromMap(
      id: photoId,
      coupleId: coupleId,
      map: rawPhoto,
    );
  }

  Future<void> deletePolaroid({
    required String coupleId,
    required String photoId,
  }) async {
    if (!isReady) return;
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    final idToken = await user.getIdToken();
    if (idToken == null || idToken.isEmpty) return;

    final uri = Uri.parse(
      '${AppConfig.workerBaseUrl.trim()}/api/photos/${Uri.encodeComponent(coupleId)}/${Uri.encodeComponent(photoId)}',
    );
    final response = await _httpClient
        .delete(uri, headers: {'Authorization': 'Bearer $idToken'})
        .timeout(const Duration(seconds: 15));

    if (response.statusCode >= 400 && response.statusCode != 404) {
      throw StateError('Belum berhasil hapus foto. Coba lagi ya.');
    }
    _memoryCache.remove(_cacheKey(coupleId, photoId));
    unawaited(deletePhotoFromDiskCache(coupleId, photoId));
  }
}

final photoRepositoryProvider = Provider<PhotoRepository>((ref) {
  final repo = PhotoRepository();
  ref.onDispose(repo.dispose);
  return repo;
});

final polaroidBytesProvider = FutureProvider.autoDispose
    .family<Uint8List?, ({String coupleId, String photoId})>((ref, args) {
  return ref
      .watch(photoRepositoryProvider)
      .fetchPhotoBytes(coupleId: args.coupleId, photoId: args.photoId);
});

final coupleGalleryProvider = StreamProvider.autoDispose
    .family<List<PolaroidPhoto>, ({String coupleId, int limit})>((ref, args) {
  return ref
      .watch(photoRepositoryProvider)
      .watchGalleryPhotos(coupleId: args.coupleId, limit: args.limit);
});
