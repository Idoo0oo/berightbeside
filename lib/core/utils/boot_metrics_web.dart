import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'package:http/http.dart' as http;
import 'package:web/web.dart' as web;
import 'boot_metrics_stub.dart' show BootEnvironmentInfo;

export 'boot_metrics_stub.dart' show BootEnvironmentInfo;

int measureColdStartMs() {
  final global = globalContext;
  final bootStart = global.getProperty('__kabarBootStart'.toJS);
  final now = web.window.performance.now();
  if (bootStart != null && bootStart.isA<JSNumber>()) {
    final delta = now - (bootStart as JSNumber).toDartDouble;
    if (delta >= 0) return delta.round();
  }
  return now.round();
}

BootEnvironmentInfo detectBootEnvironment() {
  final userAgent = web.window.navigator.userAgent.toLowerCase();
  final isIos =
      userAgent.contains('iphone') ||
      userAgent.contains('ipad') ||
      userAgent.contains('ipod');
  final isAndroid = !isIos && userAgent.contains('android');

  final mediaStandalone =
      web.window.matchMedia('(display-mode: standalone)').matches;
  final navStandaloneProp =
      (web.window.navigator as JSObject).getProperty('standalone'.toJS);
  final iosStandalone =
      navStandaloneProp != null &&
      navStandaloneProp.isA<JSBoolean>() &&
      (navStandaloneProp as JSBoolean).toDart;

  final uri = Uri.tryParse(web.window.location.href);
  final action = uri?.queryParameters['action'];

  final isStandalone = mediaStandalone || iosStandalone;
  final label = isIos
      ? (isStandalone ? 'iOS PWA (Standalone)' : 'iOS Safari')
      : isAndroid
      ? (isStandalone ? 'Android PWA (Standalone)' : 'Android Browser')
      : (isStandalone ? 'Web PWA' : 'Web Browser');

  return BootEnvironmentInfo(
    platformLabel: label,
    isWeb: true,
    isStandalonePwa: isStandalone,
    isIosBrowser: isIos,
    isAndroidBrowser: isAndroid,
    initialAction: action,
  );
}

void clearInitialActionFromUrl() {
  final uri = Uri.tryParse(web.window.location.href);
  if (uri == null || !uri.queryParameters.containsKey('action')) return;
  web.window.history.replaceState(null, '', '/');
}

void Function() listenServiceWorkerActions(
  void Function(String action) onAction,
) {
  try {
    final navObj = web.window.navigator as JSObject;
    final hasSw = navObj.hasProperty('serviceWorker'.toJS).toDart;
    if (!hasSw) return () {};
    final swProp = navObj.getProperty('serviceWorker'.toJS);
    if (swProp == null || swProp.isUndefinedOrNull) return () {};

    final sw = web.window.navigator.serviceWorker;
    final handler = ((web.Event event) {
      final msgEvent = event as web.MessageEvent;
      final data = msgEvent.data;
      if (data == null || !data.isA<JSObject>()) return;
      final obj = data as JSObject;
      final typeVal = obj.getProperty('type'.toJS);
      final actionVal = obj.getProperty('action'.toJS);
      if (typeVal != null &&
          typeVal.isA<JSString>() &&
          (typeVal as JSString).toDart == 'brb-action' &&
          actionVal != null &&
          actionVal.isA<JSString>()) {
        onAction((actionVal as JSString).toDart);
      }
    }).toJS;

    sw.addEventListener('message', handler);
    return () => sw.removeEventListener('message', handler);
  } catch (_) {
    return () {};
  }
}

Future<String?> fetchDeployedWebVersion() async {
  try {
    final uri = Uri.parse(
      '/version.json?t=${DateTime.now().millisecondsSinceEpoch}',
    );
    final resp = await http.get(uri).timeout(const Duration(seconds: 6));
    if (resp.statusCode == 200 && resp.body.trim().isNotEmpty) {
      return resp.body.trim();
    }
  } catch (_) {}
  return null;
}

void reloadWebApp() {
  web.window.location.reload();
}
