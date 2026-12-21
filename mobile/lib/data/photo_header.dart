import 'dart:typed_data';

import 'package:image/image.dart' as img;

import 'cardholder_api.dart';

/// Check the actual file before allocating pixels. Flutter Web doesn't expose
/// the dimensions of an encoded ImageDescriptor.
class PhotoHeader {
  PhotoHeader(this.width, this.height, {this.systemFormat}) {
    if (width <= 0 || height <= 0) throw unreadable;
    if (width > 8192 || height > 8192 || width * height > 24000000) {
      throw const ApiFailure(
        'Выберите фото до 24 Мп с каждой стороной до 8192 пикселей.',
      );
    }
  }

  final int width;
  final int height;
  final String? systemFormat;
  int? get targetWidth => width >= height && width > 1600 ? 1600 : null;
  int? get targetHeight => height > width && height > 1600 ? 1600 : null;

  static const unreadable = ApiFailure(
    'Не удалось прочитать фото. Попробуйте пересохранить его в JPG или PNG.',
  );
  static const animated = ApiFailure('Выберите фото без анимации.');
  static const _unsupported = ApiFailure(
    'Формат не поддерживается. Выберите JPG, PNG, WebP, BMP или GIF без анимации.',
  );

  static PhotoHeader read(Uint8List bytes) {
    final data = ByteData.sublistView(bytes);
    if (bytes.length >= 2 && data.getUint16(0) == 0xffd8) {
      return _jpeg(data);
    }
    if (bytes.length >= 12 && data.getUint32(4) == 0x66747970) {
      // ftyp
      return _heif(data, String.fromCharCodes(bytes, 8, 12));
    }
    for (final decoder in [
      img.PngDecoder(),
      img.WebPDecoder(),
      img.GifDecoder(),
      img.BmpDecoder(),
    ]) {
      if (!decoder.isValidFile(bytes)) continue;
      final info = decoder.startDecode(bytes);
      if (info == null) throw unreadable;
      if (info.numFrames > 1) throw animated;
      return PhotoHeader(info.width, info.height);
    }
    throw _unsupported;
  }

  // Stop at the first start-of-frame segment. Walking past SOS as if
  // compressed scans were length-prefixed breaks JPEGs with restart markers.
  static PhotoHeader _jpeg(ByteData data) {
    var offset = 2;
    final end = data.lengthInBytes;
    while (offset < end && data.getUint8(offset) == 0xff) {
      while (offset < end && data.getUint8(offset) == 0xff) {
        offset++;
      }
      if (offset + 3 > end) break;
      final marker = data.getUint8(offset++);
      if (marker == 0xda || marker == 0xd9) break;
      final length = data.getUint16(offset);
      if (length < 2 || offset + length > end) break;
      if (marker >= 0xc0 && marker <= 0xc3) {
        if (length < 8) break;
        return PhotoHeader(
          data.getUint16(offset + 5),
          data.getUint16(offset + 3),
        );
      }
      offset += length;
    }
    throw unreadable;
  }

  // AVIF and HEIC share a container. Check every declared image extent,
  // including the full image when the file also contains tiles or previews.
  static PhotoHeader _heif(ByteData data, String brand) {
    final format = switch (brand) {
      'avif' => 'AVIF',
      'heic' || 'heix' || 'mif1' => 'HEIC/HEIF',
      'avis' || 'hevc' || 'hevx' || 'msf1' => throw animated,
      _ => throw _unsupported,
    };
    PhotoHeader? largest;
    const path = ['meta', 'iprp', 'ipco', 'ispe'];
    void visit(int start, int end, int depth) {
      for (var pos = start; pos + 8 <= end;) {
        var size = data.getUint32(pos);
        var payload = pos + 8;
        if (size == 0) size = end - pos;
        if (size == 1) {
          // A 64-bit box length is common for HEIC media data. Our files are
          // limited to 10 MiB, so the high word must be zero.
          if (pos + 16 > end || data.getUint32(pos + 8) != 0) throw unreadable;
          size = data.getUint32(pos + 12);
          payload += 8;
        }
        final next = pos + size;
        if (next < payload || next > end) throw unreadable;
        final type = String.fromCharCodes(
          Uint8List.sublistView(data, pos + 4, pos + 8),
        );
        if (depth == 0 && type == 'moov') throw animated;
        if (type == path[depth]) {
          if (type == 'ispe') {
            if (payload + 12 > next) throw unreadable;
            final item = PhotoHeader(
              data.getUint32(payload + 4),
              data.getUint32(payload + 8),
              systemFormat: format,
            );
            final current = largest;
            if (current == null ||
                item.width * item.height > current.width * current.height) {
              largest = item;
            }
          } else {
            visit(type == 'meta' ? payload + 4 : payload, next, depth + 1);
          }
        }
        pos = next;
      }
    }

    visit(0, data.lengthInBytes, 0);
    return largest ?? (throw unreadable);
  }
}
