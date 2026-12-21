import 'dart:async';
import 'dart:js_interop';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:web/web.dart' as web;

import '../../data/qr_scan.dart';

// Use the same bundled decoder as photo import. The demo must run offline,
// including in browsers without the native BarcodeDetector API.
class QrCamera extends StatefulWidget {
  const QrCamera({super.key, required this.onCode, required this.errorBuilder});

  final ValueChanged<String> onCode;
  final Widget Function(bool denied) errorBuilder;

  @override
  State<QrCamera> createState() => _QrCameraState();
}

class _QrCameraState extends State<QrCamera> {
  web.MediaStream? _stream;
  Timer? _timer;
  bool? _denied;
  late final StreamSubscription<web.Event> _visibility;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _visibility = web.document.onVisibilityChange.listen((_) {
      if (web.document.hidden) _stop();
      if (mounted) setState(() {});
    });
  }

  Future<void> _start(Object element) async {
    final generation = _generation;
    final video = element as web.HTMLVideoElement;
    video
      ..muted = true
      ..playsInline = true
      ..style.objectFit = 'cover'
      ..style.pointerEvents = 'none';
    try {
      final stream = await web.window.navigator.mediaDevices
          .getUserMedia(
            web.MediaStreamConstraints(
              video: web.MediaTrackConstraints(facingMode: 'environment'.toJS),
            ),
          )
          .toDart;
      if (generation != _generation) {
        for (final track in stream.getTracks().toDart) {
          track.stop();
        }
        return;
      }
      _stream = stream;
      video.srcObject = stream;
      await video.play().toDart;
      if (generation != _generation) return;
      final side = math.min(960, math.min(video.videoWidth, video.videoHeight));
      final canvas = web.HTMLCanvasElement()
        ..width = side
        ..height = side;
      final context = canvas.getContext('2d')! as web.CanvasRenderingContext2D;
      _timer = Timer.periodic(const Duration(milliseconds: 300), (_) {
        if (video.readyState < 2) return;
        final size = math.min(video.videoWidth, video.videoHeight);
        context.drawImage(
          video,
          (video.videoWidth - size) / 2,
          (video.videoHeight - size) / 2,
          size,
          size,
          0,
          0,
          side,
          side,
        );
        final data = context.getImageData(0, 0, side, side).data.toDart;
        final code = readQrPixels((
          width: side,
          height: side,
          pixels: Int32List.sublistView(data),
        ));
        if (code != null) widget.onCode(code);
      });
    } catch (error) {
      if (generation != _generation) return;
      _stop();
      if (mounted) {
        final jsError = error as JSAny;
        setState(
          () => _denied =
              jsError.isA<web.DOMException>() &&
              (jsError as web.DOMException).name == 'NotAllowedError',
        );
      }
    }
  }

  void _stop() {
    _generation++;
    _timer?.cancel();
    for (final track
        in _stream?.getTracks().toDart ?? <web.MediaStreamTrack>[]) {
      track.stop();
    }
    _stream = null;
  }

  @override
  void dispose() {
    _visibility.cancel();
    _stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_denied case final denied?) return widget.errorBuilder(denied);
    if (web.document.hidden) return const SizedBox.shrink();
    return HtmlElementView.fromTagName(
      key: ValueKey(_generation),
      tagName: 'video',
      onElementCreated: _start,
    );
  }
}
