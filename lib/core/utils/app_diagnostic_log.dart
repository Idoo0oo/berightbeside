import 'package:flutter/foundation.dart';

class DiagnosticLogEntry {
  const DiagnosticLogEntry({
    required this.timestamp,
    required this.scope,
    required this.message,
  });

  final DateTime timestamp;
  final String scope;
  final String message;

  String formatLine() {
    final hh = timestamp.hour.toString().padLeft(2, '0');
    final mm = timestamp.minute.toString().padLeft(2, '0');
    final ss = timestamp.second.toString().padLeft(2, '0');
    return '[$hh:$mm:$ss] [$scope] $message';
  }
}

/// In-memory session ring buffer (max 50 entries) for troubleshooting.
/// Never persists to disk and strips emails/tokens before storing.
class AppDiagnosticLog {
  AppDiagnosticLog._();

  static final AppDiagnosticLog instance = AppDiagnosticLog._();
  static const int maxEntries = 50;

  static final RegExp _emailPattern = RegExp(
    r'[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}',
  );
  static final RegExp _bearerPattern = RegExp(
    r'Bearer\s+[A-Za-z0-9\-._~+/]+=*',
    caseSensitive: false,
  );
  static final RegExp _longSecretPattern = RegExp(r'[A-Za-z0-9_\-:]{28,}');

  final List<DiagnosticLogEntry> _entries = <DiagnosticLogEntry>[];
  final ValueNotifier<int> revision = ValueNotifier<int>(0);

  List<DiagnosticLogEntry> get entries =>
      List<DiagnosticLogEntry>.unmodifiable(_entries);

  static String sanitize(String raw) {
    var clean = raw.replaceAll(RegExp(r'[\r\n\t]+'), ' ').trim();
    clean = clean.replaceAll(_emailPattern, '[email]');
    clean = clean.replaceAll(_bearerPattern, 'Bearer [token]');
    clean = clean.replaceAll(_longSecretPattern, '[id]');
    if (clean.length > 180) {
      clean = '${clean.substring(0, 177)}...';
    }
    return clean;
  }

  void record(String scope, String message) {
    final cleanScope = scope.trim().toUpperCase().replaceAll(
          RegExp(r'[^A-Z0-9_-]'),
          '',
        );
    final cleanMessage = sanitize(message);
    if (cleanMessage.isEmpty) return;

    _entries.add(
      DiagnosticLogEntry(
        timestamp: DateTime.now(),
        scope: cleanScope.isEmpty ? 'APP' : cleanScope,
        message: cleanMessage,
      ),
    );
    if (_entries.length > maxEntries) {
      _entries.removeRange(0, _entries.length - maxEntries);
    }
    revision.value += 1;
  }

  void clear() {
    if (_entries.isEmpty) return;
    _entries.clear();
    revision.value += 1;
  }

  String exportText({
    required String appVersion,
    required String platformLabel,
  }) {
    final buffer = StringBuffer()
      ..writeln('brb! Session Log')
      ..writeln('Versi: $appVersion')
      ..writeln('Perangkat: $platformLabel')
      ..writeln('---');
    if (_entries.isEmpty) {
      buffer.writeln('(Belum ada catatan pada sesi ini)');
    } else {
      for (final entry in _entries) {
        buffer.writeln(entry.formatLine());
      }
    }
    return buffer.toString().trimRight();
  }
}
