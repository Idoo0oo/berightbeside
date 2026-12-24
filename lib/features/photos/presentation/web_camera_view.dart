import 'dart:typed_data';
import 'package:material_ui/material_ui.dart';
import 'web_camera_view_stub.dart'
    if (dart.library.js_interop) 'web_camera_view_web.dart' as impl;

abstract class WebCameraHandle {
  Future<Uint8List?> captureSquareJpeg();
  Future<void> switchCamera();
  void stopStream();
}

class WebLiveCameraView extends StatelessWidget {
  const WebLiveCameraView({
    super.key,
    required this.onReady,
    required this.onError,
  });

  final void Function(WebCameraHandle handle) onReady;
  final void Function(String message) onError;

  @override
  Widget build(BuildContext context) {
    return impl.buildWebLiveCameraView(onReady: onReady, onError: onError);
  }
}
