import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

// Record each translucent tile once. The seed and origin stay fixed as a
// card moves, so the grain follows the material instead of flickering.
abstract final class SurfaceGrain {
  static final matte = _tile((canvas, random) {
    for (final color in const [Color(0x0FFFFFFF), Color(0x11000000)]) {
      canvas.drawPoints(
        ui.PointMode.points,
        [
          for (int i = 0; i < 2500; i++)
            Offset(random.nextDouble() * 64, random.nextDouble() * 64),
        ],
        Paint()
          ..color = color
          ..strokeWidth = .55,
      );
    }
  });

  static final brushed = _tile((canvas, random) {
    for (int i = 0; i < 256; i++) {
      final x = random.nextDouble() * 64;
      final y = random.nextDouble() * 64;
      final length = 4 + random.nextDouble() * 50;
      final paint = Paint()
        ..color = (i.isEven ? Colors.white : Colors.black).withValues(
          alpha: random.nextDouble() * .078,
        )
        ..strokeWidth = .38;
      canvas.drawLine(Offset(x, y), Offset(x + length, y), paint);
      if (x + length > 64) {
        canvas.drawLine(Offset(x - 64, y), Offset(x + length - 64, y), paint);
      }
    }
  });

  static final leather = _tile((canvas, random) {
    // Uneven, interlocking creases with a grazing highlight on one side.
    Offset vertex(int i, int j) => Offset(
      i * 4 + (j.isEven ? 0 : 2) + random.nextDouble() * 2,
      j * 3 + random.nextDouble() * 2,
    );
    final lines = Path();
    var above = [for (int i = -2; i < 18; i++) vertex(i, -1)];
    for (int j = 0; j < 23; j++) {
      final row = [for (int i = -2; i < 18; i++) vertex(i, j)];
      for (int i = 1; i < row.length; i++) {
        final p = row[i];
        final q = row[i - 1];
        lines
          ..moveTo(q.dx, q.dy)
          ..quadraticBezierTo(
            p.dx - 2,
            q.dy + random.nextDouble() - .5,
            p.dx,
            p.dy,
          )
          ..lineTo(above[i].dx, above[i].dy);
      }
      above = row;
    }
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = .48;
    canvas.drawPath(
      lines.shift(const Offset(.3, .45)),
      pen..color = const Color(0x22FFFFFF),
    );
    canvas.drawPath(lines, pen..color = const Color(0x77000000));
    canvas.drawPaint(Paint()..shader = matte);
  });

  static ui.ImageShader _tile(void Function(Canvas, math.Random) draw) {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)..scale(3);
    draw(canvas, math.Random(17));
    final picture = recorder.endRecording();
    final tile = picture.toImageSync(192, 192);
    picture.dispose();
    final shader = ui.ImageShader(
      tile,
      TileMode.repeated,
      TileMode.repeated,
      Matrix4.diagonal3Values(1 / 3, 1 / 3, 1).storage,
      filterQuality: FilterQuality.low,
    );
    tile.dispose();
    return shader;
  }
}
