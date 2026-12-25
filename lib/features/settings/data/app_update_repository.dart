import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:kabar/core/config/app_config.dart';
import 'package:kabar/core/config/app_release_info.dart';
import 'package:kabar/core/utils/app_diagnostic_log.dart';
import 'package:shared_preferences/shared_preferences.dart';

const String _lastUpdateCheckMsKey = 'brb_last_update_check_ms_v1';
const String _dismissedUpdateTagKey = 'brb_dismissed_update_tag_v1';
const Duration _autoCheckCooldown = Duration(hours: 12);

final appUpdateRepositoryProvider = Provider<AppUpdateRepository>(
  (ref) => AppUpdateRepository(),
);

final latestReleaseProvider = FutureProvider<AppReleaseSnapshot>((ref) {
  return ref.read(appUpdateRepositoryProvider).fetchLatestRelease();
});

class AppUpdateRepository {
  AppUpdateRepository({this.client});

  final http.Client? client;
  AppReleaseSnapshot? _cached;

  AppReleaseSnapshot? get cachedSnapshot => _cached;

  Future<AppReleaseSnapshot> fetchLatestRelease({
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh && _cached != null && !_cached!.isFromFallback) {
      return _cached!;
    }

    final base = AppConfig.workerBaseUrl.trim().replaceAll(RegExp(r'/+$'), '');
    if (base.isEmpty) {
      final fallback = AppReleaseSnapshot.fallback();
      _cached = fallback;
      AppDiagnosticLog.instance.record(
        'UPDATE',
        'Worker URL kosong, pakai riwayat versi lokal (${fallback.latestTag}).',
      );
      return fallback;
    }

    final uri = Uri.parse('$base/api/app-release');
    final activeClient = client ?? http.Client();
    final shouldClose = client == null;
    try {
      final resp =
          await activeClient.get(uri).timeout(const Duration(seconds: 6));
      if (resp.statusCode == 200) {
        final decoded = jsonDecode(resp.body);
        if (decoded is Map<String, dynamic>) {
          final snapshot = AppReleaseSnapshot.fromJson(decoded);
          _cached = snapshot;
          AppDiagnosticLog.instance.record(
            'UPDATE',
            'Cek versi ok: server=${snapshot.latestVersion}, lokal=${AppReleaseInfo.currentVersion}.',
          );
          return snapshot;
        }
      }
      AppDiagnosticLog.instance.record(
        'UPDATE',
        'Cek versi HTTP ${resp.statusCode}, pakai data lokal.',
      );
    } catch (_) {
      AppDiagnosticLog.instance.record(
        'UPDATE',
        'Gagal cek versi (offline/timeout), pakai data lokal.',
      );
    } finally {
      if (shouldClose) activeClient.close();
    }

    final fallback = _cached ?? AppReleaseSnapshot.fallback();
    _cached = fallback;
    return fallback;
  }

  /// Checks for updates at most once every 12h for automatic prompts,
  /// returning the snapshot only if a newer version exists and wasn't dismissed.
  Future<AppReleaseSnapshot?> checkForAutoPrompt() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final lastMs = prefs.getInt(_lastUpdateCheckMsKey) ?? 0;
      final nowMs = DateTime.now().millisecondsSinceEpoch;
      if (nowMs - lastMs < _autoCheckCooldown.inMilliseconds) {
        return null;
      }
      await prefs.setInt(_lastUpdateCheckMsKey, nowMs);

      final snapshot = await fetchLatestRelease(forceRefresh: true);
      if (!snapshot.hasUpdate) return null;

      final dismissedTag = prefs.getString(_dismissedUpdateTagKey);
      if (dismissedTag == snapshot.latestTag) return null;
      return snapshot;
    } catch (_) {
      return null;
    }
  }

  Future<void> dismissPromptForTag(String tag) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_dismissedUpdateTagKey, tag);
    } catch (_) {}
  }
}
