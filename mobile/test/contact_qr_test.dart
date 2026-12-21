import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:kartholder/app.dart';
import 'package:kartholder/data/cardholder_api.dart';
import 'package:kartholder/data/contact_qr.dart';
import 'package:kartholder/data/demo_api.dart';
import 'package:kartholder/data/session_store.dart';
import 'package:kartholder/data/vcard.dart';
import 'package:kartholder/features/holder/card_face.dart';
import 'package:kartholder/features/holder/contact_widgets.dart';
import 'package:material_ui/material_ui.dart';

const person = CardFields(
  fullName: 'Алёна Ли',
  company: 'Маяк',
  position: 'Дизайнер',
  phone: '+7 (999) 555-22-11',
  email: 'alena@example.test',
  url: 'https://example.test',
  address: 'Москва, Мира 3',
  birthday: '1997-01-21',
  socialProfile: '@alena',
  messenger: 'Telegram @alena',
  notes: 'Личные заметки',
);

Future<void> showCards(WidgetTester tester, List<CardFields> contacts) async {
  tester.view.physicalSize = const Size(320, 568);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  final api = DemoApi();
  final session = await api.register('qr@example.test', 'qr-password');
  final store = MemorySessionStore();
  await store.write(session);
  for (final fields in contacts.reversed) {
    await api.createCard(session, fields);
  }
  await tester.pumpWidget(CardholderApp(api: api, store: store, demo: true));
  await tester.pumpAndSettle();
}

Future<void> tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  final show = find.byTooltip('Показать QR-код');
  final qr = find.byKey(const Key('contact-qr'));
  final choose = find.text('Выбрать поля');
  final apply = find.text('Применить');
  final close = find.byTooltip('Закрыть QR-код');
  final avatar = find.byType(ContactAvatar);
  final header = find
      .ancestor(of: avatar.last, matching: find.byType(ClipRRect))
      .first;

  test('notes are only included when selected and survive vCard escaping', () {
    final bytes = VCard.encode(qrContact(person, {QrField.phone, QrField.url}));
    expect(
      utf8.decode(bytes),
      'BEGIN:VCARD\r\nVERSION:3.0\r\nFN:Алёна Ли\r\nN:Ли;Алёна;;;\r\n'
      'TEL:+7 (999) 555-22-11\r\nURL:https://example.test\r\nEND:VCARD\r\n',
    );
    final all = qrContact(person, QrField.values.toSet());
    expect(all.toJson(), person.toJson());
    expect(
      utf8.decode(VCard.encode(qrContact(person, {}))),
      isNot(contains('NOTE:')),
    );
    expect(utf8.decode(VCard.encode(person)), contains('NOTE:Личные заметки'));
    const source = CardFields(
      fullName: 'Артём',
      notes: 'МФТИ, проект; Go\nВторая строка',
    );
    final selected = qrContact(source, {QrField.notes});
    expect(VCard.decode(VCard.encode(selected)).single.notes, source.notes);
    expect(
      contactQrImage(CardFields(fullName: 'Артём', notes: 'я' * 2000), {
        QrField.notes,
      }),
      isNull,
    );
  });

  test('a company can share its name without its representative', () {
    const company = CardFields(
      kind: CardKind.company,
      company: 'Кофе, чай',
      fullName: 'Вера Ким',
      notes: 'Внутреннее',
    );
    final contact = VCard.decode(VCard.encode(qrContact(company, {}))).single;
    expect(contact.isCompany, isTrue);
    expect(contact.company, company.company);
    expect(contact.fullName, isEmpty);
    expect(contact.notes, isEmpty);
    final withName = qrContact(company, {QrField.representative});
    expect(withName.fullName, company.fullName);
    expect(withName.company, company.company);
  });

  testWidgets(
    'flip from wallet, change fields, cancel, close and switch cards',
    (tester) async {
      await showCards(tester, [person, const CardFields(fullName: 'Второй')]);
      await tester.tap(show);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(qr, findsNothing);
      await tester.pump(const Duration(milliseconds: 340));
      expect(qr, findsOneWidget);
      final moving = tester.getRect(qr);
      await tester.pumpAndSettle();
      expect(tester.getRect(qr).width, greaterThan(moving.width));
      expect(find.text('Имя · Телефон · Почта'), findsOneWidget);
      final original = tester.widget<CustomPaint>(qr).painter;
      await tap(tester, choose);
      expect(find.text(person.notes), findsOneWidget);
      final notes = find.byKey(const ValueKey(QrField.notes));
      expect(tester.widget<SwitchListTile>(notes).value, isFalse);
      await tap(tester, find.byKey(const ValueKey(QrField.phone)));
      await tap(tester, find.byKey(const ValueKey(QrField.birthday)));
      await tap(tester, apply);
      expect(find.text('Имя · Почта · День рождения'), findsOneWidget);
      final updated = tester.widget<CustomPaint>(qr).painter;
      expect(updated, isNot(same(original)));
      await tap(tester, choose);
      await tap(tester, find.byKey(const ValueKey(QrField.email)));
      await tap(tester, find.byTooltip('Отмена'));
      expect(find.text('Имя · Почта · День рождения'), findsOneWidget);
      await tap(tester, close);
      expect(qr, findsNothing);
      await tap(tester, show);
      expect(find.text('Имя · Телефон · Почта'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tap(tester, find.byTooltip('Следующая визитка'));
      await tap(tester, show);
      expect(find.text('Только имя'), findsOneWidget);
      expect(choose, findsNothing);
      expect(qr, findsOneWidget);
      await tap(tester, close);
      expect(find.text('2 из 2'), findsOneWidget);
    },
  );

  testWidgets('a contact can share only its name and notes for one showing', (
    tester,
  ) async {
    await showCards(tester, [
      const CardFields(fullName: 'Катя', notes: 'Позвони завтра'),
    ]);
    await tap(tester, show);
    expect(find.text('Только имя'), findsOneWidget);
    await tap(tester, choose);
    await tap(tester, find.byKey(const ValueKey(QrField.notes)));
    await tap(tester, apply);
    expect(find.text('Имя · Заметки'), findsOneWidget);
    await tap(tester, close);
    await tap(tester, show);
    expect(find.text('Только имя'), findsOneWidget);
  });

  testWidgets('one face clears the pocket before turning and slides back in', (
    tester,
  ) async {
    await showCards(tester, [person, const CardFields(fullName: 'Второй')]);
    tester.view.physicalSize = const Size(1140, 900);
    await tester.pumpAndSettle();
    final face = find.byType(CardFace);
    final home = tester.getRect(face);
    final lip = tester.getTopLeft(find.byKey(const Key('wallet-lip'))).dy;

    await tester.tap(show);
    await tester.pump();
    expect(tester.getRect(face), home);
    await tester.pump(const Duration(milliseconds: 90));
    final halfway = tester.getRect(face);
    expect(halfway.left, home.left);
    expect(halfway.size, home.size);
    expect(halfway.bottom, inExclusiveRange(lip, home.bottom));
    await tester.pump(const Duration(milliseconds: 90));
    final raised = tester.getRect(face);
    expect(raised.left, home.left);
    expect(raised.size, home.size);
    expect(raised.bottom, lessThan(lip));
    await tester.pump(const Duration(milliseconds: 100));
    expect(face, findsOneWidget);
    expect(tester.getBottomRight(face).dy, lessThan(lip));
    await tester.pumpAndSettle();

    await tester.tap(close);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(tester.getRect(face), raised);
    await tester.pump(const Duration(milliseconds: 90));
    expect(tester.getRect(face), halfway);
    await tester.pump(const Duration(milliseconds: 50));
    final mask = find.ancestor(of: face, matching: find.byType(ClipPath)).first;
    final clip = tester.widget<ClipPath>(mask).clipper!.getClip(home.size);
    final top = tester.getTopLeft(face).dy;
    // At this height the sloped lip hides the right corner, but not the left.
    expect(clip.contains(Offset(40, lip + 9 - top)), isTrue);
    expect(clip.contains(Offset(home.width - 40, lip + 9 - top)), isFalse);
    expect(clip.contains(Offset(40, lip + 30 - top)), isFalse);
    await tester.pumpAndSettle();
    expect(tester.getRect(face), home);
  });

  testWidgets('the QR face stays aligned with a scaled desktop wallet', (
    tester,
  ) async {
    await showCards(tester, [person, const CardFields(fullName: 'Второй')]);
    tester.view.physicalSize = const Size(1140, 440);
    await tester.pumpAndSettle();
    final face = find.byType(CardFace);
    final home = tester.getRect(face);
    expect(home.width, lessThan(tester.getSize(face).width));
    await tester.tap(show);
    await tester.pump();
    expect(tester.getRect(face), rectMoreOrLessEquals(home));
    await tester.pump(const Duration(milliseconds: 180));
    final lifted = tester.getRect(face);
    expect(lifted.width, closeTo(home.width, .01));
    expect(lifted.left, closeTo(home.left, .01));
    expect(
      lifted.bottom,
      lessThan(tester.getTopLeft(find.byKey(const Key('wallet-lip'))).dy),
    );
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(tester.getRect(face), home);
  });

  testWidgets('back during lift returns the same card to its slot', (
    tester,
  ) async {
    await showCards(tester, [person]);
    final face = find.byType(CardFace);
    final home = tester.getRect(face);
    await tester.tap(show);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    final lifted = tester.getRect(face);
    expect(lifted.top, lessThan(home.top));
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(tester.getRect(face), lifted);
    await tester.pumpAndSettle();
    expect(tester.getRect(face), home);
    expect(qr, findsNothing);
  });

  testWidgets('the header grows to the QR card and retraces the same path', (
    tester,
  ) async {
    await showCards(tester, [person]);
    tester.view.physicalSize = const Size(760, 824);
    await tester.pumpAndSettle();
    await tap(tester, find.byKey(const Key('wallet-deck')));
    final home = tester.getRect(header);
    final source = find
        .ancestor(of: avatar.first, matching: find.byType(Opacity))
        .first;

    await tester.tap(show);
    await tester.pump();
    expect(tester.getRect(header), home);
    expect(tester.widget<Opacity>(source).opacity, 0);
    await tester.pump(const Duration(milliseconds: 140));
    final growing = tester.getRect(header);
    expect(tester.getRect(avatar.last).size, tester.getRect(avatar.first).size);
    await tester.pump(const Duration(milliseconds: 210));
    final expanded = tester.getSize(header);
    await tester.pumpAndSettle();
    final surface = find
        .ancestor(of: qr, matching: find.byType(Material))
        .first;
    final target = tester.getRect(surface);
    expect(expanded, target.size);
    expect(growing.height, inExclusiveRange(home.height, target.height));
    expect(growing.width, inExclusiveRange(target.width, home.width));
    expect(
      growing.center.dy,
      inExclusiveRange(home.center.dy, target.center.dy),
    );

    await tester.tap(close);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 210));
    expect(tester.getSize(header), expanded);
    await tester.pump(const Duration(milliseconds: 210));
    expect(tester.getRect(header), growing);
    expect(tester.widget<Opacity>(source).opacity, 0);
    await tester.pumpAndSettle();
    expect(tester.getRect(header), home);
    expect(tester.widget<Opacity>(source).opacity, 1);
    expect(avatar, findsOneWidget);
  });

  testWidgets('back during expansion restores a partly scrolled header', (
    tester,
  ) async {
    await showCards(tester, [person]);
    await tap(tester, find.byKey(const Key('wallet-deck')));
    await tester.drag(header, const Offset(0, -96));
    await tester.pumpAndSettle();
    final home = tester.getRect(header);
    final bar = tester.getBottomLeft(find.byType(AppBar)).dy;
    expect(bar, inExclusiveRange(home.top, home.bottom));
    await tester.tap(show);
    await tester.pump();
    final mask = find
        .ancestor(of: header, matching: find.byType(ClipRect))
        .first;
    final clipper = tester.widget<ClipRect>(mask).clipper!;
    expect(clipper.getClip(tester.getSize(mask)).top, bar);
    await tester.pump(const Duration(milliseconds: 150));
    final growing = tester.getRect(header);
    expect(growing.height, greaterThan(home.height));
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(tester.getRect(header), growing);
    await tester.pump(const Duration(milliseconds: 75));
    expect(
      tester.getSize(header).height,
      inExclusiveRange(home.height, growing.height),
    );
    await tester.pumpAndSettle();
    expect(tester.getRect(header), home);
    expect(qr, findsNothing);
  });

  testWidgets('wallet and details open instantly with reduced motion', (
    tester,
  ) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await showCards(tester, [
      const CardFields(
        kind: CardKind.company,
        company: 'Маяк',
        fullName: 'Вера Ким',
      ),
    ]);
    final face = find.byType(CardFace);
    final home = tester.getRect(face);
    await tester.tap(show);
    await tester.pump();
    expect(qr, findsOneWidget);
    await tap(tester, close);
    expect(tester.getRect(face), home);
    await tap(tester, find.byKey(const Key('wallet-deck')));
    await tester.tap(show);
    await tester.pump();
    expect(qr, findsOneWidget);
    expect(find.text('Только название компании'), findsOneWidget);
    await tap(tester, choose);
    await tap(tester, find.byKey(const ValueKey(QrField.representative)));
    await tap(tester, apply);
    expect(find.text('Название · Контактное лицо'), findsOneWidget);
    await tap(tester, close);
    expect(find.text('Редактировать'), findsOneWidget);
  });

  testWidgets('the code stays usable with large text and a scrolled contact', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.8;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await showCards(tester, [person]);
    await tap(tester, find.byKey(const Key('wallet-deck')));
    await tester.ensureVisible(find.text(person.notes));
    await tester.pumpAndSettle();
    await tap(tester, show);
    expect(tester.getSize(qr).aspectRatio, 1);
    await tap(tester, choose);
    await tap(tester, find.byKey(const ValueKey(QrField.messenger)));
    await tap(tester, apply);
    expect(find.textContaining('Почта · Мессенджер'), findsOneWidget);
    await tap(tester, close);
    expect(find.text(person.notes).hitTestable(), findsOneWidget);
  });

  testWidgets('sharing a single service leaves all others private', (
    tester,
  ) async {
    await showCards(tester, [
      const CardFields(
        fullName: 'Света',
        socialProfile: '1:@private,5:@vk',
        messenger: '1:@sveta,2:+12345',
      ),
    ]);
    await tap(tester, show);
    await tap(tester, choose);
    for (final field in [
      QrField.instagram,
      QrField.vk,
      QrField.telegram,
      QrField.whatsapp,
    ]) {
      final tile = tester.widget<SwitchListTile>(find.byKey(ValueKey(field)));
      expect(tile.value, isFalse);
    }
    expect(find.textContaining('Компания Meta признана'), findsOneWidget);
    await tap(tester, find.byKey(const ValueKey(QrField.telegram)));
    await tap(tester, apply);
    expect(find.text('Имя · Telegram'), findsOneWidget);
    expect(find.textContaining('Компания Meta признана'), findsNothing);
  });

  testWidgets('an oversized selection replaces the old code and can be fixed', (
    tester,
  ) async {
    final long = 'я' * 512;
    await showCards(tester, [
      CardFields(
        fullName: 'Анна',
        address: long,
        messenger: long,
        socialProfile: long,
      ),
    ]);
    await tap(tester, show);
    expect(qr, findsOneWidget);
    await tap(tester, choose);
    for (final field in [
      QrField.address,
      QrField.messenger,
      QrField.socialProfile,
    ]) {
      await tap(
        tester,
        find.descendant(
          of: find.byKey(ValueKey(field)),
          matching: find.byType(Switch),
        ),
      );
    }
    await tap(tester, apply);
    expect(qr, findsNothing);
    expect(find.textContaining('Слишком много данных'), findsOneWidget);
    await tap(tester, choose);
    await tap(
      tester,
      find.descendant(
        of: find.byKey(const ValueKey(QrField.socialProfile)),
        matching: find.byType(Switch),
      ),
    );
    await tap(tester, apply);
    expect(qr, findsOneWidget);
  });
}
