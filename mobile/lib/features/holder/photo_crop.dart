import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../data/photo_file.dart';
import '../../ui/shared.dart';
import '../../ui/theme.dart';

class PhotoCrop extends StatefulWidget {
  const PhotoCrop(this.image, {super.key});
  final ui.Image image;

  @override
  State<PhotoCrop> createState() => _PhotoCropState();
}

class _PhotoCropState extends State<PhotoCrop> {
  static const _cropWidth = 420.0;

  late final _image = widget.image;
  late final _size = Size(_image.width.toDouble(), _image.height.toDouble());
  late Offset _center = _size.center(Offset.zero);
  double _zoom = 1;
  double _startZoom = 1;
  bool _saving = false;
  bool _error = false;

  Rect get _crop {
    final half = _size.shortestSide / (2 * _zoom);
    final center = Offset(
      _center.dx.clamp(half, _size.width - half),
      _center.dy.clamp(half, _size.height - half),
    );
    return Rect.fromCircle(center: center, radius: half);
  }

  void _move(double zoom, Offset delta) {
    setState(() {
      _zoom = zoom.clamp(1.0, 4.0);
      _center -= delta;
      _center = _crop.center;
    });
  }

  Future<void> _apply() async {
    setState(() => _saving = true);
    try {
      final jpeg = await PhotoFile.crop(_image, _crop);
      if (mounted) Navigator.pop(context, jpeg);
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = true;
        });
      }
    }
  }

  @override
  void dispose() {
    _image.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PopScope<Uint8List>(
    canPop: !_saving,
    child: Scaffold(
      appBar: const PageAppBar(
        title: Text('Выбор фото'),
        contentWidth: _cropWidth,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: _cropWidth),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Переместите фото и выберите масштаб.',
                    style: Kit.body,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 20),
                  AspectRatio(
                    aspectRatio: 1,
                    child: LayoutBuilder(
                      builder: (_, box) => GestureDetector(
                        onScaleStart: (_) => _startZoom = _zoom,
                        onScaleUpdate: _saving
                            ? null
                            : (details) => _move(
                                _startZoom * details.scale,
                                details.focalPointDelta *
                                    (_crop.width / box.maxWidth),
                              ),
                        child: ClipRRect(
                          borderRadius: Kit.card,
                          child: CustomPaint(painter: _Preview(_image, _crop)),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      IconButton(
                        tooltip: 'Уменьшить фото',
                        icon: const Icon(Icons.zoom_out_rounded),
                        onPressed: _saving || _zoom <= 1
                            ? null
                            : () => _move(_zoom - .25, Offset.zero),
                      ),
                      Expanded(
                        child: Slider(
                          value: _zoom,
                          min: 1,
                          max: 4,
                          semanticFormatterCallback: (value) =>
                              'Масштаб ${(value * 100).round()} %',
                          onChanged: _saving
                              ? null
                              : (v) => _move(v, Offset.zero),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Увеличить фото',
                        icon: const Icon(Icons.zoom_in_rounded),
                        onPressed: _saving || _zoom >= 4
                            ? null
                            : () => _move(_zoom + .25, Offset.zero),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  if (_error)
                    const ErrorNotice(
                      'Не удалось обработать фото. Выберите другое.',
                    ),
                  PageAction(
                    child: FilledButton(
                      onPressed: _saving ? null : _apply,
                      child: _saving
                          ? const ProgressGlyph(label: 'Обработка фото')
                          : const Text('Готово'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _Preview extends CustomPainter {
  const _Preview(this.image, this.crop);
  final ui.Image image;
  final Rect crop;

  @override
  void paint(Canvas canvas, Size size) {
    final bounds = Offset.zero & size;
    PhotoFile.draw(canvas, image, crop, bounds);
    final mask = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(bounds)
      ..addOval(bounds);
    canvas.drawPath(mask, Paint()..color = const Color(0x70000000));
    canvas.drawCircle(
      bounds.center,
      math.max(0, bounds.width / 2 - 1),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = Kit.white,
    );
  }

  @override
  bool shouldRepaint(_Preview old) => crop != old.crop || image != old.image;
}
