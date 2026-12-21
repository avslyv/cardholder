import 'dart:js_interop';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'dart:ui_web' as ui_web;

import 'package:web/web.dart' as web;

import 'photo_decoder.dart' as flutter;
import 'photo_header.dart';

Future<ui.Image> decodePhoto(Uint8List bytes, PhotoHeader header) async {
  if (header.systemFormat == null) return flutter.decodePhoto(bytes, header);

  // Let the browser distinguish AVIF from HEIC. Flutter Web treats both
  // containers as image/avif when using the WebCodecs decoder.
  final blob = web.Blob([bytes.toJS].toJS);
  final options = web.ImageBitmapOptions(premultiplyAlpha: 'premultiply');
  if (header.targetWidth case final width?) options.resizeWidth = width;
  if (header.targetHeight case final height?) options.resizeHeight = height;
  final bitmap = await web.window.createImageBitmap(blob, options).toDart;
  return ui_web.createImageFromImageBitmap(bitmap);
}
