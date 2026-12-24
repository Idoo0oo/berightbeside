import 'dart:async';
import 'dart:typed_data';
import 'package:kabar/features/photos/domain/photo_models.dart';

Future<void> syncPhotoToAndroidWidget({
  required PolaroidPhoto photo,
  required Uint8List jpegBytes,
}) async {}

Future<void> clearAndroidWidgetPhoto() async {}

Future<Uri?> checkInitialAndroidWidgetUri() async => null;

StreamSubscription<Uri?>? listenAndroidWidgetClicks(
  void Function(Uri? uri) onClick,
) {
  return null;
}
