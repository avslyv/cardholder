import 'dart:ui_web' as ui_web;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:web/web.dart' as web;

Widget emojiGlyph(String emoji, double size) =>
    Image(image: _EmojiImage(emoji), width: size, height: size);

// CanvasKit cannot use the device's emoji fonts directly. Let the browser
// draw each emoji locally, then share it through Flutter's image cache.
class _EmojiImage extends ImageProvider<String> {
  const _EmojiImage(this.emoji);

  final String emoji;

  @override
  Future<String> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(emoji);

  @override
  ImageStreamCompleter loadImage(String key, ImageDecoderCallback decode) =>
      OneFrameImageStreamCompleter(_draw(key));

  Future<ImageInfo> _draw(String value) async {
    const side = 96;
    final canvas = web.HTMLCanvasElement()
      ..width = side
      ..height = side;
    final context = canvas.getContext('2d')! as web.CanvasRenderingContext2D;
    context.font = '80px "Apple Color Emoji", "Segoe UI Emoji", "Noto Color Emoji", sans-serif';
    final metrics = context.measureText(value);
    context.fillText(
      value,
      (side + metrics.actualBoundingBoxLeft - metrics.actualBoundingBoxRight) /
          2,
      (side +
              metrics.actualBoundingBoxAscent -
              metrics.actualBoundingBoxDescent) /
          2,
    );
    final image = await ui_web.createImageFromTextureSource(
      canvas,
      width: side,
      height: side,
    );
    return ImageInfo(image: image);
  }
}
