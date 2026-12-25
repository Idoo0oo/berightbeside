import 'dart:typed_data';
import 'photo_disk_cache_stub.dart'
    if (dart.library.io) 'photo_disk_cache_io.dart' as impl;

Future<Uint8List?> readPhotoFromDiskCache(String coupleId, String photoId) =>
    impl.readPhotoFromDiskCache(coupleId, photoId);

Future<void> writePhotoToDiskCache(
  String coupleId,
  String photoId,
  Uint8List bytes,
) =>
    impl.writePhotoToDiskCache(coupleId, photoId, bytes);

Future<void> deletePhotoFromDiskCache(String coupleId, String photoId) =>
    impl.deletePhotoFromDiskCache(coupleId, photoId);

Future<void> clearPhotoDiskCache() => impl.clearPhotoDiskCache();
