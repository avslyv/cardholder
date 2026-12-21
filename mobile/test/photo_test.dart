import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:kartholder/data/cardholder_api.dart';
import 'package:kartholder/data/demo_api.dart';
import 'package:kartholder/data/photo_cache.dart';
import 'package:kartholder/data/photo_disk.dart';
import 'package:kartholder/data/photo_file.dart';
import 'package:kartholder/data/photo_header.dart';

class _CountingApi extends DemoApi {
  int downloads = 0;
  @override
  Future<Uint8List> getPhoto(Session session, String id) {
    downloads++;
    return super.getPhoto(session, id);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'bundled demo portraits are valid JPEGs matching their versions',
    () async {
      final api = DemoApi();
      final session = await api.login(DemoApi.email, DemoApi.password);
      final cache = PhotoCache(api, session);
      final collection = await api.loadCards(session);
      expect(collection.personal!.photoVersion, isNotNull);
      for (final card in [collection.personal!, ...collection.cards]) {
        if (card.photoVersion == null) continue;
        final photo = img.decodeJpg(await cache.load(card))!;
        expect([photo.width, photo.height], [320, 320]);
      }
    },
  );

  test('progressive JPEG with restart markers opens for cropping', () async {
    final bytes = await File('test/fixtures/progressive-restart.jpg')
        .readAsBytes();
    final photo = await PhotoFile.decode(bytes);
    addTearDown(photo.dispose);
    expect([photo.width, photo.height], [1024, 768]);
  });

  test(
    'checks full HEIC and AVIF dimensions before platform decoding',
    () async {
      for (final (name, format, width, height) in [
        ('tiled.heic', 'HEIC/HEIF', 2048, 1536),
        ('still.avif', 'AVIF', 360, 256),
      ]) {
        final bytes = await File('test/fixtures/$name').readAsBytes();
        final info = PhotoHeader.read(bytes);
        expect(info.systemFormat, format);
        expect([info.width, info.height], [width, height]);
        expect(
          () => PhotoHeader.read(
            Uint8List.sublistView(bytes, 0, bytes.length - 1),
          ),
          throwsA(PhotoHeader.unreadable),
        );
      }
    },
  );

  test('photo errors distinguish unsupported, damaged, animated and oversized files', () async {
    final animation = img.Image(width: 8, height: 8)..addFrame();
    for (final (data, hint) in [
      (Uint8List(20), 'Формат'),
      (Uint8List.fromList([0xff, 0xd8, 0xff, 0xe1, 0, 0]), 'прочитать'),
      (img.encodeGif(animation), 'анимации'),
      (img.encodeWebP(animation), 'анимации'),
      (img.encodePng(animation), 'анимации'),
      (img.encodeJpg(img.Image(width: 8193, height: 1)), '8192'),
      (Uint8List(PhotoFile.maxInput + 1), '10 МиБ'),
    ]) {
      await expectLater(
        PhotoFile.decode(data),
        throwsA(
          isA<ApiFailure>().having((e) => e.message, 'message', contains(hint)),
        ),
      );
    }
  });

  test('static image formats produce a single 320px JPEG', () async {
    final source = img.Image(width: 48, height: 32);
    for (final bytes in [
      img.encodeJpg(source),
      img.encodePng(source),
      img.encodeWebP(source),
      img.encodeWebP(source, lossless: false),
      img.encodeBmp(source),
      img.encodeGif(source),
    ]) {
      final photo = await PhotoFile.decode(bytes);
      try {
        expect([photo.width, photo.height], [48, 32]);
        final jpeg = await PhotoFile.crop(
          photo,
          const Rect.fromLTWH(8, 0, 32, 32),
        );
        expect(jpeg.length, lessThanOrEqualTo(65536));
        final info = img.decodeJpg(jpeg)!;
        expect([info.width, info.height], [320, 320]);
      } finally {
        photo.dispose();
      }
    }
  });

  test(
    'disk cache evicts least recently read files and removes old versions',
    () async {
      final dir = await Directory.systemTemp.createTemp('photo-eviction');
      addTearDown(() => dir.delete(recursive: true));
      final disk = FilePhotoDisk(() async => dir);
      for (var i = 0; i < 128; i++) {
        await disk.put('$i', Uint8List.fromList([i]));
      }
      expect(await disk.read('0'), [0]);
      await disk.put('128', Uint8List.fromList([128]));
      expect(dir.listSync(), hasLength(128));
      expect(await disk.read('1'), isNull);
      await disk.retain({'0'});
      expect(dir.listSync(), hasLength(1));
      expect(await disk.read('0'), [0]);
    },
  );
  test(
    'a local crop produces one bounded JPEG and rejects invalid input',
    () async {
      final raw = img.Image(width: 800, height: 400);
      img.fillRect(
        raw,
        x1: 400,
        y1: 0,
        x2: 799,
        y2: 399,
        color: img.ColorRgb8(255, 0, 0),
      );
      final source = await PhotoFile.decode(img.encodePng(raw));
      addTearDown(source.dispose);
      final bytes = await PhotoFile.crop(
        source,
        const Rect.fromLTWH(400, 0, 400, 400),
      );
      final jpeg = img.decodeJpg(bytes)!;
      expect([jpeg.width, jpeg.height], [320, 320]);
      expect(jpeg.getPixel(10, 10).r, greaterThan(240));
      expect(bytes.length, lessThanOrEqualTo(65536));
      for (final invalid in [
        Uint8List(20),
        Uint8List(PhotoFile.maxInput + 1),
        img.encodePng(img.Image(width: 8200, height: 1)),
      ]) {
        await expectLater(
          PhotoFile.decode(invalid),
          throwsA(isA<ApiFailure>()),
        );
      }
    },
  );

  test(
    'shared requests, disk hits, version changes, corrupt entries and logout',
    () async {
      final root = await Directory.systemTemp.createTemp('photo-cache');
      addTearDown(() => root.delete(recursive: true));
      final dir = Directory('${root.path}/photos');
      final api = _CountingApi();
      final session = await api.login(DemoApi.email, DemoApi.password);
      final original = (await api.listCards(session)).first;
      final first = await api.setPhoto(
        session,
        original,
        Uint8List.fromList([1, 2, 3]),
      );
      PhotoCache open() =>
          PhotoCache(api, session, disk: FilePhotoDisk(() async => dir));
      final cache = open();
      await cache.retain([first]);
      await Future.wait([cache.load(first), cache.load(first)]);
      expect(api.downloads, 1);
      expect(await open().load(first), [1, 2, 3]);
      expect(api.downloads, 1);
      await (dir.listSync().single as File).writeAsBytes([0]);
      expect(await open().load(first), [1, 2, 3]);
      expect(api.downloads, 2);
      final next = await api.setPhoto(
        session,
        first,
        Uint8List.fromList([4, 5, 6]),
      );
      await cache.retain([next]);
      expect(await cache.load(next), [4, 5, 6]);
      expect(api.downloads, 3);
      expect(dir.listSync(), hasLength(1));
      await cache.clear();
      expect(dir.existsSync(), isFalse);
    },
  );
}
