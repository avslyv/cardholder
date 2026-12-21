import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart'
    show debugDefaultTargetPlatformOverride;
import 'package:flutter_test/flutter_test.dart';
import 'package:kartholder/app.dart';
import 'package:kartholder/data/cardholder_api.dart';
import 'package:kartholder/data/demo_api.dart';
import 'package:kartholder/data/session_store.dart';
import 'package:kartholder/data/vcard.dart';
import 'package:kartholder/data/vcard_files.dart';
import 'package:kartholder/features/holder/device_contacts_button.dart';
import 'package:material_ui/material_ui.dart';

final class _File extends PlatformFile {
  _File(this.content);
  final String content;

  @override
  Stream<Uint8List> readAsByteStream() => Stream.value(utf8.encode(content));

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Picker extends FilePickerPlatform {
  _File? input;
  List<_File> extra = [];
  String? savedName;
  Uint8List? saved;

  @override
  Future<List<PlatformFile>> pickFiles({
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
  }) async => [?input, ...extra];

  @override
  Future<Uri?> saveFile({
    required String fileName,
    required Uint8List bytes,
    required String mimeType,
    String? dialogTitle,
    String? initialDirectory,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileSaving,
    DarwinOptions darwinOptions = const DarwinOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) async {
    saved = bytes;
    savedName = fileName;
    return Uri.file(fileName);
  }
}

class _InterruptedApi extends DemoApi {
  int calls = 0;
  @override
  Future<ContactCard> createCard(
    Session session,
    CardFields fields, {
    bool personal = false,
  }) async {
    if (++calls == 2) throw const ApiFailure('Повторите позже.', status: 429);
    return super.createCard(session, fields, personal: personal);
  }
}

class _LostReplyApi extends DemoApi {
  int calls = 0;

  @override
  Future<ContactCard> createCard(
    Session session,
    CardFields fields, {
    bool personal = false,
  }) async {
    final card = await super.createCard(session, fields, personal: personal);
    if (++calls == 2) throw const ApiFailure('Нет ответа.');
    return card;
  }
}

class _SlowApi extends DemoApi {
  final ready = Completer<void>();

  @override
  Future<ContactCard> createCard(
    Session session,
    CardFields fields, {
    bool personal = false,
  }) async {
    await ready.future;
    return super.createCard(session, fields, personal: personal);
  }
}

Future<({_Picker picker, Future<void> Function(Finder) tap})> _open(
  WidgetTester tester,
  DemoApi api,
  Session session,
) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  final original = FilePickerPlatform.instance;
  addTearDown(() => FilePickerPlatform.instance = original);
  final picker = _Picker();
  FilePickerPlatform.instance = picker;
  final store = MemorySessionStore();
  await store.write(session);
  await tester.pumpWidget(CardholderApp(api: api, store: store, demo: true));
  await tester.pumpAndSettle();
  Future<void> tap(Finder target) async {
    if (target.hitTestable().evaluate().isEmpty) {
      await tester.ensureVisible(target);
      await tester.pumpAndSettle();
    }
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  return (picker: picker, tap: tap);
}

_File _contacts(List<String> names) => _File(
  utf8.decode(VCard.encodeAll(names.map((name) => CardFields(fullName: name)))),
);

void main() {
  testWidgets(
    'a device contact is editable and replacing a draft is optional',
    (tester) async {
      final api = DemoApi();
      final session = await api.register('phone@example.org', 'pass-test');
      final (:tap, picker: _) = await _open(tester, api, session);
      Future<void> select(String name) async {
        final button = tester.widget<DeviceContactsButton>(
          find.byType(DeviceContactsButton),
        );
        button.onSelected([
          CardFields(fullName: name, phone: '+70000000000', address: 'Тула'),
        ]);
        await tester.pumpAndSettle();
      }

      await select('Ирина');
      expect(find.text('Ирина'), findsOneWidget);
      expect(find.text('+70000000000'), findsOneWidget);
      expect(find.text('Тула'), findsOneWidget);
      await select('Анна');
      await tap(find.text('Отмена'));
      expect(find.text('Ирина'), findsOneWidget);
      await select('Анна');
      await tap(find.text('Заменить'));
      expect(find.text('Анна'), findsOneWidget);
      expect(await api.listCards(session), isEmpty);
      await tester.enterText(
        find.byKey(const Key('card-full-name')),
        'Анна Ли',
      );
      await tap(find.text('Добавить визитку'));
      final saved = (await api.listCards(session)).single;
      expect(saved.fields.fullName, 'Анна Ли');
      expect(saved.fields.phone, '+70000000000');
      expect(saved.fields.address, 'Тула');
    },
  );

  testWidgets('a device selection can be narrowed before confirming import', (
    tester,
  ) async {
    final api = DemoApi();
    final session = await api.register('book@example.org', 'pass-test');
    final (:tap, picker: _) = await _open(tester, api, session);
    tester
        .widget<DeviceContactsButton>(find.byType(DeviceContactsButton))
        .onSelected(const [
          CardFields(fullName: 'Ирина'),
          CardFields(fullName: 'Павел'),
          CardFields(fullName: 'Анна'),
        ]);
    await tester.pumpAndSettle();
    expect(find.text('Выбрано 3 из 3'), findsOneWidget);
    await tap(find.text('Павел'));
    expect(await api.listCards(session), isEmpty);
    await tap(find.text('Импортировать (2)'));
    final saved = await api.listCards(session);
    expect(saved.map((card) => card.fields.fullName), ['Ирина', 'Анна']);
    expect(saved.first.id, isNot(saved.last.id));
  });

  testWidgets(
    'transfer instructions lead to the VCF picker and preserve drafts',
    (tester) async {
      final api = DemoApi();
      final session = await api.register('file@example.org', 'pass-test');
      final (:picker, :tap) = await _open(tester, api, session);
      expect(find.text('Выбрать из контактов'), findsNothing);
      final help = find.text('Как перенести контакты?');
      for (final (platform, instruction) in [
        (TargetPlatform.iOS, 'Поделиться контактом'),
        (TargetPlatform.macOS, 'Экспорт vCard'),
        (TargetPlatform.windows, 'Outlook'),
        (TargetPlatform.android, 'Экспорт в файл'),
      ]) {
        debugDefaultTargetPlatformOverride = platform;
        try {
          await tap(help);
          expect(find.textContaining(instruction), findsOneWidget);
          await tap(find.text('Закрыть'));
        } finally {
          debugDefaultTargetPlatformOverride = null;
        }
      }
      picker.input = _contacts(['Марина']);
      await tap(help);
      await tap(find.text('Выбрать файл VCF'));
      expect(find.text('Марина'), findsOneWidget);
      picker.input = _contacts(['Нина']);
      await tap(help);
      await tap(find.text('Выбрать файл VCF'));
      await tap(find.text('Отмена'));
      expect(find.text('Марина'), findsOneWidget);
      expect(await api.listCards(session), isEmpty);
    },
  );

  test(
    'large export splits on complete UTF-8 records and reimports in order',
    () {
      final contacts = List.generate(
        1300,
        (i) => CardFields(fullName: 'Вера $i', notes: 'я' * 2000),
      );
      final parts = VCardFiles.parts(contacts).toList();
      expect(parts, hasLength(2));
      expect(parts.every((p) => p.length <= VCardFiles.maxBytes), isTrue);
      final imported = parts.expand(VCard.decode).toList();
      expect(imported.map((c) => c.fullName), contacts.map((c) => c.fullName));
      expect(imported.every((c) => c.notes == contacts.first.notes), isTrue);
    },
  );

  testWidgets('a damaged second VCF leaves the draft and wallet untouched', (
    tester,
  ) async {
    final api = DemoApi();
    final s = await api.register('partial@example.org', 'pass-test');
    final (:picker, :tap) = await _open(tester, api, s);
    await tap(find.byKey(const Key('empty-add')));
    await tester.enterText(find.byKey(const Key('card-full-name')), 'Черновик');
    picker.input = _contacts(['Анна']);
    picker.extra = [_File('BEGIN:VCARD\nFN:Вера')];
    await tap(find.text('Импортировать из VCF'));
    expect(find.textContaining('Ничего не импортировано'), findsOneWidget);
    expect(find.text('Черновик'), findsOneWidget);
    expect(await api.listCards(s), isEmpty);
  });

  testWidgets('empty wallet imports directly and returns on cancel', (
    tester,
  ) async {
    final api = DemoApi();
    final session = await api.register('empty@example.org', 'pass-test');
    final (:picker, :tap) = await _open(tester, api, session);
    final shortcut = find.text('Импортировать из VCF');
    await tap(shortcut);
    expect(find.byKey(const Key('empty-add')), findsOneWidget);
    picker.input = _contacts(['Марина']);
    await tap(shortcut);
    expect(find.text('Марина'), findsOneWidget);
    expect(await api.listCards(session), isEmpty);
    await tap(find.text('Добавить визитку'));
    expect((await api.listCards(session)).single.fields.fullName, 'Марина');
  });

  testWidgets(
    'import shows the service and opens a separate field for each profile',
    (tester) async {
      final api = DemoApi();
      final session = await api.register('profiles@example.org', 'pass-test');
      final (:picker, :tap) = await _open(tester, api, session);
      picker.input = _File(
        'BEGIN:VCARD\nFN:Вера\nX-SOCIALPROFILE;TYPE=facebook:@vera\n'
        'X-SOCIALPROFILE;TYPE=vk:@vera_vk\nEND:VCARD\n'
        'BEGIN:VCARD\nFN:Иван\nEND:VCARD',
      );
      await tap(find.text('Импортировать из VCF'));
      expect(find.text('Facebook* @vera · ВКонтакте @vera_vk'), findsOneWidget);
      expect(find.textContaining('Компания Meta признана'), findsOneWidget);
      await tap(find.text('Вера'));
      await tap(find.text('Заполнить форму'));
      expect(find.byKey(const Key('card-facebook')), findsOneWidget);
      expect(find.byKey(const Key('card-vk')), findsOneWidget);
      await tap(find.text('Добавить визитку'));
      expect(
        (await api.listCards(session)).single.fields.socialProfile,
        '4:@vera,5:@vera_vk',
      );
    },
  );

  testWidgets('empty wallet can choose several contacts before importing', (
    tester,
  ) async {
    final api = DemoApi();
    final session = await api.register('batch@example.org', 'pass-test');
    final (:picker, :tap) = await _open(tester, api, session);
    picker.input = _contacts(['Анна', 'Миша']);
    await tap(find.text('Импортировать из VCF'));
    await tap(find.byTooltip('Назад'));
    expect(find.byKey(const Key('empty-add')), findsOneWidget);
    await tap(find.text('Импортировать из VCF'));
    await tap(find.text('Выбрать все'));
    await tap(find.text('Импортировать (2)'));
    expect(await api.listCards(session), hasLength(2));
    expect(find.text('Новая визитка'), findsNothing);
  });

  testWidgets('import and export a company with no contact person', (
    tester,
  ) async {
    final api = DemoApi();
    final session = await api.register('company@example.org', 'pass-test');
    final (:picker, :tap) = await _open(tester, api, session);
    await tap(find.byKey(const Key('empty-add')));
    picker.input = _File(
      'BEGIN:VCARD\nVERSION:4.0\nKIND:org\nFN:Маяк\nEND:VCARD',
    );
    await tap(find.text('Импортировать из VCF'));
    expect(find.text('Контактное лицо'), findsOneWidget);
    await tap(find.text('Добавить визитку'));
    expect((await api.listCards(session)).single.fields.kind, CardKind.company);
    await tap(find.byKey(const Key('wallet-deck')));
    await tap(find.text('Экспортировать в VCF'));
    expect(picker.savedName, 'Маяк.vcf');
    expect(VCard.decode(picker.saved!).single.isCompany, isTrue);
  });

  testWidgets(
    'VCF import preserves drafts, previews a selected contact, then exports saved data',
    (tester) async {
      final api = DemoApi();
      final session = await api.register('vcf@example.org', 'pass-test');
      final (:picker, :tap) = await _open(tester, api, session);
      await tap(find.byKey(const Key('empty-add')));
      final importButton = find.text('Импортировать из VCF');
      final name = find.byKey(const Key('card-full-name'));
      await tester.enterText(name, 'Черновик');
      await tap(importButton);
      expect(find.text('Черновик'), findsOneWidget);
      picker.input = _File('not a contact');
      await tap(importButton);
      expect(
        find.textContaining('Не удалось прочитать контакты'),
        findsOneWidget,
      );
      expect(find.text('Черновик'), findsOneWidget);
      picker.input = _File('BEGIN:VCARD\nVERSION:3.0\nFN:Иван\nEND:VCARD\n');
      await tap(importButton);
      await tap(find.text('Отмена'));
      expect(find.text('Черновик'), findsOneWidget);
      picker.input = _File(
        'BEGIN:VCARD\nVERSION:3.0\nFN:Иван\nEND:VCARD\n'
        'BEGIN:VCARD\nVERSION:4.0\nFN:Дарья\nORG:Бюро\n'
        'TITLE:Дизайнер\nTEL:tel:+70000000000\nEMAIL:d@example.org\n'
        'URL:https://art.example\nADR:;;Мира 1;Тула;;;\nBDAY:19990619\n'
        'X-SOCIALPROFILE:@art\nIMPP:xmpp:d@example.org\nNOTE:Позвонить\\nв среду\nEND:VCARD',
      );
      await tap(importButton);
      await tap(find.text('Дарья'));
      await tap(find.text('Заполнить форму'));
      await tap(find.text('Заменить'));
      expect(find.text('Дарья'), findsOneWidget);
      expect(find.text('Бюро'), findsOneWidget);
      expect(find.text('19.06.1999'), findsOneWidget);
      expect(find.text('Позвонить\nв среду'), findsOneWidget);
      expect(await api.listCards(session), isEmpty);
      await tester.enterText(name, 'Дарья Ли');
      await tap(find.text('Добавить визитку'));
      final card = (await api.listCards(session)).single;
      expect(card.createdAt, isNotNull);
      expect(card.createdAt, card.updatedAt);
      await tap(find.byKey(const Key('wallet-deck')));
      expect(find.text('Создана'), findsOneWidget);
      expect(find.text('Обновлена'), findsOneWidget);
      expect(find.text('Нет данных'), findsNothing);
      await tap(find.text('Редактировать'));
      expect(importButton, findsNothing);
      await tester.enterText(find.byKey(const Key('card-company')), 'Студия');
      await tap(find.text('Сохранить изменения'));
      final updated = (await api.listCards(session)).single;
      expect(updated.createdAt, card.createdAt);
      expect(updated.updatedAt!.isBefore(card.updatedAt!), isFalse);
      await tap(find.text('Экспортировать в VCF'));
      expect(picker.savedName, 'Дарья Ли.vcf');
      final exported = VCard.decode(picker.saved!).single;
      expect(exported.company, 'Студия');
      expect(exported.position, 'Дизайнер');
      expect(exported.phone, '+70000000000');
      expect(exported.email, 'd@example.org');
      expect(exported.url, 'https://art.example');
      expect(exported.address, 'Мира 1, Тула');
      expect(exported.birthday, '1999-06-19');
      expect(exported.socialProfile, '@art');
      expect(exported.messenger, 'xmpp:d@example.org');
      expect(exported.notes, 'Позвонить\nв среду');
    },
  );

  testWidgets(
    'export includes even filtered cards, then imports the selected subset',
    (tester) async {
      final api = DemoApi();
      final session = await api.login(DemoApi.email, DemoApi.password);
      final (:picker, :tap) = await _open(tester, api, session);
      final original = await api.listCards(session);
      final total = original.length;
      final phones = original
          .where((card) => card.fields.phone.isNotEmpty)
          .length;
      Map<String, Object> exported(ContactCard card) =>
          card.fields.withDesign(const CardDesign()).toJson();
      await tap(find.byTooltip('Фильтры'));
      await tap(find.widgetWithText(FilterChip, 'Телефон'));
      expect(find.text('Найдено: $phones'), findsOneWidget);
      await tap(find.byIcon(Icons.wallet_rounded));
      await tap(find.byTooltip('Действия с визитками'));
      await tap(find.text('Экспортировать все визитки в VCF'));
      expect(
        find.textContaining('Количество контактов — $total'),
        findsOneWidget,
      );
      expect(find.textContaining('заметки'), findsOneWidget);
      await tap(find.text('Отмена'));
      expect(picker.saved, isNull);
      await tap(find.byTooltip('Действия с визитками'));
      await tap(find.text('Экспортировать все визитки в VCF'));
      await tap(find.text('Сохранить VCF'));
      expect(picker.savedName, 'Визитки.vcf');
      expect(
        VCard.decode(picker.saved!).map((e) => e.toJson()),
        original.map(exported),
      );

      picker.input = _File(utf8.decode(picker.saved!));
      await tap(find.byTooltip('Добавить визитку'));
      await tap(find.text('Импортировать из VCF'));
      expect(find.text('Выбрано 0 из $total'), findsOneWidget);
      await tap(find.text('Выбрать все'));
      expect(find.text('Выбрано $total из $total'), findsOneWidget);
      await tap(find.text('Снять выделение'));
      await tap(find.text('Максим Орлов'));
      await tap(find.text('Вера Ким'));
      expect(find.text('Выбрано 2 из $total'), findsOneWidget);
      await tap(find.text('Импортировать (2)'));
      final saved = await api.listCards(session);
      expect(saved, hasLength(total + 2));
      expect(saved.skip(2), original);
      expect(
        saved.take(2).map(exported),
        original.skip(2).take(2).map(exported),
      );
      expect(find.text('Добавлено визиток: 2'), findsOneWidget);
      expect(find.text('Новая визитка'), findsNothing);
      expect(find.text('Найдено: ${phones + 1}'), findsOneWidget);
    },
  );

  testWidgets(
    'select all across files keeps the draft and skips confirmed saves on retry',
    (tester) async {
      final api = _InterruptedApi();
      final session = await api.register('test@example.org', 'pass-test');
      final (:picker, :tap) = await _open(tester, api, session);
      expect(find.byTooltip('Экспортировать все визитки в VCF'), findsNothing);
      await tap(find.byKey(const Key('empty-add')));
      await tester.enterText(
        find.byKey(const Key('card-full-name')),
        'Черновик',
      );
      picker.input = _contacts(['Алина', 'Иван']);
      picker.extra = [
        _contacts(['Антон']),
      ];
      await tap(find.text('Импортировать из VCF'));
      await tap(find.text('Выбрать все'));
      await tap(find.text('Импортировать (3)'));
      expect(find.textContaining('Повторите позже'), findsOneWidget);
      await tap(find.text('К списку'));
      expect(find.text('Добавлено'), findsOneWidget);
      expect(find.text('Выбрано 2 из 2'), findsOneWidget);
      await tap(find.text('Снять выделение'));
      await tap(find.text('Выбрать все'));
      await tap(find.text('Импортировать (2)'));
      final saved = await api.listCards(session);
      expect(saved.map((e) => e.fields.fullName), ['Алина', 'Иван', 'Антон']);
      expect(saved.every((e) => e.fields.design.color == '#D9002B'), isTrue);
      expect(find.text('Черновик'), findsOneWidget);
      expect(find.text('Добавлено визиток: 3'), findsOneWidget);
      await tap(find.text('Добавить визитку'));
      await tap(find.byTooltip('Действия с визитками'));
      await tap(find.text('Экспортировать все визитки в VCF'));
      await tap(find.text('Сохранить VCF'));
      expect(VCard.decode(picker.saved!).map((e) => e.fullName), [
        'Черновик',
        'Алина',
        'Иван',
        'Антон',
      ]);
    },
  );

  testWidgets('the final VCF row keeps its UUID when retried in the editor', (
    tester,
  ) async {
    final api = _LostReplyApi();
    final session = await api.register('lost@example.org', 'pass-test');
    final (:picker, :tap) = await _open(tester, api, session);
    picker.input = _contacts(['Анна', 'Денис']);
    await tap(find.text('Импортировать из VCF'));
    await tap(find.text('Выбрать все'));
    await tap(find.text('Импортировать (2)'));
    expect(find.textContaining('Продолжите из этого списка'), findsOneWidget);
    expect(await api.listCards(session), hasLength(2));
    await tap(find.text('К списку'));
    await tap(find.text('Заполнить форму'));
    await tap(find.text('Добавить визитку'));
    expect(api.calls, 3);
    expect((await api.listCards(session)).map((c) => c.fields.fullName), [
      'Анна',
      'Денис',
    ]);
    expect(find.text('Новая визитка'), findsNothing);
  });

  testWidgets('invalid contacts can be excluded before any records are saved', (
    tester,
  ) async {
    final api = DemoApi();
    final session = await api.register('test@example.org', 'pass-test');
    final (:picker, :tap) = await _open(tester, api, session);
    await tap(find.byKey(const Key('empty-add')));
    picker.input = _contacts(['Анна', 'Денис']);
    picker.extra = [_File('BEGIN:VCARD\nTEL:123\nEND:VCARD')];
    await tap(find.text('Импортировать из VCF'));
    expect(find.text('Введите имя'), findsOneWidget);
    await tap(find.text('Выбрать все'));
    await tap(find.text('Импортировать (3)'));
    expect(await api.listCards(session), isEmpty);
    await tap(find.text('Снять отметки'));
    await tap(find.text('Импортировать (2)'));
    final saved = await api.listCards(session);
    expect(saved.map((e) => e.fields.fullName), ['Анна', 'Денис']);
  });

  testWidgets(
    'select all includes offscreen rows and stopping keeps only completed cards',
    (tester) async {
      final api = _SlowApi();
      final session = await api.register('stop@example.org', 'pass-test');
      final (:picker, :tap) = await _open(tester, api, session);
      await tap(find.byKey(const Key('empty-add')));
      final names = List.generate(150, (i) => 'Контакт ${i + 1}');
      picker.input = _contacts(names);
      await tap(find.text('Импортировать из VCF'));
      tester.view.physicalSize = const Size(320, 568);
      tester.platformDispatcher.textScaleFactorTestValue = 1.6;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpAndSettle();
      expect(find.text(names.last), findsNothing);
      await tap(find.text('Выбрать все'));
      await tap(find.text('Импортировать (150)'));
      expect(find.text('Добавлено 0 из 150'), findsOneWidget);
      await tap(find.text('Остановить'));
      api.ready.complete();
      await tester.pumpAndSettle();
      expect(find.text('Выбрано 149 из 149'), findsOneWidget);
      expect((await api.listCards(session)).single.fields.fullName, names.last);
      await tap(find.text('Импортировать (149)'));
      final saved = await api.listCards(session);
      expect(saved.map((e) => e.fields.fullName), names);
    },
  );
}
