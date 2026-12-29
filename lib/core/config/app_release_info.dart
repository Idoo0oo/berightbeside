import 'package:flutter/foundation.dart';
class ReleaseNoteEntry {
  const ReleaseNoteEntry({
    required this.version,
    required this.tag,
    required this.name,
    required this.publishedAt,
    required this.notes,
    this.apkUrl,
    required this.releaseUrl,
  });

  final String version;
  final String tag;
  final String name;
  final String publishedAt;
  final String notes;
  final String? apkUrl;
  final String releaseUrl;

  factory ReleaseNoteEntry.fromJson(Map<String, dynamic> map) {
    final rawVersion = (map['version'] ?? '').toString().trim();
    final rawTag = (map['tag'] ?? 'v$rawVersion').toString().trim();
    final rawApk = (map['apkUrl'] ?? '').toString().trim();
    final rawUrl = (map['releaseUrl'] ?? '').toString().trim();
    return ReleaseNoteEntry(
      version: rawVersion.isEmpty ? AppReleaseInfo.currentVersion : rawVersion,
      tag: rawTag.isEmpty ? 'v${AppReleaseInfo.currentVersion}' : rawTag,
      name: (map['name'] ?? 'brb! v$rawVersion').toString().trim(),
      publishedAt: (map['publishedAt'] ?? '').toString().trim(),
      notes: (map['notes'] ?? '').toString().trim(),
      apkUrl: rawApk.startsWith('https://') ? rawApk : null,
      releaseUrl: rawUrl.startsWith('https://')
          ? rawUrl
          : AppReleaseInfo.githubReleasesUrl,
    );
  }
}

class AppReleaseSnapshot {
  const AppReleaseSnapshot({
    required this.latestVersion,
    required this.latestTag,
    required this.publishedAt,
    required this.apkUrl,
    required this.releaseUrl,
    required this.releaseNotes,
    required this.releases,
    this.isFromFallback = false,
  });

  final String latestVersion;
  final String latestTag;
  final String publishedAt;
  final String? apkUrl;
  final String releaseUrl;
  final String releaseNotes;
  final List<ReleaseNoteEntry> releases;
  final bool isFromFallback;

  // Rilis saat ini hanya berupa APK, jadi app iOS native tidak ditawari update.
  bool get hasUpdate =>
      !(!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) &&
      AppReleaseInfo.isNewerVersion(
        latestVersion,
        AppReleaseInfo.currentVersion,
      );

  String get downloadTargetUrl => apkUrl ?? releaseUrl;

  factory AppReleaseSnapshot.fallback() {
    final first = AppReleaseInfo.fallbackReleases.first;
    return AppReleaseSnapshot(
      latestVersion: first.version,
      latestTag: first.tag,
      publishedAt: first.publishedAt,
      apkUrl: first.apkUrl,
      releaseUrl: first.releaseUrl,
      releaseNotes: first.notes,
      releases: AppReleaseInfo.fallbackReleases,
      isFromFallback: true,
    );
  }

  factory AppReleaseSnapshot.fromJson(Map<String, dynamic> map) {
    final rawList = map['releases'];
    final parsedReleases = <ReleaseNoteEntry>[];
    if (rawList is List) {
      for (final item in rawList) {
        if (item is Map<String, dynamic>) {
          parsedReleases.add(ReleaseNoteEntry.fromJson(item));
        } else if (item is Map) {
          parsedReleases.add(
            ReleaseNoteEntry.fromJson(
              item.map((k, v) => MapEntry(k.toString(), v)),
            ),
          );
        }
      }
    }

    final releases = parsedReleases.isNotEmpty
        ? parsedReleases
        : AppReleaseInfo.fallbackReleases;
    final rawLatest = (map['latestVersion'] ?? '').toString().trim();
    final rawTag = (map['latestTag'] ?? '').toString().trim();
    final rawApk = (map['apkUrl'] ?? '').toString().trim();
    final rawUrl = (map['releaseUrl'] ?? '').toString().trim();
    final rawNotes = (map['releaseNotes'] ?? '').toString().trim();
    final degraded = map['degraded'] == true;

    return AppReleaseSnapshot(
      latestVersion:
          rawLatest.isNotEmpty ? rawLatest : releases.first.version,
      latestTag: rawTag.isNotEmpty ? rawTag : releases.first.tag,
      publishedAt: (map['publishedAt'] ?? releases.first.publishedAt)
          .toString()
          .trim(),
      apkUrl: rawApk.startsWith('https://') ? rawApk : releases.first.apkUrl,
      releaseUrl: rawUrl.startsWith('https://')
          ? rawUrl
          : AppReleaseInfo.githubReleasesUrl,
      releaseNotes: rawNotes.isNotEmpty ? rawNotes : releases.first.notes,
      releases: releases,
      isFromFallback: degraded || parsedReleases.isEmpty,
    );
  }
}

class AppReleaseInfo {
  const AppReleaseInfo._();

  // Keep synced with pubspec.yaml `version: 1.0.0+1` on every release bump.
  static const String currentVersion = '1.1.0';
  static const int currentBuildNumber = 2;
  static const String displayVersion = 'brb! v$currentVersion';
  static const String githubReleasesUrl =
      'https://github.com/Idoo0oo/berightbeside/releases';

  static const List<ReleaseNoteEntry> fallbackReleases = [
    ReleaseNoteEntry(
      version: '1.1.0',
      tag: 'v1.1.0',
      name: 'brb! v1.1.0',
      publishedAt: '2026-12-24',
      notes:
          '- Kirim kabar sekali ketuk, status lagi sibuk + ETA, dan balas cepat.\n'
          '- Foto polaroid langsung dari kamera + widget layar utama Android.\n'
          '- Puppie virtual & dukungan PWA iOS/Android serta APK Android.',
      releaseUrl: githubReleasesUrl,
    ),
  ];

  static List<int> parseSemVer(String raw) {
    var clean = raw.trim();
    if (clean.startsWith('v') || clean.startsWith('V')) {
      clean = clean.substring(1);
    }
    clean = clean.split(RegExp(r'[-+]')).first;
    final parts = clean.split('.');
    return List<int>.generate(3, (index) {
      if (index >= parts.length) return 0;
      return int.tryParse(parts[index].trim()) ?? 0;
    });
  }

  static bool isNewerVersion(String remote, String local) {
    final r = parseSemVer(remote);
    final l = parseSemVer(local);
    for (var i = 0; i < 3; i += 1) {
      if (r[i] > l[i]) return true;
      if (r[i] < l[i]) return false;
    }
    return false;
  }

  static String formatReleaseDate(String rawIso) {
    final trimmed = rawIso.trim();
    if (trimmed.isEmpty) return '';
    final parsed = DateTime.tryParse(trimmed);
    if (parsed == null) {
      return trimmed.length >= 10 ? trimmed.substring(0, 10) : trimmed;
    }
    final local = parsed.toLocal();
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'Mei',
      'Jun',
      'Jul',
      'Agu',
      'Sep',
      'Okt',
      'Nov',
      'Des',
    ];
    return '${local.day} ${months[local.month - 1]} ${local.year}';
  }
}
