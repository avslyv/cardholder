import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../data/cardholder_api.dart';
import '../../data/photo_file.dart';
import '../../data/qr_scan.dart';
import '../../ui/shared.dart';
import '../../ui/theme.dart';
import 'qr_camera.dart' if (dart.library.js_interop) 'qr_camera_web.dart';

class QrScanner extends StatefulWidget {
  const QrScanner({super.key});

  @override
  State<QrScanner> createState() => _QrScannerState();
}

class _QrScannerState extends State<QrScanner> {
  bool _reading = false;
  bool _finished = false;
  int _attempt = 0;
  String? _error;

  void _accept(String raw) {
    // The camera can deliver several frames during the route's exit transition.
    if (!mounted ||
        _finished ||
        _reading ||
        ModalRoute.isCurrentOf(context) != true) {
      return;
    }
    final contact = contactFromQr(raw);
    if (contact == null) {
      const message =
          'В коде нет визитки. Выберите QR-код с одним контактом vCard.';
      if (_error != message) setState(() => _error = message);
      return;
    }
    _finished = true;
    Navigator.pop(context, contact);
  }

  Future<void> _pick() async {
    if (_reading || _finished) return;
    setState(() {
      _error = null;
      _reading = true;
    });
    String? code;
    try {
      final image = await PhotoFile.pick();
      if (image == null) return;
      try {
        code = await readQrImage(image);
      } finally {
        image.dispose();
      }
      if (code == null) {
        _error = 'QR-код не найден. Выберите снимок, где код виден целиком.';
      }
    } on ApiFailure catch (error) {
      _error = error.message;
    } catch (_) {
      _error = 'Не удалось прочитать изображение. Выберите другое.';
    } finally {
      if (mounted) setState(() => _reading = false);
    }
    if (code != null) _accept(code);
  }

  Widget _cameraError(bool denied) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          const Icon(Icons.no_photography_outlined, color: Kit.white, size: 36),
          const SizedBox(height: 12),
          Text(
            denied ? 'Нет доступа к камере' : 'Камера недоступна',
            style: Kit.heading.copyWith(color: Kit.white),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          Text(
            denied
                ? 'Разрешите доступ в настройках или выберите снимок с кодом.'
                : 'Проверьте камеру или выберите снимок с кодом.',
            style: Kit.small.copyWith(color: Kit.white),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 12),
          TextButton.icon(
            onPressed: () => setState(() => _attempt++),
            style: TextButton.styleFrom(foregroundColor: Kit.white),
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('Повторить'),
          ),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: const PageAppBar(
      title: FittedBox(fit: BoxFit.scaleDown, child: Text('Сканер визиток')),
    ),
    body: ActionPageBody(
      action: FilledButton.icon(
        onPressed: _reading ? null : _pick,
        icon: const Icon(Icons.photo_library_outlined),
        label: const Text('Выбрать изображение', textAlign: TextAlign.center),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: AspectRatio(
                aspectRatio: 1,
                child: ClipRRect(
                  borderRadius: Kit.sheet,
                  child: ColoredBox(
                    color: Kit.ink,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        if (_reading)
                          const Center(
                            child: ProgressGlyph(
                              color: Kit.white,
                              label: 'Читаем QR-код',
                            ),
                          )
                        else if (!_finished)
                          QrCamera(
                            key: ValueKey(_attempt),
                            onCode: _accept,
                            errorBuilder: _cameraError,
                          ),
                        const IgnorePointer(
                          child: CustomPaint(painter: _Corners()),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 20),
          if (_error case final message?) ...[
            ErrorNotice(message),
            const SizedBox(height: 12),
          ],
          const Text(
            'QR-код с контактом',
            style: Kit.heading,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          Text(
            'Наведите камеру на код или выберите снимок. Перед сохранением вы сможете проверить данные.',
            style: Kit.body.copyWith(color: Kit.secondary),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    ),
  );
}

class _Corners extends CustomPainter {
  const _Corners();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Kit.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    final inset = size.width * .08;
    final corner = Path()
      ..moveTo(inset, inset + 26)
      ..relativeLineTo(0, -14)
      ..relativeQuadraticBezierTo(0, -12, 12, -12)
      ..relativeLineTo(14, 0);
    for (var i = 0; i < 4; i++) {
      canvas.drawPath(corner, paint);
      canvas.translate(size.width, 0);
      canvas.rotate(math.pi / 2);
    }
  }

  @override
  bool shouldRepaint(_Corners oldDelegate) => false;
}
