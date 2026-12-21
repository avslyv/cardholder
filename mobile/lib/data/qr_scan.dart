import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show compute;
import 'package:zxing_lib/common.dart' show HybridBinarizer;
import 'package:zxing_lib/qrcode.dart' show QRCodeReader;
import 'package:zxing_lib/zxing.dart';

import 'cardholder_api.dart';
import 'vcard.dart';

/// Accept a single vCard. Keep incomplete fields editable in the usual form.
CardFields? contactFromQr(String raw) {
  final text = raw.trim();
  final lines = const LineSplitter().convert(text.toUpperCase());
  if (lines.length < 3 ||
      lines.first != 'BEGIN:VCARD' ||
      lines.last != 'END:VCARD' ||
      lines.indexOf('BEGIN:VCARD', 1) != -1 ||
      lines.indexOf('END:VCARD') != lines.length - 1) {
    return null;
  }
  try {
    final contacts = VCard.decode(utf8.encode(text));
    return contacts.length == 1 ? contacts.single : null;
  } on FormatException {
    return null;
  } on ArgumentError {
    // Invalid quoted-printable data in an external vCard.
    return null;
  }
}

Future<String?> readQrImage(ui.Image image) async {
  final bytes = await image.toByteData();
  if (bytes == null) return null;
  return compute(readQrPixels, (
    width: image.width,
    height: image.height,
    pixels: Int32List.sublistView(bytes),
  ));
}

/// Both Flutter and the browser canvas provide RGBA pixels. RGBLuminanceSource
/// gives red and blue equal weights, so no channel swap is needed.
String? readQrPixels(({int width, int height, Int32List pixels}) frame) {
  final source = RGBLuminanceSource(frame.width, frame.height, frame.pixels);
  try {
    final reader = QRCodeReader();
    final bitmap = BinaryBitmap(HybridBinarizer(source));
    return reader
        .decode(
          bitmap,
          const DecodeHint(tryHarder: true, characterSet: 'UTF-8'),
        )
        .text;
  } on ReaderException {
    return null;
  } on FormatException {
    return null;
  } on ArgumentError {
    return null;
  } on UnsupportedError {
    return null;
  }
}
