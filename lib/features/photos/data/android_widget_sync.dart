import 'dart:async';
import 'dart:typed_data';
import 'package:kabar/features/photos/domain/photo_models.dart';
import 'android_widget_sync_stub.dart'
    if (dart.library.io) 'android_widget_sync_io.dart' as impl;

Future<void> syncPhotoToAndroidWidget({
  required PolaroidPhoto photo,
  required Uint8List jpegBytes,
}) {
  return impl.syncPhotoToAndroidWidget(photo: photo, jpegBytes: jpegBytes);
}

Future<void> clearAndroidWidgetPhoto() => impl.clearAndroidWidgetPhoto();

Future<Uri?> checkInitialAndroidWidgetUri() =>
    impl.checkInitialAndroidWidgetUri();

StreamSubscription<Uri?>? listenAndroidWidgetClicks(
  void Function(Uri? uri) onClick,
) {
  return impl.listenAndroidWidgetClicks(onClick);
}
