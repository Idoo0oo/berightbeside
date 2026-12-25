import 'dart:io';
import 'dart:typed_data';
import 'package:path_provider/path_provider.dart';

const int _maxDiskCachedPhotos = 30;
const String _cacheDirName = 'brb_photos_cache';

String _safeFileName(String coupleId, String photoId) {
  final raw = '${coupleId}__$photoId';
  final clean = raw.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
  return '$clean.bin';
}

Future<Directory?> _getCacheDir({bool create = false}) async {
  try {
    final temp = await getTemporaryDirectory();
    final dir = Directory('${temp.path}${Platform.pathSeparator}$_cacheDirName');
    if (await dir.exists()) return dir;
    if (!create) return null;
    await dir.create(recursive: true);
    return dir;
  } catch (_) {
    return null;
  }
}

Future<Uint8List?> readPhotoFromDiskCache(
  String coupleId,
  String photoId,
) async {
  try {
    final dir = await _getCacheDir(create: false);
    if (dir == null) return null;
    final file = File(
      '${dir.path}${Platform.pathSeparator}${_safeFileName(coupleId, photoId)}',
    );
    if (!await file.exists()) return null;
    final bytes = await file.readAsBytes();
    if (bytes.isEmpty) return null;
    return bytes;
  } catch (_) {
    return null;
  }
}

Future<void> writePhotoToDiskCache(
  String coupleId,
  String photoId,
  Uint8List bytes,
) async {
  if (bytes.isEmpty) return;
  try {
    final dir = await _getCacheDir(create: true);
    if (dir == null) return;
    final file = File(
      '${dir.path}${Platform.pathSeparator}${_safeFileName(coupleId, photoId)}',
    );
    await file.writeAsBytes(bytes, flush: false);

    // Prune oldest files when exceeding cap
    final entries = await dir
        .list()
        .where((e) => e is File)
        .cast<File>()
        .toList();
    if (entries.length <= _maxDiskCachedPhotos) return;

    final stats = <({File file, DateTime modified})>[];
    for (final f in entries) {
      final s = await f.stat();
      stats.add((file: f, modified: s.modified));
    }
    stats.sort((a, b) => a.modified.compareTo(b.modified));
    final toRemove = stats.length - _maxDiskCachedPhotos;
    for (var i = 0; i < toRemove; i += 1) {
      await stats[i].file.delete().catchError((_) => stats[i].file);
    }
  } catch (_) {
    // Disk cache is best-effort only
  }
}

Future<void> deletePhotoFromDiskCache(String coupleId, String photoId) async {
  try {
    final dir = await _getCacheDir(create: false);
    if (dir == null) return;
    final file = File(
      '${dir.path}${Platform.pathSeparator}${_safeFileName(coupleId, photoId)}',
    );
    if (await file.exists()) {
      await file.delete();
    }
  } catch (_) {}
}

Future<void> clearPhotoDiskCache() async {
  try {
    final dir = await _getCacheDir(create: false);
    if (dir != null && await dir.exists()) {
      await dir.delete(recursive: true);
    }
  } catch (_) {}
}
