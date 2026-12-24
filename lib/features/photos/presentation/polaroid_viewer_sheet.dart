import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kabar/core/theme/kabar_palette.dart';
import 'package:kabar/core/theme/kabar_theme.dart';
import 'package:kabar/features/home/presentation/home_controller.dart';
import 'package:kabar/features/photos/data/photo_repository.dart';
import 'package:kabar/features/photos/data/photo_saver.dart';
import 'package:kabar/features/photos/domain/photo_models.dart';
import 'package:kabar/features/photos/presentation/polaroid_image_box.dart';
import 'package:kabar/shared/widgets/chunky_paper_button.dart';
import 'package:kabar/shared/widgets/paper_card.dart';
import 'package:material_ui/material_ui.dart';

class PolaroidViewerSheet extends ConsumerStatefulWidget {
  const PolaroidViewerSheet({
    super.key,
    required this.photos,
    required this.myUid,
    this.initialIndex = 0,
  });

  final List<PolaroidPhoto> photos;
  final String myUid;
  final int initialIndex;

  @override
  ConsumerState<PolaroidViewerSheet> createState() =>
      _PolaroidViewerSheetState();
}

class _PolaroidViewerSheetState extends ConsumerState<PolaroidViewerSheet> {
  late final PageController _pageController;
  late List<PolaroidPhoto> _items;
  late int _currentIndex;
  bool _isSaving = false;
  bool _isDeleting = false;

  @override
  void initState() {
    super.initState();
    _items = List<PolaroidPhoto>.from(widget.photos);
    _currentIndex = widget.initialIndex.clamp(0, _items.isEmpty ? 0 : _items.length - 1);
    _pageController = PageController(initialPage: _currentIndex);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _saveCurrent() async {
    if (_items.isEmpty || _isSaving) return;
    final photo = _items[_currentIndex];
    setState(() => _isSaving = true);
    try {
      final bytes = await ref.read(photoRepositoryProvider).fetchPhotoBytes(
            coupleId: photo.coupleId,
            photoId: photo.id,
          );
      if (bytes == null || bytes.isEmpty) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Foto belum selesai dimuat.')),
        );
        return;
      }
      final saved = await savePolaroidToDevice(
        bytes: bytes,
        fileName: 'brb_${photo.id}',
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            saved
                ? 'Foto udah kesimpen di HP-mu.'
                : 'Izin simpan foto belum aktif.',
          ),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Belum berhasil nyimpen foto ke HP-mu.')),
      );
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _confirmDeleteCurrent() async {
    if (_items.isEmpty || _isDeleting) return;
    final photo = _items[_currentIndex];
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: const Text('Hapus foto ini?'),
        content: const Text(
          'Foto ini bakal dihapus permanen dari galeri kalian.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(false),
            child: const Text('Batal'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(true),
            child: Text(
              'Hapus',
              style: TextStyle(color: Theme.of(dialogCtx).colorScheme.error),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _isDeleting = true);
    try {
      await ref.read(photoRepositoryProvider).deletePolaroid(
            coupleId: photo.coupleId,
            photoId: photo.id,
          );
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      setState(() {
        _items.removeWhere((p) => p.id == photo.id);
        if (_currentIndex >= _items.length && _currentIndex > 0) {
          _currentIndex = _items.length - 1;
        }
        _isDeleting = false;
      });
      messenger.showSnackBar(
        const SnackBar(content: Text('Foto dihapus.')),
      );
      if (_items.isEmpty) {
        Navigator.of(context).pop();
      } else {
        _pageController.jumpToPage(_currentIndex);
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _isDeleting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Belum berhasil hapus foto. Coba lagi ya.')),
      );
    }
  }

  void _quickReact(String text, String pushEmoji) {
    ref.read(homeControllerProvider.notifier).sendQuickReply(
          text,
          pushEmoji: pushEmoji,
        );
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Balasan "$text" terkirim.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    if (_items.isEmpty) return const SizedBox.shrink();

    final current = _items[_currentIndex];
    final isMine = current.senderUid == widget.myUid;
    final now = DateTime.now();

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 10, 18, 20),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
            Center(
              child: Container(
                width: 42,
                height: 4,
                decoration: BoxDecoration(
                  color: palette.borderStrong,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isMine ? 'Dari Kamu' : 'Dari ${current.senderName}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      Text(
                        current.formattedStamp(now),
                        style: KabarTheme.monoStamp(
                          context,
                          fontSize: 12,
                          color: palette.inkMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                if (_items.length > 1)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: palette.bgPaper,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: palette.borderInk, width: 1.2),
                    ),
                    child: Text(
                      '${_currentIndex + 1}/${_items.length}',
                      style: KabarTheme.monoStamp(context, fontSize: 11),
                    ),
                  ),
                IconButton(
                  tooltip: 'Hapus Foto',
                  onPressed: _isDeleting ? null : _confirmDeleteCurrent,
                  icon: _isDeleting
                      ? SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: palette.inkMuted,
                          ),
                        )
                      : Icon(
                          Icons.delete_outline_rounded,
                          color: palette.inkMuted,
                        ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 332,
              child: PageView.builder(
                controller: _pageController,
                physics: _isDeleting
                    ? const NeverScrollableScrollPhysics()
                    : null,
                itemCount: _items.length,
                onPageChanged: (index) => setState(() => _currentIndex = index),
                itemBuilder: (ctx, index) {
                  final item = _items[index];
                  return Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: PaperCard(
                      padding: const EdgeInsets.fromLTRB(10, 10, 10, 14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(
                            child: PolaroidImageBox(
                              coupleId: item.coupleId,
                              photoId: item.id,
                              borderRadius: 12,
                            ),
                          ),
                          if (item.caption.isNotEmpty) ...[
                            const SizedBox(height: 10),
                            Text(
                              item.caption,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                              style: Theme.of(ctx).textTheme.bodyMedium,
                            ),
                          ],
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: ChunkyPaperButton(
                    tone: ChunkyTone.paper,
                    minHeight: 50,
                    enabled: !_isSaving,
                    onPressed: _saveCurrent,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.download_rounded, size: 18),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            _isSaving ? 'Menyimpan...' : 'Simpan Foto',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (!isMine) ...[
                  const SizedBox(width: 10),
                  Expanded(
                    child: ChunkyPaperButton(
                      tone: ChunkyTone.blush,
                      minHeight: 50,
                      onPressed: () => _quickReact('Gemes banget!', '🤍'),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.favorite_rounded, size: 17),
                          SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              'Suka banget',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    ),
    );
  }
}
