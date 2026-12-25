import 'dart:typed_data';

// Web PWA relies on browser HTTP Cache + Worker `Cache-Control: private, max-age=604800, immutable`.
Future<Uint8List?> readPhotoFromDiskCache(String coupleId, String photoId) async =>
    null;

Future<void> writePhotoToDiskCache(
  String coupleId,
  String photoId,
  Uint8List bytes,
) async {}

Future<void> deletePhotoFromDiskCache(String coupleId, String photoId) async {}

Future<void> clearPhotoDiskCache() async {}
