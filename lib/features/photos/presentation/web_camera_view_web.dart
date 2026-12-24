import 'dart:convert';
import 'dart:js_interop';
import 'dart:typed_data';
import 'dart:ui_web' as ui_web;
import 'package:kabar/features/photos/data/photo_processor.dart';
import 'package:kabar/features/photos/presentation/web_camera_view.dart';
import 'package:material_ui/material_ui.dart';
import 'package:web/web.dart' as web;

int _nextCameraViewId = 0;

Widget buildWebLiveCameraView({
  required void Function(WebCameraHandle handle) onReady,
  required void Function(String message) onError,
}) {
  return _WebLiveCameraWidget(onReady: onReady, onError: onError);
}

class _WebLiveCameraWidget extends StatefulWidget {
  const _WebLiveCameraWidget({
    required this.onReady,
    required this.onError,
  });

  final void Function(WebCameraHandle handle) onReady;
  final void Function(String message) onError;

  @override
  State<_WebLiveCameraWidget> createState() => _WebLiveCameraWidgetState();
}

class _WebLiveCameraWidgetState extends State<_WebLiveCameraWidget>
    with WidgetsBindingObserver
    implements WebCameraHandle {
  late final String _viewType;
  late final web.HTMLVideoElement _videoElement;
  web.MediaStream? _activeStream;
  bool _useFrontCamera = false;
  bool _isDisposed = false;
  int _streamSeq = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _viewType = 'brb-live-camera-${_nextCameraViewId++}';
    _videoElement = web.HTMLVideoElement()
      ..autoplay = true
      ..muted = true
      ..playsInline = true
      ..setAttribute('playsinline', 'true')
      ..style.width = '100%'
      ..style.height = '100%'
      ..style.objectFit = 'cover'
      ..style.backgroundColor = '#1B1614';

    ui_web.platformViewRegistry.registerViewFactory(
      _viewType,
      (int viewId) => _videoElement,
    );

    _startStream(useFront: false);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.detached) {
      stopStream();
    } else if (state == AppLifecycleState.resumed &&
        !_isDisposed &&
        _activeStream == null) {
      _startStream(useFront: _useFrontCamera);
    }
  }

  Future<void> _startStream({required bool useFront}) async {
    final seq = ++_streamSeq;
    stopStream();
    try {
      final mediaDevices = web.window.navigator.mediaDevices;
      final videoConstraints = <String, Object>{
        'facingMode': useFront ? 'user' : 'environment',
        'width': <String, Object>{'ideal': 1080},
        'height': <String, Object>{'ideal': 1080},
      }.jsify();

      final constraints = web.MediaStreamConstraints(
        audio: false.toJS,
        video: videoConstraints ?? true.toJS,
      );
      final stream = await mediaDevices.getUserMedia(constraints).toDart;

      if (_isDisposed || seq != _streamSeq) {
        for (final track in stream.getTracks().toDart) {
          track.stop();
        }
        return;
      }

      _activeStream = stream;
      _useFrontCamera = useFront;
      _videoElement.srcObject = stream;
      _videoElement.style.transform = useFront ? 'scaleX(-1)' : 'none';
      try {
        await _videoElement.play().toDart;
      } catch (_) {}

      if (mounted && seq == _streamSeq) {
        widget.onReady(this);
      }
    } catch (_) {
      if (seq != _streamSeq || _isDisposed) return;
      if (!useFront) {
        // Fallback to front camera if device has no rear camera
        try {
          final fallbackConstraints = web.MediaStreamConstraints(
            audio: false.toJS,
            video: <String, Object>{'facingMode': 'user'}.jsify() ?? true.toJS,
          );
          final stream = await web.window.navigator.mediaDevices
              .getUserMedia(fallbackConstraints)
              .toDart;
          if (_isDisposed || seq != _streamSeq) {
            for (final track in stream.getTracks().toDart) {
              track.stop();
            }
            return;
          }
          _activeStream = stream;
          _useFrontCamera = true;
          _videoElement.srcObject = stream;
          _videoElement.style.transform = 'scaleX(-1)';
          try {
            await _videoElement.play().toDart;
          } catch (_) {}
          if (mounted && seq == _streamSeq) widget.onReady(this);
          return;
        } catch (_) {}
      }

      if (mounted && seq == _streamSeq) {
        widget.onError(
          'Izin kamera belum aktif. Izinkan kamera di browser lalu coba lagi ya.',
        );
      }
    }
  }

  @override
  Future<void> switchCamera() async {
    await _startStream(useFront: !_useFrontCamera);
  }

  @override
  Future<Uint8List?> captureSquareJpeg() async {
    final videoWidth = _videoElement.videoWidth;
    final videoHeight = _videoElement.videoHeight;
    if (videoWidth <= 0 || videoHeight <= 0) return null;

    final side = videoWidth < videoHeight ? videoWidth : videoHeight;
    final sx = (videoWidth - side) / 2;
    final sy = (videoHeight - side) / 2;

    final canvas = web.HTMLCanvasElement()
      ..width = polaroidTargetSize
      ..height = polaroidTargetSize;
    final ctx = canvas.getContext('2d') as web.CanvasRenderingContext2D?;
    if (ctx == null) return null;

    ctx.save();
    if (_useFrontCamera) {
      ctx.translate(polaroidTargetSize.toDouble(), 0);
      ctx.scale(-1, 1);
    }
    ctx.drawImage(
      _videoElement,
      sx,
      sy,
      side.toDouble(),
      side.toDouble(),
      0,
      0,
      polaroidTargetSize.toDouble(),
      polaroidTargetSize.toDouble(),
    );
    ctx.restore();

    for (final quality in const [0.84, 0.72, 0.58]) {
      final dataUrl = canvas.toDataURL('image/jpeg', quality.toJS);
      final commaIdx = dataUrl.indexOf(',');
      if (commaIdx < 0) continue;
      final bytes = base64Decode(dataUrl.substring(commaIdx + 1));
      if (bytes.lengthInBytes <= polaroidMaxUploadBytes) {
        return bytes;
      }
    }

    final fallbackUrl = canvas.toDataURL('image/jpeg', 0.45.toJS);
    final idx = fallbackUrl.indexOf(',');
    return idx >= 0 ? base64Decode(fallbackUrl.substring(idx + 1)) : null;
  }

  @override
  void stopStream() {
    final stream = _activeStream;
    _activeStream = null;
    if (stream != null) {
      for (final track in stream.getTracks().toDart) {
        track.stop();
      }
    }
    _videoElement.srcObject = null;
  }

  @override
  void dispose() {
    _isDisposed = true;
    WidgetsBinding.instance.removeObserver(this);
    stopStream();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return HtmlElementView(viewType: _viewType);
  }
}
