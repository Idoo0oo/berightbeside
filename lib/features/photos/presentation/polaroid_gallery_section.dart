import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kabar/core/theme/kabar_palette.dart';
import 'package:kabar/core/theme/kabar_theme.dart';
import 'package:kabar/features/photos/data/photo_repository.dart';
import 'package:kabar/features/photos/domain/photo_models.dart';
import 'package:kabar/features/photos/presentation/polaroid_image_box.dart';
import 'package:kabar/features/photos/presentation/polaroid_viewer_sheet.dart';
import 'package:kabar/shared/widgets/chunky_paper_button.dart';
import 'package:kabar/shared/widgets/paper_card.dart';
import 'package:material_ui/material_ui.dart';

class PolaroidGallerySection extends ConsumerStatefulWidget {
  const PolaroidGallerySection({
    super.key,
    required this.coupleId,
    required this.myUid,
    this.isLiveSession = false,
  });

  final String? coupleId;
  final String? myUid;
  final bool isLiveSession;

  @override
  ConsumerState<PolaroidGallerySection> createState() =>
      _PolaroidGallerySectionState();
}

class _PolaroidGallerySectionState
    extends ConsumerState<PolaroidGallerySection> {
  static const int _pageSize = 20;
  int _limit = _pageSize;

  void _openViewer(List<PolaroidPhoto> photos, int index) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => PolaroidViewerSheet(
        photos: photos,
        myUid: widget.myUid ?? '',
        initialIndex: index,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final coupleId = widget.coupleId;

    if (!widget.isLiveSession || coupleId == null || coupleId.isEmpty) {
      return PaperCard(
        isSecondary: true,
        borderRadius: 18,
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 18),
        child: Column(
          children: [
            Icon(
              Icons.photo_camera_outlined,
              size: 28,
              color: palette.inkMuted,
            ),
            const SizedBox(height: 8),
            Text(
              'Belum ada foto. Ketuk "Kirim Foto" di tab Utama buat mulai.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      );
    }

    final galleryAsync = ref.watch(
      coupleGalleryProvider((coupleId: coupleId, limit: _limit)),
    );

    return galleryAsync.when(
      loading: () => PaperCard(
        isSecondary: true,
        borderRadius: 18,
        padding: const EdgeInsets.symmetric(vertical: 28),
        child: Center(
          child: SizedBox(
            width: 24,
            height: 24,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: palette.accentTerracotta,
            ),
          ),
        ),
      ),
      error: (_, _) => PaperCard(
        isSecondary: true,
        borderRadius: 18,
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Text(
              'Belum bisa buka galeri foto. Cek sinyalmu dulu ya.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 10),
            TextButton.icon(
              onPressed: () => ref.invalidate(
                coupleGalleryProvider((coupleId: coupleId, limit: _limit)),
              ),
              icon: const Icon(Icons.refresh_rounded, size: 17),
              label: const Text('Coba lagi'),
            ),
          ],
        ),
      ),
      data: (photos) {
        if (photos.isEmpty) {
          return PaperCard(
            isSecondary: true,
            borderRadius: 18,
            padding: const EdgeInsets.fromLTRB(16, 18, 16, 18),
            child: Column(
              children: [
                Icon(
                  Icons.photo_camera_outlined,
                  size: 28,
                  color: palette.inkMuted,
                ),
                const SizedBox(height: 8),
                Text(
                  'Galeri masih kosong. Ketuk "Kirim Foto" di tab Utama ya.',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          );
        }

        final now = DateTime.now();
        final hasMore = photos.length >= _limit;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Lightweight 2-column rows (avoids nested shrinkWrap GridView overhead)
            for (var i = 0; i < photos.length; i += 2) ...[
              if (i > 0) const SizedBox(height: 10),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: _PolaroidGridTile(
                      photo: photos[i],
                      myUid: widget.myUid ?? '',
                      now: now,
                      onTap: () => _openViewer(photos, i),
                    ),
                  ),
                  const SizedBox(width: 10),
                  if (i + 1 < photos.length)
                    Expanded(
                      child: _PolaroidGridTile(
                        photo: photos[i + 1],
                        myUid: widget.myUid ?? '',
                        now: now,
                        onTap: () => _openViewer(photos, i + 1),
                      ),
                    )
                  else
                    const Expanded(child: SizedBox.shrink()),
                ],
              ),
            ],
            if (hasMore) ...[
              const SizedBox(height: 12),
              ChunkyPaperButton(
                tone: ChunkyTone.paper,
                minHeight: 46,
                onPressed: () => setState(() => _limit += _pageSize),
                child: const Text('Muat foto lebih lama'),
              ),
            ],
          ],
        );
      },
    );
  }
}

class _PolaroidGridTile extends StatelessWidget {
  const _PolaroidGridTile({
    required this.photo,
    required this.myUid,
    required this.now,
    required this.onTap,
  });

  final PolaroidPhoto photo;
  final String myUid;
  final DateTime now;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final senderLabel =
        photo.senderUid == myUid ? 'Kamu' : photo.senderName;

    return Semantics(
      button: true,
      label: 'Lihat Polaroid dari $senderLabel',
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: PaperCard(
            isSecondary: true,
            borderRadius: 16,
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AspectRatio(
                  aspectRatio: 1,
                  child: PolaroidImageBox(
                    coupleId: photo.coupleId,
                    photoId: photo.id,
                    borderRadius: 10,
                    cacheWidth: 360,
                  ),
                ),
                const SizedBox(height: 7),
                Text(
                  photo.caption.isNotEmpty ? photo.caption : senderLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: palette.inkPrimary,
                        fontWeight: FontWeight.w600,
                      ),
                ),
                Text(
                  '$senderLabel · ${photo.formattedStamp(now)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: KabarTheme.monoStamp(
                    context,
                    fontSize: 10,
                    color: palette.inkMuted,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
