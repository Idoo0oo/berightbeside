import 'dart:typed_data';
import 'package:gal/gal.dart';

Future<bool> savePolaroidToDevice({
  required Uint8List bytes,
  required String fileName,
}) async {
  final hasPermission = await Gal.hasPermission(toAlbum: true);
  if (!hasPermission) {
    final granted = await Gal.requestPermission(toAlbum: true);
    if (!granted) return false;
  }
  await Gal.putImageBytes(bytes, album: 'brb!', name: fileName);
  return true;
}
