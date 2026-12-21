import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kartholder/app.dart';
import 'package:kartholder/data/cardholder_api.dart';
import 'package:kartholder/data/demo_api.dart';
import 'package:kartholder/data/photo_file.dart';
import 'package:kartholder/data/qr_scan.dart';
import 'package:kartholder/data/session_store.dart';
import 'package:kartholder/data/vcard.dart';
import 'package:kartholder/features/holder/card_editor.dart';
import 'package:kartholder/ui/theme.dart';
import 'package:material_ui/material_ui.dart';

import '../tool/test_camera.dart';

Future<void> tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const person = 'BEGIN:VCARD\r\nVERSION:3.0\r\nFN:Алёна\r\nEND:VCARD\r\n';
  const company = CardFields(
    kind: CardKind.company,
    company: 'Маяк, ООО',
    fullName: 'Ирина Белова',
    phone: '+79001234567',
    email: 'irina@example.test',
    address: 'Москва',
  );

  test(
    'reads a full screenshot from the sharing flow and ignores other images',
    () async {
      Future<String?> read(String path) async {
        final image = await PhotoFile.decode(await File(path).readAsBytes());
        addTearDown(image.dispose);
        return readQrImage(image);
      }

      final raw = await read('../docs/screens/qr-selected.png');
      expect(raw, isNotNull);
      final fields = contactFromQr(raw!)!;
      expect(fields.fullName, 'Алиса Морозова');
      expect(fields.company, 'Форма');
      expect(fields.email, 'alisa@forma.example');
      expect(fields.notes, isEmpty);
      expect(await read('assets/brand/symbol.png'), isNull);
    },
  );

  test(
    'accepts one complete vCard and rejects unrelated or malformed codes',
    () {
      expect(
        contactFromQr(utf8.decode(VCard.encode(company)))!.toJson(),
        company.toJson(),
      );
      expect(contactFromQr(person.toLowerCase())!.fullName, 'алёна');
      for (final raw in [
        '',
        'https://example.test',
        'tel:+7900',
        'BEGIN:VCARD\nFN:А',
        'BEGIN:VCARD\nEND:VCARD',
        '$person$person',
        'text\n$person',
        '${person}text',
        'BEGIN:VCARD\nFN;ENCODING=QUOTED-PRINTABLE:=FF\nEND:VCARD',
      ]) {
        expect(contactFromQr(raw), isNull, reason: raw);
      }
    },
  );

  late TestCamera camera;
  late List<CardFields> saved;
  Future<void> open(WidgetTester tester, {bool denied = false}) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    camera = TestCamera()..denied = denied;
    saved = [];
    await tester.pumpWidget(
      MaterialApp(
        theme: Kit.theme,
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => CardEditor(
                  importOnOpen: CardImport.qr,
                  onSave: (fields, id) async {
                    saved.add(fields);
                    return ContactCard(id: '1', fields: fields);
                  },
                  onPhoto: (_, _) => throw UnimplementedError(),
                ),
              ),
            ),
            child: const Text('Открыть'),
          ),
        ),
      ),
    );
    await tap(tester, find.text('Открыть'));
  }

  testWidgets(
    'camera ignores URLs, handles repeated frames and waits for save',
    (tester) async {
      await open(tester);
      expect(camera.running, isTrue);
      camera.show('https://example.test/');
      await tester.pumpAndSettle();
      expect(find.textContaining('В коде нет визитки'), findsOneWidget);
      camera.show(utf8.decode(VCard.encode(company)));
      camera.show(person);
      await tester.pumpAndSettle();
      expect(camera.running, isFalse);
      expect(find.text(company.company), findsOneWidget);
      expect(find.text('Контактное лицо'), findsOneWidget);
      expect(saved, isEmpty);
      await tester.enterText(find.byKey(const Key('card-email')), 'invalid');
      await tap(tester, find.text('Добавить визитку'));
      expect(saved, isEmpty);
      await tester.enterText(
        find.byKey(const Key('card-email')),
        'new@example.test',
      );
      await tap(tester, find.text('Добавить визитку'));
      expect(saved.single.email, 'new@example.test');
      expect(saved.single.address, company.address);
      expect(saved.single.kind, CardKind.company);
    },
  );

  testWidgets('scanned notes are readable above the form and can be saved', (
    tester,
  ) async {
    await open(tester);
    const project = CardFields(
      fullName: 'Артём',
      notes: 'Студент МФТИ.\nПроект курса.',
    );
    camera.show(utf8.decode(VCard.encode(project)));
    await tester.pumpAndSettle();
    final notes = find.byKey(const Key('card-notes'));
    expect(notes, findsOneWidget);
    expect(
      tester.getTopLeft(notes).dy,
      lessThan(tester.getTopLeft(find.byKey(const Key('card-full-name'))).dy),
    );
    expect(tester.widget<TextFormField>(notes).controller!.text, project.notes);
    expect(saved, isEmpty);
    await tap(tester, find.text('Добавить визитку'));
    expect(saved.single.notes, project.notes);
  });

  testWidgets('camera denial keeps photo import, retry and cancel available', (
    tester,
  ) async {
    await open(tester, denied: true);
    expect(find.text('Нет доступа к камере'), findsOneWidget);
    expect(find.text('Выбрать изображение'), findsOneWidget);
    camera.denied = false;
    await tap(tester, find.text('Повторить'));
    expect(camera.running, isTrue);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Открыть'), findsOneWidget);
    expect(camera.running, isFalse);
    expect(saved, isEmpty);
  });

  testWidgets('both wallet shortcuts release the camera and resume safely', (
    tester,
  ) async {
    final api = DemoApi();
    final session = await api.register('scan@example.test', 'scan-password');
    final store = MemorySessionStore();
    await store.write(session);
    final camera = TestCamera();
    await tester.pumpWidget(CardholderApp(api: api, store: store, demo: true));
    await tester.pumpAndSettle();
    await tap(tester, find.text('Сканировать QR-код'));
    expect(camera.running, isTrue);
    final change = tester.binding.handleAppLifecycleStateChanged;
    change(AppLifecycleState.inactive);
    change(AppLifecycleState.hidden);
    change(AppLifecycleState.paused);
    await tester.pumpAndSettle();
    expect(camera.running, isFalse);
    camera.show(person);
    change(AppLifecycleState.hidden);
    change(AppLifecycleState.inactive);
    change(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(camera.running, isTrue);
    camera.show(person);
    await tester.pumpAndSettle();
    expect(await api.listCards(session), isEmpty);
    await tap(tester, find.text('Добавить визитку'));
    expect((await api.listCards(session)).single.fields.fullName, 'Алёна');
    await tap(tester, find.byTooltip('Сканировать QR-код'));
    expect(camera.running, isTrue);
    await tap(tester, find.byTooltip('Назад'));
    expect(camera.running, isFalse);
    expect(find.text('Новая визитка'), findsNothing);
    expect(await api.listCards(session), hasLength(1));
  });

  testWidgets('second scan only replaces a draft with confirmation', (
    tester,
  ) async {
    await open(tester);
    camera.show(person);
    await tester.pumpAndSettle();
    for (final action in ['Отмена', 'Заменить']) {
      await tap(tester, find.text('Сканировать QR-код'));
      camera.show(utf8.decode(VCard.encode(company)));
      await tester.pumpAndSettle();
      await tap(tester, find.text(action));
      expect(
        find.text(action == 'Заменить' ? company.company : 'Алёна'),
        findsOneWidget,
      );
      expect(saved, isEmpty);
    }
  });
}
