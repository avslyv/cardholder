import 'package:material_ui/material_ui.dart';

import '../../data/cardholder_api.dart';
import 'surface_grain.dart';

extension CardFinishView on CardFinish {
  String get label => switch (this) {
    CardFinish.plain => 'Без покрытия',
    CardFinish.matte => 'Софт-тач',
    CardFinish.holographic => 'Голография',
    CardFinish.embossed => 'Тиснение',
    CardFinish.glass => 'Глянец',
    CardFinish.metal => 'Алюминий',
  };

  void paintSurface(Canvas canvas, Size size, Color ink, double tilt) {
    if (this == CardFinish.plain) return;
    final rect = Offset.zero & size;
    final dark = ink == Colors.white;
    final paint = Paint();
    void coat(Gradient gradient) {
      canvas.drawRect(rect, paint..shader = gradient.createShader(rect));
    }

    // Limit the travel of the reflection, but keep the full gesture for
    // fading in and out so neither face flashes at the handoff.
    final drift = tilt * .4;
    final center = .71 - drift * .17;
    final x = .22 + .68 * (tilt.sign - 2 * tilt);
    // Keep the brightest part on the artwork, away from white lettering.
    final brightness = dark ? .55 + .45 * (x / .65).clamp(0.0, 1.0) : 1.0;
    final fade = 4 * tilt.abs() * (1 - tilt.abs());
    final strength = .4 * fade * brightness;
    void reflect(Gradient gradient) {
      canvas.drawRect(
        rect,
        Paint()
          ..color = Colors.white.withValues(alpha: strength)
          ..shader = gradient.createShader(rect),
      );
    }

    switch (this) {
      case CardFinish.plain:
        return;
      case CardFinish.matte:
        coat(
          const RadialGradient(
            center: Alignment(-.7, -1),
            radius: 1.65,
            colors: [Color(0x20FFFFFF), Color(0x00FFFFFF), Color(0x1A000000)],
          ),
        );
        if (strength > 0) {
          reflect(
            RadialGradient(
              center: Alignment(x * .75, -.64 + drift * .4),
              radius: .96,
              colors: [
                Color(dark ? 0x37FFFFFF : 0x55FFFFFF),
                const Color(0x00FFFFFF),
              ],
            ),
          );
        }
        canvas.drawRect(rect, paint..shader = SurfaceGrain.matte);
      case CardFinish.holographic:
        coat(
          LinearGradient(
            begin: Alignment(-1 - drift * .34, -.65),
            end: Alignment(1 - drift * .34, .65),
            stops: const [0, .44, .61, .71, .83, .96, 1],
            colors: const [
              Color(0x00000000),
              Color(0x00FFBA47),
              Color(0x1FFFB459),
              Color(0x2F80F4E4),
              Color(0x389A94FF),
              Color(0x34FF77C4),
              Color(0x04FF77C4),
            ],
          ),
        );
        coat(
          RadialGradient(
            center: Alignment(.6 - drift * .35, -.34 + drift * .45),
            radius: .27,
            colors: const [Color(0x42FFFFFF), Color(0x00FFFFFF)],
          ),
        );
        if (strength > 0) {
          reflect(
            LinearGradient(
              begin: Alignment(x - .72, -.55 - drift * .3),
              end: Alignment(x + .72, .55 + drift * .3),
              stops: const [0, .22, .39, .48, .57, .74, 1],
              colors: const [
                Color(0x00FF659E),
                Color(0x61FF659E),
                Color(0x67FFCA65),
                Color(0x5EFFFFDC),
                Color(0x752EFADB),
                Color(0x64947BFF),
                Color(0x00FF75EB),
              ],
            ),
          );
        }
      case CardFinish.embossed:
        final lines = Path();
        for (double x = -size.height; x < size.width; x += 4) {
          lines
            ..moveTo(x, size.height)
            ..lineTo(x + size.height, 0);
        }
        paint
          ..style = PaintingStyle.stroke
          ..strokeWidth = .55;
        canvas.drawPath(lines, paint..color = const Color(0x19000000));
        // Catch the light only on the raised edge of each rib.
        const edge = Color(0x13FFFFFF);
        paint.color = edge;
        if (strength > 0) {
          paint
            ..color = Colors.white
            ..shader = LinearGradient(
              begin: Alignment(x - .58, .25),
              end: Alignment(x + .58, -.25),
              colors: [
                edge,
                Colors.white.withValues(alpha: edge.a + .55 * strength),
                edge,
              ],
            ).createShader(rect);
        }
        canvas.drawPath(lines.shift(const Offset(.6, .35)), paint);
      case CardFinish.glass:
        coat(
          LinearGradient(
            begin: const Alignment(-1, -.8),
            end: const Alignment(1, .8),
            stops: [0, center - .24, center - .04, center, center + .005, 1],
            colors: const [
              Color(0x1FFFFFFF),
              Color(0x00FFFFFF),
              Color(0x12FFFFFF),
              Color(0x45FFFFFF),
              Color(0x03FFFFFF),
              Color(0x26000000),
            ],
          ),
        );
        if (strength > 0) {
          reflect(
            LinearGradient(
              begin: Alignment(x - .42, -.35),
              end: Alignment(x + .42, .35),
              stops: const [0, .34, .48, .50, .54, .67, .69, .73, 1],
              colors: [
                const Color(0x00FFFFFF),
                const Color(0x0CFFFFFF),
                Color(dark ? 0x3DFFFFFF : 0x7AFFFFFF),
                Color(dark ? 0x55FFFFFF : 0xB0FFFFFF),
                const Color(0x05FFFFFF),
                const Color(0x0AFFFFFF),
                Color(dark ? 0x24FFFFFF : 0x50FFFFFF),
                const Color(0x08FFFFFF),
                const Color(0x00FFFFFF),
              ],
            ),
          );
        }
        coat(
          const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            stops: [0, .018, .10, .45, .96, 1],
            colors: [
              Color(0xAEFFFFFF),
              Color(0x33FFFFFF),
              Color(0x08FFFFFF),
              Color(0x00FFFFFF),
              Color(0x00000000),
              Color(0x38FFFFFF),
            ],
          ),
        );
      case CardFinish.metal:
        coat(
          LinearGradient(
            begin: const Alignment(-1, -.55),
            end: const Alignment(1, .55),
            stops: [0, .18, center - .29, center, center + .11, 1],
            colors: [
              const Color(0x20000000),
              const Color(0x15FFFFFF),
              const Color(0x28000000),
              Color(dark ? 0x3DFFFFFF : 0x99FFFFFF),
              const Color(0x0FFFFFFF),
              const Color(0x2A000000),
            ],
          ),
        );
        if (strength > 0) {
          reflect(
            LinearGradient(
              begin: Alignment(x - .85, -.16),
              end: Alignment(x + .85, .16),
              stops: const [0, .24, .45, .5, .62, .8, 1],
              colors: [
                const Color(0x00000000),
                const Color(0x46000000),
                const Color(0x26FFFFFF),
                Color(dark ? 0x4AFFFFFF : 0xA6FFFFFF),
                const Color(0x13FFFFFF),
                const Color(0x30000000),
                const Color(0x00000000),
              ],
            ),
          );
        }
        canvas.drawRect(rect, paint..shader = SurfaceGrain.brushed);
    }
  }
}

LinearGradient foilGradient(double tilt) => LinearGradient(
  begin: Alignment(.22 - tilt * .8, -1),
  end: Alignment(.85 - tilt * .8, 1),
  colors: const [
    Color(0xFFFBA7BA),
    Color(0xFFFFCF78),
    Color(0xFFFFFFDD),
    Color(0xFF91F8DF),
    Color(0xFF84C8FF),
    Color(0xFFE0A3FF),
    Color(0xFFFF85BC),
  ],
);
