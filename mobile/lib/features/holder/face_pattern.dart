import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../data/cardholder_api.dart';
import 'card_finish.dart';

extension CardPatternView on CardPattern {
  String get label => switch (this) {
    CardPattern.waves => 'Волны',
    CardPattern.rings => 'Круги',
    CardPattern.stripes => 'Полосы',
    CardPattern.dots => 'Точки',
    CardPattern.none => 'Без рисунка',
    CardPattern.sparkles => 'Искры',
    CardPattern.honeycomb => 'Соты',
    CardPattern.flowers => 'Цветы',
    CardPattern.mountains => 'Горы',
    CardPattern.orbits => 'Орбиты',
    CardPattern.diamonds => 'Ромбы',
    CardPattern.zigzag => 'Зигзаги',
    CardPattern.checkers => 'Шахматка',
    CardPattern.arches => 'Арки',
    CardPattern.rays => 'Лучи',
    CardPattern.leaves => 'Листья',
    CardPattern.confetti => 'Конфетти',
    CardPattern.equalizer => 'Эквалайзер',
    CardPattern.skyline => 'Город',
    CardPattern.sunset => 'Закат',
    CardPattern.cubes => 'Кубы',
    CardPattern.weave => 'Плетёнка',
    CardPattern.pinwheels => 'Вертушки',
    CardPattern.maze => 'Лабиринт',
    CardPattern.circuit => 'Микросхема',
    CardPattern.hearts => 'Сердечки',
    CardPattern.paws => 'Следы лап',
    CardPattern.notes => 'Ноты',
    CardPattern.clouds => 'Облака',
    CardPattern.ripples => 'Рябь',
    CardPattern.forest => 'Еловый лес',
    CardPattern.sailboat => 'Парусник',
    CardPattern.balloon => 'Воздушный шар',
    CardPattern.compass => 'Компас',
    CardPattern.planet => 'Планета',
  };
}

class FacePattern extends CustomPainter {
  const FacePattern(
    this.pattern,
    this.ink, {
    this.sample = false,
    this.finish = CardFinish.plain,
    this.tilt = 0,
  });

  FacePattern.design(
    CardDesign design,
    this.ink, {
    this.sample = false,
    double tilt = 0,
  }) : pattern = design.pattern,
       finish = design.finish,
       tilt = design.finish == CardFinish.plain ? 0 : tilt;

  final CardFinish finish;
  final double tilt;

  final CardPattern pattern;
  final Color ink;
  final bool sample;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    finish.paintSurface(canvas, size, ink, tilt);
    if (finish == CardFinish.embossed || finish == CardFinish.matte) {
      final embossed = finish == CardFinish.embossed;
      canvas.save();
      canvas.translate(0, embossed ? 1.25 : .85);
      _draw(canvas, size, Colors.white, embossed ? .46 : .24);
      canvas.restore();
      _draw(canvas, size, Colors.black, embossed ? .34 : .18);
    } else {
      _draw(canvas, size, ink, sample ? .55 : .16);
    }
  }

  void _draw(Canvas canvas, Size size, Color tone, double opacity) {
    final foil = finish == CardFinish.holographic;
    final foilShift = tilt * .4;
    final w = size.width;
    final h = size.height;
    final paint = Paint()
      ..color = tone.withValues(alpha: foil ? .82 : opacity)
      ..shader = foil
          ? foilGradient(foilShift).createShader(Offset.zero & size)
          : null
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    final step = sample ? 5.0 : 10.0;
    // Illustrations use the swatch's 40 × 32 coordinates. On a card the
    // artwork occupies the right side, with extra height for repeating tiles.
    final width = sample ? w : w * .42;
    final scale = width / 40;
    final height = h / scale;
    final bounds = Rect.fromLTWH(0, (32 - height) / 3, 40, height);
    final Path art;
    switch (pattern) {
      case CardPattern.waves:
        for (
          double offset = sample ? -w * .56 : 0;
          offset < w * .42;
          offset += step
        ) {
          canvas.drawPath(
            Path()
              ..moveTo(w * .68 + offset, 0)
              ..cubicTo(
                w * .58 + offset,
                h * .35,
                w * 1.03 + offset,
                h * .35,
                w * .88 + offset,
                h,
              ),
            paint,
          );
        }
        return;
      case CardPattern.rings:
        final center = Offset(w * .99, h * .44);
        for (double r = step; r < w * (sample ? .95 : .35); r += step) {
          canvas.drawCircle(center, r, paint);
        }
        return;
      case CardPattern.stripes:
        for (double x = sample ? -h * .6 : w * .64; x < w; x += step) {
          canvas.drawLine(Offset(x, h), Offset(x + h * .6, 0), paint);
        }
        return;
      case CardPattern.dots:
        paint.style = PaintingStyle.fill;
        for (double x = w - step; x > w * (sample ? 0 : .64); x -= step * 1.4) {
          for (double y = step; y < h; y += step * 1.4) {
            canvas.drawCircle(Offset(x, y), sample ? 1.2 : 1.8, paint);
          }
        }
        return;
      case CardPattern.none:
        return;
      case CardPattern.sparkles:
        paint.style = PaintingStyle.fill;
        final star = Path()
          ..moveTo(0, -4.5)
          ..quadraticBezierTo(.6, -.6, 4, 0)
          ..quadraticBezierTo(.6, .6, 0, 4.5)
          ..quadraticBezierTo(-.6, .6, -4, 0)
          ..quadraticBezierTo(-.6, -.6, 0, -4.5)
          ..addOval(const Rect.fromLTWH(6, -3, 2, 2));
        art = _repeat(star, 14, 10, bounds);
      case CardPattern.honeycomb:
        // Each hexagon contributes the upper two edges and its left side.
        final side = 10 / math.sqrt(3);
        final hex = Path()
          ..moveTo(-5, side / 2)
          ..lineTo(-5, -side / 2)
          ..lineTo(0, -side)
          ..lineTo(5, -side / 2);
        art = _repeat(hex, 10, side * 1.5, bounds);
      case CardPattern.flowers:
        final flower = Path()
          ..addOval(const Rect.fromLTWH(-1, -1, 2, 2))
          ..moveTo(0, 2.6);
        const petal = 2 * math.pi / 5;
        for (var i = 0; i < 5; i++) {
          final tip = Offset.fromDirection(math.pi / 2 + petal * (i + .5), 7.8);
          final end = Offset.fromDirection(math.pi / 2 + petal * (i + 1), 2.6);
          flower.quadraticBezierTo(tip.dx, tip.dy, end.dx, end.dy);
        }
        art = _repeat(flower, 15, 12, bounds);
      case CardPattern.mountains:
        art = Path()
          ..addOval(const Rect.fromLTWH(9, 4, 6, 6))
          ..moveTo(0, 26)
          ..lineTo(12, 14)
          ..lineTo(17.14, 19.14)
          ..moveTo(9, 30)
          ..lineTo(27, 6)
          ..lineTo(41, 24)
          ..moveTo(21, 14)
          ..lineTo(25, 13)
          ..lineTo(28, 16)
          ..lineTo(31, 13)
          ..lineTo(34, 15)
          ..moveTo(23, 30)
          ..lineTo(33, 20)
          ..lineTo(41, 28);
      case CardPattern.orbits:
        art = Path()..addOval(const Rect.fromLTWH(18, 14, 4, 4));
        for (final angle in [0.0, math.pi / 3, -math.pi / 3]) {
          final rotation = Matrix4.identity()
            ..translateByDouble(20, 16, 0, 1)
            ..rotateZ(angle);
          art.addPath(
            Path()..addOval(const Rect.fromLTWH(-17, -6, 34, 12)),
            Offset.zero,
            matrix4: rotation.storage,
          );
        }
      case CardPattern.diamonds:
        final chevron = Path()
          ..moveTo(-6, 0)
          ..lineTo(0, -6)
          ..lineTo(6, 0)
          ..addOval(const Rect.fromLTWH(-1, -1, 2, 2));
        art = _repeat(chevron, 12, 6, bounds);
      case CardPattern.zigzag:
        art = Path();
        for (double y = bounds.top; y < bounds.bottom + 5; y += 7) {
          art.moveTo(0, y);
          for (double x = 0; x < 40; x += 14) {
            art
              ..lineTo(x + 7, y - 4.5)
              ..lineTo(x + 14, y);
          }
        }
      case CardPattern.checkers:
        paint.style = PaintingStyle.fill;
        final square = Path()..addRect(const Rect.fromLTWH(0, 0, 6, 6));
        art = _repeat(square, 12, 6, bounds);
      case CardPattern.arches:
        final arch = Path();
        for (final r in [3.0, 6.0]) {
          arch.addArc(
            Rect.fromCircle(center: Offset.zero, radius: r),
            math.pi,
            math.pi,
          );
        }
        art = _repeat(arch, 12, 6, bounds);
      case CardPattern.rays:
        art = Path();
        for (int i = 0; i <= 16; i++) {
          final direction = Offset.fromDirection(math.pi + math.pi * i / 32);
          art.addPolygon([
            bounds.bottomRight + direction * 4,
            bounds.bottomRight + direction * (height + 40),
          ], false);
        }
      case CardPattern.leaves:
        final leaf = Path()
          ..moveTo(-3.5, 3.5)
          ..quadraticBezierTo(-4, -4, 3.5, -3.5)
          ..quadraticBezierTo(4, 4, -3.5, 3.5)
          ..lineTo(.5, -.5);
        art = _repeat(leaf, 12, 9, bounds);
      case CardPattern.confetti:
        final pieces = Path()
          ..moveTo(1, 4)
          ..lineTo(3, 1)
          ..moveTo(10, 3)
          ..lineTo(14, 4)
          ..moveTo(7, 9)
          ..lineTo(8, 12)
          ..moveTo(15, 11)
          ..lineTo(18, 9)
          ..addOval(const Rect.fromLTWH(5, 4, 2, 2))
          ..addOval(const Rect.fromLTWH(0, 10, 1.5, 1.5));
        art = _repeat(pieces, 20, 15, bounds);
      case CardPattern.equalizer:
        paint.style = PaintingStyle.fill;
        art = Path();
        const bars = [5.0, 12.0, 8.0, 22.0, 14.0, 28.0, 18.0, 8.0, 16.0, 6.0];
        for (final (i, length) in bars.indexed) {
          art.addRRect(
            RRect.fromRectAndRadius(
              Rect.fromLTWH(i * 4 + 1, 16 - length / 2, 2, length),
              const Radius.circular(1),
            ),
          );
        }
      case CardPattern.skyline:
        art = Path()
          ..moveTo(21, 1)
          ..lineTo(21, 5);
        const roofs = [18.0, 11.0, 5.0, 15.0, 9.0];
        for (final (i, y) in roofs.indexed) {
          final x = i * 8.0 + 1;
          art
            ..moveTo(x, 29)
            ..lineTo(x, y)
            ..lineTo(x + 6, y)
            ..lineTo(x + 6, 29);
          for (double row = y + 3; row < 27; row += 4) {
            art
              ..moveTo(x + 2, row)
              ..lineTo(x + 4, row);
          }
        }
        art
          ..moveTo(0, 29)
          ..lineTo(40, 29);
      case CardPattern.sunset:
        art = Path()
          ..addArc(const Rect.fromLTWH(11, 6, 18, 18), math.pi, math.pi)
          ..moveTo(0, 15)
          ..lineTo(40, 15)
          ..moveTo(6, 19)
          ..lineTo(24, 19)
          ..moveTo(28, 19)
          ..lineTo(36, 19)
          ..moveTo(13, 23)
          ..lineTo(31, 23)
          ..moveTo(16, 27)
          ..lineTo(23, 27);
      case CardPattern.cubes:
        final cube = Path()
          ..moveTo(0, -5)
          ..lineTo(4.5, -2.5)
          ..lineTo(4.5, 2.5)
          ..lineTo(0, 5)
          ..lineTo(-4.5, 2.5)
          ..lineTo(-4.5, -2.5)
          ..close()
          ..moveTo(-4.5, -2.5)
          ..lineTo(0, 0)
          ..lineTo(4.5, -2.5)
          ..moveTo(0, 0)
          ..lineTo(0, 5);
        art = _repeat(cube, 13, 11, bounds);
      case CardPattern.weave:
        final strands = Path();
        for (final offset in [-2.5, 0.0, 2.5]) {
          strands
            ..moveTo(-3, offset)
            ..lineTo(3, offset)
            ..moveTo(8 + offset, -3)
            ..lineTo(8 + offset, 3);
        }
        art = _repeat(strands, 16, 8, bounds);
      case CardPattern.pinwheels:
        paint.style = PaintingStyle.fill;
        final blade = Path()
          ..moveTo(0, 0)
          ..lineTo(-5, -5)
          ..lineTo(0, -5)
          ..close();
        art = _repeat(_fourTurns(blade), 13, 12, bounds);
      case CardPattern.maze:
        art = Path()..moveTo(20, 16);
        for (double length = 3; length <= 39; length += 6) {
          art
            ..relativeLineTo(length, 0)
            ..relativeLineTo(0, length)
            ..relativeLineTo(-length - 3, 0)
            ..relativeLineTo(0, -length - 3);
        }
      case CardPattern.circuit:
        art = _circuit(bounds);
      case CardPattern.hearts:
        final heart = Path()
          ..moveTo(0, 3.8)
          ..cubicTo(-8, -1.5, -3, -6.5, 0, -2.3)
          ..cubicTo(3, -6.5, 8, -1.5, 0, 3.8)
          ..close();
        art = _repeat(heart, 13, 10.5, bounds);
      case CardPattern.paws:
        paint.style = PaintingStyle.fill;
        final paw = Path()
          ..moveTo(0, 3)
          ..cubicTo(-6, 5.5, -2.8, -.6, 0, -.6)
          ..cubicTo(2.8, -.6, 6, 5.5, 0, 3)
          ..addOval(const Rect.fromLTWH(-5, -2.4, 2, 2.8))
          ..addOval(const Rect.fromLTWH(-2.6, -4.5, 2.2, 3))
          ..addOval(const Rect.fromLTWH(.4, -4.5, 2.2, 3))
          ..addOval(const Rect.fromLTWH(3, -2.4, 2, 2.8));
        art = _repeat(paw, 14, 11, bounds);
      case CardPattern.notes:
        paint.style = PaintingStyle.fill;
        final notes = Path()
          ..moveTo(-2, 3)
          ..lineTo(-2, -3.5)
          ..lineTo(5, -5)
          ..lineTo(5, 1.5)
          ..lineTo(3.8, 1.5)
          ..lineTo(3.8, -2.5)
          ..lineTo(-.8, -1.5)
          ..lineTo(-.8, 3)
          ..close()
          ..addOval(const Rect.fromLTWH(-5, 1.5, 4.2, 3.2))
          ..addOval(const Rect.fromLTWH(.8, 0, 4.2, 3.2));
        art = _repeat(notes, 14, 12, bounds);
      case CardPattern.clouds:
        final cloud = Path()
          ..moveTo(-4, 2)
          ..cubicTo(-8, 2, -7, -3, -3.5, -2.5)
          ..cubicTo(-2, -7, 4, -6, 4, -2)
          ..cubicTo(7, -2.5, 8, 2, 5, 2)
          ..close()
          ..moveTo(-6, 5)
          ..lineTo(0, 5);
        art = _repeat(cloud, 19, 12, bounds);
      case CardPattern.ripples:
        final wave = Path()..moveTo(0, 0);
        for (double x = 0; x < 32; x += 16) {
          wave
            ..cubicTo(x + 3, -2.5, x + 5, -2.5, x + 8, 0)
            ..cubicTo(x + 11, 2.5, x + 13, 2.5, x + 16, 0);
        }
        art = _repeat(wave, 32, 5.5, bounds);
      case CardPattern.forest:
        art = _forest();
      case CardPattern.sailboat:
        art = _sailboat();
      case CardPattern.balloon:
        art = _balloon();
      case CardPattern.compass:
        art = _compass();
      case CardPattern.planet:
        art = _planet();
    }

    canvas.save();
    canvas.translate(w - width, 0);
    canvas.clipRect(Rect.fromLTWH(0, 0, width, h));
    canvas.scale(scale);
    canvas.translate(0, -bounds.top);
    paint
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round
      ..strokeWidth = sample ? 1.1 : (1.6 / scale).clamp(.45, 1.1);
    if (foil) {
      paint.color = tone.withValues(
        alpha: paint.style == PaintingStyle.fill ? .32 : .76,
      );
      // Fade the foil into the printed area instead of revealing the
      // straight clipping edge of the artwork beside the contact details.
      paint.shader = LinearGradient(
        begin: Alignment(-1, -.28 - foilShift),
        end: Alignment(1, .38 - foilShift),
        colors: const [
          Color(0x00FFAA8A),
          Color(0x75FFB88A),
          Color(0xFFFFDE97),
          Color(0xFF91F8DF),
          Color(0xFF84C8FF),
          Color(0xFFE0A3FF),
          Color(0xFFFF85BC),
        ],
      ).createShader(bounds);
    } else if (!sample) {
      final alpha = finish == CardFinish.plain
          ? (paint.style == PaintingStyle.fill ? .15 : .20)
          : opacity;
      paint.color = tone;
      paint.shader = LinearGradient(
        colors: [
          tone.withValues(alpha: 0),
          tone.withValues(alpha: alpha),
        ],
      ).createShader(const Rect.fromLTWH(0, 0, 23, 1));
    }
    canvas.drawPath(art, paint);
    canvas.restore();
  }

  // Stagger every other row, including a margin for partially visible tiles.
  Path _repeat(Path tile, double dx, double dy, Rect bounds) {
    final path = Path();
    final firstRow = (bounds.top / dy).floor() - 1;
    final lastRow = (bounds.bottom / dy).ceil();
    for (int row = firstRow; row <= lastRow; row++) {
      for (double x = row.isOdd ? -dx / 2 : 0; x < bounds.right + dx; x += dx) {
        path.addPath(tile, Offset(x, row * dy));
      }
    }
    return path;
  }

  Path _fourTurns(Path arm) {
    final path = Path();
    for (var i = 0; i < 4; i++) {
      final turn = Matrix4.rotationZ(i * math.pi / 2);
      path.addPath(arm, Offset.zero, matrix4: turn.storage);
    }
    return path;
  }

  Path _circuit(Rect bounds) => Path()
    ..moveTo(0, 6)
    ..lineTo(11, 6)
    ..lineTo(16, 11)
    ..lineTo(24, 11)
    ..addOval(const Rect.fromLTWH(24, 9.5, 3, 3))
    ..moveTo(0, 16)
    ..lineTo(9, 16)
    ..addOval(const Rect.fromLTWH(9, 14.5, 3, 3))
    ..moveTo(0, 26)
    ..lineTo(9, 26)
    ..lineTo(19, 16)
    ..lineTo(27, 16)
    ..lineTo(37, 6)
    ..lineTo(40, 6)
    ..moveTo(22, bounds.top)
    ..lineTo(22, 3)
    ..lineTo(25, 6)
    ..addOval(const Rect.fromLTWH(24.5, 5.5, 3, 3))
    ..moveTo(40, 16)
    ..lineTo(36, 16)
    ..lineTo(30, 22)
    ..lineTo(24, 22)
    ..addOval(const Rect.fromLTWH(21, 20.5, 3, 3))
    ..moveTo(40, 27)
    ..lineTo(28, 27)
    ..lineTo(23, 32)
    ..lineTo(23, bounds.bottom)
    ..moveTo(14, bounds.bottom)
    ..lineTo(14, 29)
    ..addOval(const Rect.fromLTWH(12.5, 26, 3, 3));

  Path _forest() {
    final trees = Path()
      ..moveTo(1, 28)
      ..quadraticBezierTo(18, 24, 39, 28);
    for (final (x, y, width, base, ground) in const [
      (7.0, 11.0, 5.0, 24.0, 27.0),
      (20.0, 3.0, 7.0, 22.0, 26.0),
      (33.0, 8.0, 5.0, 24.0, 27.0),
    ]) {
      final mid = (y + base) / 2;
      for (final side in [width, -width]) {
        trees
          ..moveTo(x, y)
          ..lineTo(x + side * .75, mid)
          ..lineTo(x + side * .4, mid)
          ..lineTo(x + side, base)
          ..lineTo(x, base);
      }
      trees.lineTo(x, ground);
    }
    return trees;
  }

  Path _sailboat() => Path()
    ..moveTo(21, 21)
    ..lineTo(21, 3)
    ..lineTo(27, 5)
    ..lineTo(21, 7)
    ..moveTo(18, 7)
    ..lineTo(18, 18)
    ..lineTo(8, 18)
    ..close()
    ..moveTo(24, 9)
    ..quadraticBezierTo(30, 12, 32, 18)
    ..lineTo(24, 18)
    ..close()
    ..moveTo(6, 21)
    ..lineTo(35, 21)
    ..lineTo(30, 26)
    ..lineTo(11, 26)
    ..close()
    ..moveTo(1, 26)
    ..lineTo(39, 26)
    ..moveTo(15, 29)
    ..lineTo(25, 29);

  Path _balloon() {
    final balloon = Path()
      ..moveTo(-3.5, 22)
      ..lineTo(-2.5, 29)
      ..lineTo(2.5, 29)
      ..lineTo(3.5, 22)
      ..close()
      ..moveTo(-3, 25.5)
      ..lineTo(3, 25.5);
    for (final side in [-1.0, 1.0]) {
      balloon
        ..moveTo(0, 2)
        ..cubicTo(9 * side, 2, 14 * side, 12, 3.5 * side, 22)
        ..moveTo(0, 2)
        ..cubicTo(4 * side, 4, 5 * side, 12, side, 22);
    }
    return balloon.shift(const Offset(20, 0))
      ..moveTo(2, 15)
      ..lineTo(7, 15)
      ..moveTo(5, 18)
      ..lineTo(10, 18)
      ..moveTo(32, 8)
      ..lineTo(37, 8)
      ..moveTo(34, 11)
      ..lineTo(40, 11);
  }

  Path _compass() {
    final point = Path()
      ..moveTo(-3, -3)
      ..lineTo(0, -14)
      ..lineTo(3, -3)
      ..moveTo(0, -14)
      ..lineTo(0, 0)
      ..moveTo(6, -6)
      ..lineTo(8, -8);
    return _fourTurns(point).shift(const Offset(20, 16))
      ..addOval(const Rect.fromLTWH(8.5, 4.5, 23, 23));
  }

  Path _planet() {
    final saturn = Path()
      ..addOval(const Rect.fromLTWH(-10, -10, 20, 20))
      ..addArc(
        const Rect.fromLTWH(-18, -4.5, 36, 9),
        -math.pi / 3,
        5 * math.pi / 3,
      )
      ..moveTo(-8, -6)
      ..quadraticBezierTo(-2, -3, 5, -5);
    final tilt = Matrix4.identity()
      ..translateByDouble(20, 16, 0, 1)
      ..rotateZ(-.4);
    return Path()
      ..addPath(saturn, Offset.zero, matrix4: tilt.storage)
      ..moveTo(6, 5)
      ..lineTo(6, 10)
      ..moveTo(3.5, 7.5)
      ..lineTo(8.5, 7.5)
      ..moveTo(34, 22)
      ..lineTo(34, 27)
      ..moveTo(31.5, 24.5)
      ..lineTo(36.5, 24.5);
  }

  @override
  bool shouldRepaint(FacePattern oldDelegate) =>
      ink != oldDelegate.ink ||
      pattern != oldDelegate.pattern ||
      finish != oldDelegate.finish ||
      tilt != oldDelegate.tilt ||
      sample != oldDelegate.sample;
}
