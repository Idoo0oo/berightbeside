import 'dart:async';
import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kabar/core/theme/kabar_palette.dart';
import 'package:kabar/core/theme/kabar_theme.dart';
import 'package:kabar/features/photos/data/photo_processor.dart';
import 'package:kabar/features/photos/data/photo_repository.dart';
import 'package:kabar/features/photos/domain/photo_models.dart';
import 'package:kabar/features/photos/presentation/web_camera_view.dart';
import 'package:kabar/shared/widgets/chunky_paper_button.dart';
import 'package:kabar/shared/widgets/paper_card.dart';
import 'package:kabar/shared/widgets/stationery_backdrop.dart';
import 'package:material_ui/material_ui.dart';

/// Camera-only Polaroid capture screen (zero gallery picker).
/// Uses native `camera` plugin on Android/iOS and live `getUserMedia` + `<canvas>` on Web PWA.
class PolaroidCameraScreen extends ConsumerStatefulWidget {
  const PolaroidCameraScreen({
    super.key,
    required this.coupleId,
    required this.displayName,
    this.isLiveSession = true,
  });

  final String coupleId;
  final String displayName;
  final bool isLiveSession;

  @override
  ConsumerState<PolaroidCameraScreen> createState() =>
      _PolaroidCameraScreenState();
}

class _PolaroidCameraScreenState extends ConsumerState<PolaroidCameraScreen>
    with WidgetsBindingObserver {
  final TextEditingController _captionController = TextEditingController();

  // Native mobile camera state
  List<CameraDescription> _cameras = const [];
  CameraController? _nativeController;
  int _selectedCameraIndex = 0;
  bool _isInitializingNative = !kIsWeb;
  int _cameraInitSeq = 0;

  // Web live camera state
  WebCameraHandle? _webCameraHandle;
  bool _webCameraReady = false;

  // Shared capture & upload state
  String? _cameraError;
  bool _isCapturing = false;
  bool _isUploading = false;
  Uint8List? _capturedJpeg;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (!kIsWeb) {
      unawaited(_initNativeCamera());
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (kIsWeb) return;
    if (state == AppLifecycleState.resumed) {
      if (_capturedJpeg == null &&
          _cameras.isNotEmpty &&
          _nativeController == null &&
          !_isInitializingNative) {
        setState(() => _isInitializingNative = true);
        unawaited(_startNativeController(_cameras[_selectedCameraIndex]));
      }
      return;
    }

    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      _cameraInitSeq += 1;
      final controller = _nativeController;
      if (controller != null) {
        setState(() => _nativeController = null);
        unawaited(controller.dispose());
      }
    }
  }

  Future<void> _initNativeCamera() async {
    setState(() {
      _isInitializingNative = true;
      _cameraError = null;
    });
    try {
      final list = await availableCameras();
      if (!mounted) return;
      if (list.isEmpty) {
        setState(() {
          _isInitializingNative = false;
          _cameraError = 'Kamera tidak ditemukan di perangkat ini.';
        });
        return;
      }
      _cameras = list;
      final rearIndex = list.indexWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
      );
      _selectedCameraIndex = rearIndex >= 0 ? rearIndex : 0;
      await _startNativeController(list[_selectedCameraIndex]);
    } on CameraException catch (e) {
      if (!mounted) return;
      setState(() {
        _isInitializingNative = false;
        _cameraError = e.code == 'CameraAccessDenied'
            ? 'Izin kamera ditolak. Aktifkan izin kamera di Pengaturan HP ya.'
            : 'Kamera belum siap. Coba lagi sebentar ya.';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isInitializingNative = false;
        _cameraError = 'Belum bisa buka kamera. Cek izin kameranya dulu ya.';
      });
    }
  }

  Future<void> _startNativeController(CameraDescription desc) async {
    final initSeq = ++_cameraInitSeq;
    final previous = _nativeController;
    if (previous != null) {
      if (mounted) {
        setState(() => _nativeController = null);
      } else {
        _nativeController = null;
      }
      await previous.dispose();
    }

    if (!mounted || initSeq != _cameraInitSeq) return;

    final next = CameraController(
      desc,
      ResolutionPreset.medium,
      enableAudio: false,
      imageFormatGroup: ImageFormatGroup.jpeg,
    );
    try {
      await next.initialize();
      if (!mounted || initSeq != _cameraInitSeq) {
        await next.dispose();
        return;
      }
      setState(() {
        _nativeController = next;
        _isInitializingNative = false;
        _cameraError = null;
      });
    } catch (_) {
      await next.dispose();
      if (!mounted || initSeq != _cameraInitSeq) return;
      setState(() {
        _isInitializingNative = false;
        _cameraError = 'Kamera belum mau nyala. Coba buka ulang ya.';
      });
    }
  }

  Future<void> _switchCamera() async {
    if (_isCapturing || _isUploading) return;
    HapticFeedback.selectionClick();
    if (kIsWeb) {
      await _webCameraHandle?.switchCamera();
      return;
    }
    if (_cameras.length < 2) return;
    _selectedCameraIndex = (_selectedCameraIndex + 1) % _cameras.length;
    setState(() => _isInitializingNative = true);
    await _startNativeController(_cameras[_selectedCameraIndex]);
  }

  Future<void> _capturePhoto() async {
    if (_isCapturing || _isUploading) return;
    HapticFeedback.mediumImpact();
    setState(() {
      _isCapturing = true;
      _cameraError = null;
    });

    try {
      Uint8List? jpegBytes;
      if (kIsWeb) {
        jpegBytes = await _webCameraHandle?.captureSquareJpeg();
        _webCameraHandle?.stopStream();
      } else {
        final controller = _nativeController;
        if (controller == null || !controller.value.isInitialized) return;
        final xFile = await controller.takePicture();
        final rawBytes = await xFile.readAsBytes();
        final isFront =
            controller.description.lensDirection == CameraLensDirection.front;
        jpegBytes = await preparePolaroidJpeg(
          rawBytes,
          flipHorizontal: isFront,
        );
      }

      if (!mounted) return;
      if (jpegBytes == null || jpegBytes.isEmpty) {
        setState(() {
          _cameraError = 'Hasil jepretan kosong. Coba jepret sekali lagi ya.';
        });
        return;
      }

      setState(() {
        _capturedJpeg = jpegBytes;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _cameraError = 'Belum berhasil ambil foto. Coba lagi ya.';
      });
    } finally {
      if (mounted && _isCapturing) {
        setState(() => _isCapturing = false);
      }
    }
  }

  Future<void> _retake() async {
    if (_isUploading) return;
    setState(() {
      _capturedJpeg = null;
      _captionController.clear();
      _cameraError = null;
      if (kIsWeb) {
        _webCameraReady = false;
        _webCameraHandle = null;
      }
    });
    if (!kIsWeb && _cameras.isNotEmpty) {
      if (_nativeController == null || !_nativeController!.value.isInitialized) {
        setState(() => _isInitializingNative = true);
        await _startNativeController(_cameras[_selectedCameraIndex]);
      }
    }
  }

  Future<void> _sendPolaroid() async {
    final bytes = _capturedJpeg;
    if (bytes == null || _isUploading) return;
    if (!widget.isLiveSession || widget.coupleId.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Masuk akun dan sambungkan pasangan dulu buat kirim foto.',
            ),
          ),
        );
        Navigator.of(context).pop<PolaroidPhoto?>(null);
      }
      return;
    }

    setState(() => _isUploading = true);
    try {
      final photo = await ref.read(photoRepositoryProvider).uploadPolaroid(
            coupleId: widget.coupleId,
            displayName: widget.displayName,
            jpegBytes: bytes,
            caption: _captionController.text.trim(),
          );
      if (!mounted) return;
      Navigator.of(context).pop<PolaroidPhoto>(photo);
    } catch (e) {
      if (!mounted) return;
      setState(() => _isUploading = false);
      final msg = e is StateError
          ? e.message
          : 'Belum berhasil kirim foto. Cek sinyalmu dulu ya.';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(msg)),
      );
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _captionController.dispose();
    _webCameraHandle?.stopStream();
    final controller = _nativeController;
    _nativeController = null;
    if (controller != null) {
      unawaited(controller.dispose());
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final hasPreview = _capturedJpeg != null;
    final canCapture = kIsWeb
        ? _webCameraReady && _cameraError == null
        : (_nativeController?.value.isInitialized ?? false) &&
            !_isInitializingNative &&
            _cameraError == null;

    return Scaffold(
      body: StationeryBackdrop(
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Pinned top bar
                  Padding(
                    padding: const EdgeInsets.fromLTRB(10, 8, 12, 6),
                    child: Row(
                      children: [
                        IconButton(
                          tooltip: 'Tutup',
                          onPressed: _isUploading
                              ? null
                              : () => Navigator.of(context).pop(),
                          icon: Icon(
                            Icons.close_rounded,
                            color: palette.inkPrimary,
                          ),
                        ),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                hasPreview ? 'Cek Foto' : 'Kirim Foto',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                              Text(
                                'Langsung dari kamera, tanpa galeri',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                        if (!hasPreview && (kIsWeb || _cameras.length > 1))
                          IconButton(
                            tooltip: 'Ganti kamera',
                            onPressed: _switchCamera,
                            icon: Icon(
                              Icons.cameraswitch_rounded,
                              color: palette.inkPrimary,
                            ),
                          ),
                      ],
                    ),
                  ),

                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // Warm Polaroid Frame (1:1 live camera or captured preview)
                          PaperCard(
                            padding: const EdgeInsets.fromLTRB(12, 12, 12, 18),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                AspectRatio(
                                  aspectRatio: 1,
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(14),
                                    child: Container(
                                      color: const Color(0xFF1B1614),
                                      child: hasPreview
                                          ? Image.memory(
                                              _capturedJpeg!,
                                              fit: BoxFit.cover,
                                            )
                                          : _buildViewfinder(palette),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 12),
                                if (hasPreview)
                                  TextField(
                                    controller: _captionController,
                                    enabled: !_isUploading,
                                    maxLength: 50,
                                    textInputAction: TextInputAction.done,
                                    decoration: const InputDecoration(
                                      hintText: 'Tulis catatan singkat (opsional)...',
                                      counterText: '',
                                    ),
                                  )
                                else
                                  Row(
                                    children: [
                                      Icon(
                                        Icons.verified_outlined,
                                        size: 15,
                                        color: palette.accentSage,
                                      ),
                                      const SizedBox(width: 6),
                                      Expanded(
                                        child: Text(
                                          'Cuma kalian berdua yang bisa lihat.',
                                          style: KabarTheme.monoStamp(
                                            context,
                                            fontSize: 11,
                                            color: palette.inkMuted,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                              ],
                            ),
                          ),

                          const SizedBox(height: 20),

                          if (hasPreview)
                            Row(
                              children: [
                                Expanded(
                                  child: ChunkyPaperButton(
                                    tone: ChunkyTone.paper,
                                    enabled: !_isUploading,
                                    onPressed: _retake,
                                    child: const Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(Icons.refresh_rounded, size: 18),
                                        SizedBox(width: 6),
                                        Flexible(
                                          child: Text(
                                            'Ulangi',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  flex: 2,
                                  child: ChunkyPaperButton(
                                    tone: ChunkyTone.terracotta,
                                    enabled: !_isUploading,
                                    isMediumHaptic: true,
                                    onPressed: _sendPolaroid,
                                    child: _isUploading
                                        ? SizedBox(
                                            width: 18,
                                            height: 18,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                              color: palette.onAccent,
                                            ),
                                          )
                                        : const Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(Icons.send_rounded, size: 18),
                                              SizedBox(width: 8),
                                              Flexible(
                                                child: Text(
                                                  'Kirim Foto',
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                ),
                                              ),
                                            ],
                                          ),
                                  ),
                                ),
                              ],
                            )
                          else
                            ChunkyPaperButton(
                              tone: ChunkyTone.terracotta,
                              minHeight: 62,
                              enabled: canCapture && !_isCapturing,
                              isMediumHaptic: true,
                              onPressed: _capturePhoto,
                              child: _isCapturing
                                  ? SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2.2,
                                        color: palette.onAccent,
                                      ),
                                    )
                                  : const Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(Icons.camera_alt_rounded, size: 22),
                                        SizedBox(width: 10),
                                        Flexible(
                                          child: Text(
                                            'Jepret Sekarang',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                      ],
                                    ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildViewfinder(KabarPalette palette) {
    if (_cameraError != null) {
      return Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(
              Icons.videocam_off_outlined,
              size: 36,
              color: Color(0xFFF6EFE4),
            ),
            const SizedBox(height: 12),
            Text(
              _cameraError!,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: const Color(0xFFF6EFE4),
                  ),
            ),
            const SizedBox(height: 14),
            OutlinedButton(
              onPressed: () {
                if (kIsWeb) {
                  setState(() => _cameraError = null);
                } else {
                  unawaited(_initNativeCamera());
                }
              },
              child: const Text('Coba lagi'),
            ),
          ],
        ),
      );
    }

    if (kIsWeb) {
      return Stack(
        fit: StackFit.expand,
        children: [
          WebLiveCameraView(
            onReady: (handle) {
              _webCameraHandle = handle;
              if (mounted && !_webCameraReady) {
                setState(() => _webCameraReady = true);
              }
            },
            onError: (message) {
              if (mounted) {
                setState(() {
                  _webCameraReady = false;
                  _cameraError = message;
                });
              }
            },
          ),
          if (!_webCameraReady)
            const Center(
              child: CircularProgressIndicator(
                strokeWidth: 2.2,
                color: Color(0xFFF6EFE4),
              ),
            ),
        ],
      );
    }

    final controller = _nativeController;
    if (_isInitializingNative ||
        controller == null ||
        !controller.value.isInitialized) {
      return const Center(
        child: CircularProgressIndicator(
          strokeWidth: 2.2,
          color: Color(0xFFF6EFE4),
        ),
      );
    }

    // Center-crop preview cleanly inside the 1:1 square Polaroid window
    final previewSize = controller.value.previewSize;
    if (previewSize == null) {
      return CameraPreview(controller);
    }
    return FittedBox(
      fit: BoxFit.cover,
      child: SizedBox(
        width: previewSize.height,
        height: previewSize.width,
        child: CameraPreview(controller),
      ),
    );
  }
}
