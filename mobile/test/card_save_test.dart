import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:file_picker/file_picker.dart';
import 'package:kartholder/app.dart';
import 'package:kartholder/data/cardholder_api.dart';
import 'package:kartholder/data/demo_api.dart';
import 'package:kartholder/data/session_store.dart';
import 'package:kartholder/features/holder/photo_crop.dart';
import 'package:material_ui/material_ui.dart';

final class _File extends PlatformFile {
  _File(this.bytes);
  final Uint8List bytes;
  @override
  int lengthSync() => bytes.length;
  @override
  Stream<Uint8List> readAsByteStream() => Stream.value(bytes);
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _Picker extends FilePickerPlatform {
  _Picker(this.bytes);
  final Uint8List bytes;
  @override
  Future<PlatformFile?> pickFile({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    int compressionQuality = 0,
    AndroidOptions androidOptions = const AndroidOptions(),
    DarwinOptions darwinOptions = const DarwinOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) async => _File(bytes);
}

class LostPhotoReply extends DemoApi {
  LostPhotoReply({required this.storeBeforeFailure});
  final bool storeBeforeFailure;
  final writes = <String>[];
  @override
  Future<ContactCard> setPhoto(
    Session session,
    ContactCard original,
    Uint8List? jpeg,
  ) async {
    writes.add(jpeg == null ? 'DELETE' : 'PUT');
    if (writes.length == 1 && !storeBeforeFailure) {
      throw const ApiFailure('Нет ответа');
    }
    final result = await super.setPhoto(session, original, jpeg);
    if (writes.length == 1) throw const ApiFailure('Нет ответа');
    return result;
  }
}

void main() {
  for (final (removed, stored, description) in [
    (true, true, 'a deleted card is not reported as saved'),
    (
      false,
      true,
      'a lost PUT reply cannot authorize deletion of an unseen version',
    ),
    (
      false,
      false,
      'removal after a lost PUT request still confirms an empty photo',
    ),
  ]) {
    testWidgets(description, (t) async {
      t.view.physicalSize = const Size(420, 930);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      final old = FilePickerPlatform.instance;
      addTearDown(() => FilePickerPlatform.instance = old);
      final bytes = File('../docs/photo.jpg').readAsBytesSync();
      FilePickerPlatform.instance = _Picker(bytes);
      final api = LostPhotoReply(storeBeforeFailure: stored);
      final s = await api.register('test@example.test', 'Apassword!');
      if (removed) {
        await api.createCard(s, const CardFields(fullName: 'Вера'));
      }
      final store = MemorySessionStore();
      await store.write(s);
      await t.pumpWidget(CardholderApp(api: api, store: store, demo: false));
      await t.pumpAndSettle();
      Future<void> tap(Finder f) async {
        await t.ensureVisible(f);
        await t.pumpAndSettle();
        await t.tap(f);
        await t.pumpAndSettle();
      }

      if (removed) {
        await tap(find.byKey(const Key('wallet-deck')));
        await tap(find.text('Редактировать'));
        final other = await api.login(s.email, 'Apassword!');
        await api.deleteCard(other, (await api.listCards(other)).single.id);
      } else {
        await tap(find.byKey(const Key('empty-add')));
        await t.enterText(find.byKey(const Key('card-full-name')), 'Вера');
        await t.pumpAndSettle();
      }
      final add = find.text('Добавить фото');
      await t.ensureVisible(add);
      await t.pumpAndSettle();
      await t.runAsync(() async {
        t
            .widget<TextButton>(
              find.widgetWithText(TextButton, 'Добавить фото'),
            )
            .onPressed!();
        await Future<void>.delayed(const Duration(milliseconds: 200));
      });
      await t.pumpAndSettle();
      expect(find.byType(PhotoCrop), findsOneWidget);
      // Finish the picker with an already cropped real 320x320 JPEG.
      Navigator.of(t.element(find.byType(PhotoCrop))).pop(bytes);
      await t.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 90));
      });
      await t.pumpAndSettle();
      expect(find.text('Заменить фото'), findsOneWidget);
      await tap(
        find.text(removed ? 'Сохранить изменения' : 'Добавить визитку'),
      );
      final msg = t
          .widgetList<Text>(find.byType(Text))
          .map((x) => x.data)
          .whereType<String>()
          .where((s) => s.contains('Не удалось обновить фото'))
          .toList();

      expect(msg, isNotEmpty);
      if (removed) {
        expect(msg.single, contains('Визитка не найдена'));
        expect(msg.single, isNot(contains('сохранен')));
        expect(await api.listCards(s), isEmpty);
        return;
      }
      expect(msg.single, contains('Сервер не подтвердил'));
      expect(
        (await api.listCards(s)).single.photoVersion,
        stored ? isNotNull : isNull,
      );
      await tap(find.byTooltip('Удалить фото'));
      await tap(find.text('Сохранить изменения'));
      final card = (await api.listCards(s)).single;
      expect(api.writes, ['PUT', 'DELETE']);
      if (stored) {
        expect(find.textContaining('Фото изменилось'), findsOneWidget);
        expect(find.text('Сохранить изменения'), findsOneWidget);
        expect(await api.getPhoto(s, card.id), bytes);
      } else {
        expect(find.text('Сохранить изменения'), findsNothing);
        expect(card.photoVersion, isNull);
      }
    });
  }
}
