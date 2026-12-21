import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../data/wallet_preferences.dart';
import '../../ui/theme.dart';
import 'surface_grain.dart';

extension WalletTextureView on WalletTexture {
  String get label => switch (this) {
    WalletTexture.smooth => 'Гладкая',
    WalletTexture.grid => 'Сетка',
    WalletTexture.perforated => 'Перфорация',
    WalletTexture.woven => 'Плетение',
    WalletTexture.leather => 'Кожа',
    WalletTexture.glass => 'Дымчатое стекло',
    WalletTexture.ribbed => 'Рифление',
  };
}

// Use the very same lip for the overlay cutout and the painted pocket.
const _lipStart = Offset(24, 16);
Offset _lipEnd(double width) => Offset(width - 29, 2);

Path pocketShape(Size size) {
  final width = size.width;
  final end = _lipEnd(width);
  final bottom = size.height - WalletPocket.baseInset;
  return Path()
    ..moveTo(0, 37)
    ..quadraticBezierTo(0, 19, _lipStart.dx, _lipStart.dy)
    ..lineTo(end.dx, end.dy)
    ..quadraticBezierTo(width, 1, width, 26)
    ..lineTo(width, bottom - 22)
    ..quadraticBezierTo(width, bottom, width - 23, bottom)
    ..lineTo(24, bottom)
    ..quadraticBezierTo(0, bottom, 0, bottom - 22)
    ..close();
}

class WalletPocket extends StatelessWidget {
  const WalletPocket({
    super.key,
    required this.texture,
    this.tint = Kit.accent,
  });

  static const height = 86.0;
  static const baseInset = 2.0;

  static ({double y, double angle}) lip(double width) {
    final span = _lipEnd(width) - _lipStart;
    if (span.dx <= 0) return (y: _lipStart.dy, angle: 0);
    return (
      y: _lipStart.dy + (width / 2 - _lipStart.dx) * span.dy / span.dx,
      angle: span.direction,
    );
  }

  final WalletTexture texture;
  final Color tint;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(painter: _PocketPainter(texture, tint));
}

class _PocketPainter extends CustomPainter {
  const _PocketPainter(this.texture, this.tint);

  final WalletTexture texture;
  final Color tint;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    // Keep the seams and bevels proportional on the settings swatches.
    final scale = size.height / WalletPocket.height;
    final bounds = Offset.zero & (size / scale);
    final width = bounds.width;
    final bottom = bounds.height - WalletPocket.baseInset;
    final path = pocketShape(bounds.size);
    canvas.save();
    canvas.scale(scale);
    // The flush glass edge already has the backing's soft shadow.
    if (scale == 1 && texture != WalletTexture.glass) {
      canvas.drawShadow(path, const Color(0x5B10131A), 7, false);
    }
    final fill = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFF35383E), Color(0xFF191C20)],
      ).createShader(bounds);
    canvas.drawPath(path, fill);

    canvas.save();
    canvas.clipPath(path);
    switch (texture) {
      case WalletTexture.smooth:
        break;
      case WalletTexture.grid:
        final grid = Path();
        for (double x = 0; x < width; x += 4) {
          grid
            ..moveTo(x, 0)
            ..lineTo(x, bottom);
        }
        for (double y = 0; y < bottom; y += 4) {
          grid
            ..moveTo(0, y)
            ..lineTo(width, y);
        }
        _relief(canvas, grid, .6);
      case WalletTexture.perforated:
        final holes = Path();
        for (double y = 0; y < bottom; y += 4) {
          for (double x = 0; x < width; x += 4) {
            holes.addOval(Rect.fromCircle(center: Offset(x, y), radius: .92));
          }
        }
        _relief(canvas, holes, 0);
      case WalletTexture.woven:
        final threads = Path();
        for (double x = -bottom; x < width; x += 3) {
          threads
            ..moveTo(x, bottom)
            ..lineTo(x + bottom, 0);
        }
        _relief(canvas, threads, .82);
        canvas.drawRect(bounds, Paint()..shader = SurfaceGrain.matte);
      case WalletTexture.leather:
        canvas.drawRect(bounds, Paint()..shader = SurfaceGrain.leather);
      case WalletTexture.ribbed:
        _ribs(canvas, bounds);
      case WalletTexture.glass:
        // Simulate light scattered from the active card. The opaque base
        // still hides the moving card's lower edge during swipe and QR lift.
        canvas.drawRect(
          bounds,
          Paint()
            ..shader = LinearGradient(
              begin: const Alignment(-.025, -1),
              end: const Alignment(.025, 1),
              colors: [
                tint.withValues(alpha: .64),
                tint.withValues(alpha: .20),
                tint.withValues(alpha: 0),
              ],
              stops: const [0, .34, .78],
            ).createShader(bounds),
        );
        canvas.drawRect(
          bounds,
          Paint()
            ..shader = const LinearGradient(
              begin: Alignment(-1, -.6),
              end: Alignment(1, .6),
              colors: [Color(0x38FFFFFF), Color(0x14FFFFFF), Color(0x00FFFFFF)],
              stops: [0, .23, .232],
            ).createShader(bounds),
        );
        canvas.drawPath(
          path,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3
            ..color = const Color(0x50FFFFFF),
        );
    }
    canvas.restore();

    final edge = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = texture == WalletTexture.glass
          ? const Color(0xCCFFFFFF)
          : const Color(0x6BA0A7B5);
    final upperEdge = Path()
      ..moveTo(2, 33)
      ..quadraticBezierTo(5, 19, 24, 17)
      ..lineTo(width - 29, 3)
      ..quadraticBezierTo(width - 4, 2, width - 2, 22);
    canvas.drawPath(upperEdge, edge);
    if (texture != WalletTexture.glass && texture != WalletTexture.ribbed) {
      final leather = texture == WalletTexture.leather;
      edge
        ..color = leather ? const Color(0xFFE2374A) : const Color(0x35A0A7B5)
        ..strokeWidth = leather ? 1.25 : 1;
      final seam = Path()
        ..moveTo(10, bottom - 24)
        ..quadraticBezierTo(10, bottom - 9, 25, bottom - 9)
        ..lineTo(width - 24, bottom - 9)
        ..quadraticBezierTo(width - 10, bottom - 9, width - 10, bottom - 24);
      final stitches = Path();
      for (final contour in seam.computeMetrics()) {
        for (
          var distance = 0.0;
          distance < contour.length;
          distance += leather ? 6 : 5
        ) {
          stitches.addPath(
            contour.extractPath(distance, distance + (leather ? 4 : 2)),
            Offset.zero,
          );
        }
      }
      if (leather) {
        canvas.drawPath(
          stitches.shift(const Offset(0, 1)),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2
            ..color = Colors.black54,
        );
      }
      canvas.drawPath(stitches, edge);
    }
    canvas.restore();
  }

  void _relief(Canvas canvas, Path marks, double stroke) {
    final paint = Paint()
      ..style = stroke == 0 ? PaintingStyle.fill : PaintingStyle.stroke
      ..strokeWidth = stroke;
    canvas.drawPath(
      marks.shift(const Offset(.38, .56)),
      paint..color = const Color(0x18FFFFFF),
    );
    canvas.drawPath(
      marks,
      paint
        ..color = stroke == 0
            ? const Color(0x93000000)
            : const Color(0x55000000),
    );
  }

  void _ribs(Canvas canvas, Rect bounds) {
    const pitch = 7.0;
    final count = math.max(1, (bounds.width * .245 / pitch).floor());
    for (var i = 0; i < count; i++) {
      final strength = math.min(1.0, (count - i) / 3);
      final groove = LinearGradient(
        colors: [
          Colors.black.withValues(alpha: .66 * strength),
          Colors.white.withValues(alpha: .095 * strength),
          Colors.black.withValues(alpha: .19 * strength),
        ],
        stops: const [0, .25, 1],
      );
      for (final x in [i * pitch, bounds.width - (i + 1) * pitch]) {
        final rect = Rect.fromLTWH(x, 0, pitch, bounds.height);
        canvas.drawRect(rect, Paint()..shader = groove.createShader(rect));
      }
    }
  }

  @override
  bool shouldRepaint(_PocketPainter oldDelegate) =>
      texture != oldDelegate.texture || tint != oldDelegate.tint;
}
