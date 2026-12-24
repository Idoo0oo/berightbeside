import 'dart:typed_data';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kabar/core/theme/kabar_palette.dart';
import 'package:kabar/features/photos/data/photo_repository.dart';
import 'package:material_ui/material_ui.dart';

class PolaroidImageBox extends ConsumerWidget {
  const PolaroidImageBox({
    super.key,
    required this.coupleId,
    required this.photoId,
    this.borderRadius = 12,
    this.previewBytes,
    this.cacheWidth,
  });

  final String coupleId;
  final String photoId;
  final double borderRadius;
  final Uint8List? previewBytes;
  final int? cacheWidth;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = context.palette;

    if (previewBytes != null) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(borderRadius),
        child: Image.memory(
          previewBytes!,
          fit: BoxFit.cover,
          cacheWidth: cacheWidth,
          gaplessPlayback: true,
        ),
      );
    }

    final asyncBytes = ref.watch(
      polaroidBytesProvider((coupleId: coupleId, photoId: photoId)),
    );

    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: asyncBytes.when(
        loading: () => Container(
          color: palette.bgPaper,
          alignment: Alignment.center,
          child: SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: palette.accentTerracotta,
            ),
          ),
        ),
        error: (_, _) => _MissingPhotoTile(palette: palette),
        data: (bytes) {
          if (bytes == null || bytes.isEmpty) {
            return _MissingPhotoTile(palette: palette);
          }
          return Image.memory(
            bytes,
            fit: BoxFit.cover,
            cacheWidth: cacheWidth,
            gaplessPlayback: true,
          );
        },
      ),
    );
  }
}

class _MissingPhotoTile extends StatelessWidget {
  const _MissingPhotoTile({required this.palette});

  final KabarPalette palette;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: palette.bgPaper,
      alignment: Alignment.center,
      child: Icon(
        Icons.photo_camera_outlined,
        size: 28,
        color: palette.inkMuted,
      ),
    );
  }
}
