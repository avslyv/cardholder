import 'dart:typed_data' show BytesBuilder;
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

import 'cardholder_api.dart';
import 'photo_decoder.dart'
    if (dart.library.js_interop) 'photo_decoder_web.dart';
import 'photo_header.dart';

abstract final class PhotoFile {
  static const maxInput = 10 * 1024 * 1024;
  static const _tooLarge = ApiFailure('Выберите фото размером до 10 МиБ.');

  static Future<ui.Image?> pick() async {
    final file = await FilePicker.pickFile(
      dialogTitle: 'Выбрать фото',
      type: FileType.image,
      darwinOptions: const DarwinOptions(
        assetRepresentationMode: DarwinAssetRepresentationMode.compatible,
      ),
    );
    if (file == null) return null;
    if ((file.lengthSync() ?? 0) > maxInput) throw _tooLarge;
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in file.readAsByteStream()) {
      if (bytes.length + chunk.length > maxInput) throw _tooLarge;
      bytes.add(chunk);
    }
    return decode(bytes.takeBytes());
  }

  static Future<ui.Image> decode(Uint8List bytes) async {
    if (bytes.length > maxInput) throw _tooLarge;
    PhotoHeader? info;
    try {
      info = PhotoHeader.read(bytes);
      return await decodePhoto(bytes, info);
    } on ApiFailure {
      rethrow;
    } catch (_) {
      if (info?.systemFormat case final systemFormat?) {
        throw ApiFailure(
          'Не удалось открыть $systemFormat на этом устройстве. Сохраните фото в JPG или PNG.',
        );
      }
      throw PhotoHeader.unreadable;
    }
  }

  static void draw(
    ui.Canvas canvas,
    ui.Image source,
    ui.Rect crop,
    ui.Rect bounds,
  ) {
    canvas.drawRect(bounds, ui.Paint()..color = const ui.Color(0xffffffff));
    canvas.drawImageRect(
      source,
      crop,
      bounds,
      ui.Paint()..filterQuality = ui.FilterQuality.medium,
    );
  }

  static Future<Uint8List> crop(ui.Image source, ui.Rect crop) async {
    final recorder = ui.PictureRecorder();
    draw(
      ui.Canvas(recorder),
      source,
      crop,
      const ui.Rect.fromLTWH(0, 0, 320, 320),
    );
    final picture = recorder.endRecording();
    ui.Image? output;
    try {
      output = await picture.toImage(320, 320);
      final rgba = await output.toByteData();
      return await compute(_compress, rgba!.buffer.asUint8List());
    } finally {
      picture.dispose();
      output?.dispose();
    }
  }

  static Uint8List _compress(Uint8List rgba) {
    final pixels = img.Image.fromBytes(
      width: 320,
      height: 320,
      numChannels: 4,
      bytes: rgba.buffer,
    );
    for (final quality in [90, 80, 65, 50]) {
      final result = img.encodeJpg(
        pixels,
        quality: quality,
        chroma: img.JpegChroma.yuv420,
      );
      if (result.length <= 65536) return result;
    }
    throw const ApiFailure('Не удалось сжать фото. Выберите другое.');
  }
}
