import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:home_widget/home_widget.dart';
import 'package:kabar/features/photos/domain/photo_models.dart';
import 'package:path_provider/path_provider.dart';

const String _androidWidgetProviderName = 'BrbPolaroidWidgetProvider';
const String _widgetImageFileName = 'brb_latest_polaroid.jpg';

Future<void> syncPhotoToAndroidWidget({
  required PolaroidPhoto photo,
  required Uint8List jpegBytes,
}) async {
  if (!Platform.isAndroid || jpegBytes.isEmpty) return;
  try {
    final dir = await getApplicationSupportDirectory();
    final targetFile = File('${dir.path}/$_widgetImageFileName');
    await targetFile.writeAsBytes(jpegBytes, flush: true);

    final stamp = photo.formattedStamp(DateTime.now());
    await Future.wait([
      HomeWidget.saveWidgetData<String>('polaroid_image_path', targetFile.path),
      HomeWidget.saveWidgetData<String>('polaroid_sender', photo.senderName),
      HomeWidget.saveWidgetData<String>('polaroid_caption', photo.caption),
      HomeWidget.saveWidgetData<String>('polaroid_time', stamp),
      HomeWidget.saveWidgetData<String>('polaroid_photo_id', photo.id),
    ]);
    await HomeWidget.updateWidget(
      name: _androidWidgetProviderName,
      androidName: _androidWidgetProviderName,
    );
  } catch (e) {
    if (kDebugMode) {
      debugPrint('Android HomeWidget sync skipped: $e');
    }
  }
}

Future<void> clearAndroidWidgetPhoto() async {
  if (!Platform.isAndroid) return;
  try {
    final dir = await getApplicationSupportDirectory();
    final targetFile = File('${dir.path}/$_widgetImageFileName');
    if (await targetFile.exists()) {
      await targetFile.delete();
    }
    await Future.wait([
      HomeWidget.saveWidgetData<String>('polaroid_image_path', ''),
      HomeWidget.saveWidgetData<String>('polaroid_sender', ''),
      HomeWidget.saveWidgetData<String>('polaroid_caption', ''),
      HomeWidget.saveWidgetData<String>('polaroid_time', ''),
      HomeWidget.saveWidgetData<String>('polaroid_photo_id', ''),
    ]);
    await HomeWidget.updateWidget(
      name: _androidWidgetProviderName,
      androidName: _androidWidgetProviderName,
    );
  } catch (_) {}
}

Future<Uri?> checkInitialAndroidWidgetUri() async {
  if (!Platform.isAndroid) return null;
  try {
    return await HomeWidget.initiallyLaunchedFromHomeWidget();
  } catch (_) {
    return null;
  }
}

StreamSubscription<Uri?>? listenAndroidWidgetClicks(
  void Function(Uri? uri) onClick,
) {
  if (!Platform.isAndroid) return null;
  try {
    return HomeWidget.widgetClicked.listen(onClick);
  } catch (_) {
    return null;
  }
}
