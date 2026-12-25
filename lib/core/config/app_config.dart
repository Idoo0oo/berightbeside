import 'package:kabar/core/config/app_release_info.dart';

class AppConfig {
  const AppConfig._();

  static const String webVapidKey = String.fromEnvironment(
    'KABAR_VAPID_KEY',
    defaultValue: '',
  );

  static const String workerBaseUrl = String.fromEnvironment(
    'KABAR_WORKER_URL',
    defaultValue: '',
  );

  static const String appVersionLabel = AppReleaseInfo.displayVersion;
  static const String donationUrl = 'https://bagibagi.co/mhmmditto';
  static const String creatorInstagramHandle = 'mhmmdittoo._';
  static const String creatorInstagramUrl = 'https://instagram.com/mhmmdittoo._';
  static const String partnerInstagramHandle = 'anssdfzh';
  static const String partnerInstagramUrl = 'https://instagram.com/anssdfzh';
  static const String privacyPolicyUrl = 'https://berightbeside.web.app/privacy.html';

  static bool get hasWorkerUrl => workerBaseUrl.trim().isNotEmpty;
  static bool get hasVapidKey => webVapidKey.trim().isNotEmpty;
}
