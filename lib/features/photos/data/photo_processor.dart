import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

const int polaroidTargetSize = 720;
const int polaroidMaxUploadBytes = 340 * 1024;

class _PolaroidEncodeTask {
  const _PolaroidEncodeTask({
    required this.rawBytes,
    required this.flipHorizontal,
  });

  final Uint8List rawBytes;
  final bool flipHorizontal;
}

Uint8List _encodePolaroidSquareJpeg(_PolaroidEncodeTask task) {
  final decoded = img.decodeImage(task.rawBytes);
  if (decoded == null) {
    throw const FormatException('Foto belum kebaca. Coba jepret ulang ya.');
  }

  // Respect EXIF orientation from Android/iOS camera sensors
  var working = img.bakeOrientation(decoded);
  if (task.flipHorizontal) {
    working = img.flipHorizontal(working);
  }

  // Center-crop to 1:1 Polaroid square, then resize to 720x720
  final side = working.width < working.height ? working.width : working.height;
  final offsetX = (working.width - side) ~/ 2;
  final offsetY = (working.height - side) ~/ 2;
  final cropped = img.copyCrop(
    working,
    x: offsetX,
    y: offsetY,
    width: side,
    height: side,
  );

  final resized = side > polaroidTargetSize
      ? img.copyResize(
          cropped,
          width: polaroidTargetSize,
          height: polaroidTargetSize,
          interpolation: img.Interpolation.linear,
        )
      : cropped;

  for (final quality in const [82, 72, 60, 48]) {
    final encoded = Uint8List.fromList(img.encodeJpg(resized, quality: quality));
    if (encoded.lengthInBytes <= polaroidMaxUploadBytes) {
      return encoded;
    }
  }

  return Uint8List.fromList(img.encodeJpg(resized, quality: 40));
}

bool _isCompactJpeg(Uint8List bytes) {
  return bytes.lengthInBytes >= 12 &&
      bytes.lengthInBytes <= polaroidMaxUploadBytes &&
      bytes[0] == 0xff &&
      bytes[1] == 0xd8 &&
      bytes[2] == 0xff;
}

/// Crops to 1:1 Polaroid square, bakes EXIF orientation, resizes to 720x720,
/// and compresses to <= 340 KB JPEG inside a background isolate on native mobile
/// so the UI thread stays smooth.
Future<Uint8List> preparePolaroidJpeg(
  Uint8List rawBytes, {
  bool flipHorizontal = false,
}) async {
  // Fast path on Web: canvas capture already produces a <= 340KB square JPEG,
  // avoiding expensive synchronous pure-Dart JPEG decode/encode on JS main thread.
  if (kIsWeb && !flipHorizontal && _isCompactJpeg(rawBytes)) {
    return rawBytes;
  }
  final task = _PolaroidEncodeTask(
    rawBytes: rawBytes,
    flipHorizontal: flipHorizontal,
  );
  if (kIsWeb) {
    return _encodePolaroidSquareJpeg(task);
  }
  return compute(_encodePolaroidSquareJpeg, task);
}
