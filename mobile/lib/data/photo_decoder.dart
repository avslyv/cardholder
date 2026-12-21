import 'dart:typed_data';
import 'dart:ui' as ui;

import 'photo_header.dart';

Future<ui.Image> decodePhoto(Uint8List bytes, PhotoHeader header) async {
  final codec = await ui.instantiateImageCodec(
    bytes,
    targetWidth: header.targetWidth,
    targetHeight: header.targetHeight,
    allowUpscaling: false,
  );
  try {
    if (codec.frameCount != 1) throw PhotoHeader.animated;
    return (await codec.getNextFrame()).image;
  } finally {
    codec.dispose();
  }
}
