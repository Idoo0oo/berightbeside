import 'package:kabar/features/photos/presentation/web_camera_view.dart';
import 'package:material_ui/material_ui.dart';

Widget buildWebLiveCameraView({
  required void Function(WebCameraHandle handle) onReady,
  required void Function(String message) onError,
}) {
  return const Center(
    child: Text('Kamera ini cuma bisa dipakai di browser.'),
  );
}
