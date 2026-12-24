import 'package:flutter/foundation.dart';

final DateTime _appProcessStart = DateTime.now();

class BootEnvironmentInfo {
  const BootEnvironmentInfo({
    required this.platformLabel,
    required this.isWeb,
    required this.isStandalonePwa,
    required this.isIosBrowser,
    this.isAndroidBrowser = false,
    required this.initialAction,
  });

  final String platformLabel;
  final bool isWeb;
  final bool isStandalonePwa;
  final bool isIosBrowser;
  final bool isAndroidBrowser;
  final String? initialAction;
}

int measureColdStartMs() {
  return DateTime.now().difference(_appProcessStart).inMilliseconds;
}

BootEnvironmentInfo detectBootEnvironment() {
  return BootEnvironmentInfo(
    platformLabel: defaultTargetPlatform == TargetPlatform.android
        ? 'Android APK'
        : 'Mobile App',
    isWeb: false,
    isStandalonePwa: true,
    isIosBrowser: false,
    isAndroidBrowser: false,
    initialAction: null,
  );
}

void clearInitialActionFromUrl() {}

void Function() listenServiceWorkerActions(
  void Function(String action) onAction,
) {
  return () {};
}

Future<String?> fetchDeployedWebVersion() async => null;

void reloadWebApp() {}
