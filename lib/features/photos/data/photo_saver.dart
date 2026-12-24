import 'dart:typed_data';
import 'photo_saver_io.dart' if (dart.library.js_interop) 'photo_saver_web.dart'
    as impl;

Future<bool> savePolaroidToDevice({
  required Uint8List bytes,
  required String fileName,
}) {
  return impl.savePolaroidToDevice(bytes: bytes, fileName: fileName);
}
