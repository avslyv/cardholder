import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kartholder/app.dart';
import 'package:kartholder/data/cardholder_api.dart';
import 'package:kartholder/data/demo_api.dart';
import 'package:kartholder/data/session_store.dart';
import 'package:kartholder/data/wallet_preferences.dart';
import 'package:kartholder/features/holder/card_color_picker.dart';
import 'package:kartholder/features/holder/card_face.dart';
import 'package:kartholder/features/holder/card_palette.dart';
import 'package:kartholder/features/holder/card_symbol.dart';
import 'package:kartholder/features/holder/face_pattern.dart';
import 'package:kartholder/features/holder/wallet_deck.dart';
import 'package:kartholder/features/holder/wallet_pocket.dart';
import 'package:kartholder/ui/theme.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));
  final design = find.byKey(const Key('card-design'));
  final contacts = find.byKey(const Key('card-show-contacts'));
  final wallet = find.byKey(const Key('wallet-deck'));
  final face = find.byType(CardFace);
  Finder onFace(String value) =>
      find.descendant(of: face, matching: find.text(value));

  Future<void> tap(WidgetTester tester, Finder target) async {
    if (target.hitTestable().evaluate().isEmpty) {
      await tester.ensureVisible(target);
      await tester.pumpAndSettle();
    }
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  Future<void> openHolder(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final api = DemoApi();
    final store = MemorySessionStore();
    await store.write(await api.login(DemoApi.email, DemoApi.password));
    await tester.pumpWidget(CardholderApp(api: api, store: store, demo: true));
    await tester.pumpAndSettle();
  }

  test('older and unknown finishes fall back to the original surface', () {
    for (final json in [
      <String, dynamic>{},
      {'finish': 'future'},
    ]) {
      final design = CardDesign.fromJson(json);
      expect(design.finish, CardFinish.plain);
      expect(design.toJson(), isEmpty);
    }
    for (final finish in CardFinish.values) {
      final design = CardDesign(finish: finish).copyWith(color: '#112233');
      expect(CardDesign.fromJson(design.toJson()).finish, finish);
    }
  });

  test('only coated surfaces catch the light in both directions', () async {
    Future<List<int>> render(CardFinish finish, double tilt) async {
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder)
        ..drawColor(const Color(0xFF2655CC), BlendMode.src);
      final face = FacePattern.design(
        CardDesign(finish: finish, pattern: CardPattern.none),
        Colors.white,
        tilt: tilt,
      );
      face.paint(canvas, const Size(120, 60));
      final picture = recorder.endRecording();
      final image = await picture.toImage(120, 60);
      picture.dispose();
      final data = await image.toByteData();
      image.dispose();
      return data!.buffer.asUint8List();
    }

    for (final finish in CardFinish.values) {
      final resting = await render(finish, 0);
      final left = await render(finish, .3);
      final right = await render(finish, -.3);
      final plain = finish == CardFinish.plain;
      expect(listEquals(resting, left), plain, reason: finish.name);
      expect(listEquals(resting, right), plain, reason: finish.name);
      expect(listEquals(left, right), plain, reason: finish.name);
    }
  });

  testWidgets('the smooth pocket stays still across different card finishes', (
    tester,
  ) async {
    await openHolder(tester);
    final frame = find
        .ancestor(
          of: find.byType(WalletPocket),
          matching: find.byType(RepaintBoundary),
        )
        .first;
    Future<List<int>> pixels() async {
      final boundary = tester.renderObject<RenderRepaintBoundary>(frame);
      return (await tester.runAsync(() async {
        final image = await boundary.toImage();
        final data = await image.toByteData();
        image.dispose();
        return data!.buffer.asUint8List();
      }))!;
    }

    final resting = await pixels();
    for (var i = 0; i < CardFinish.values.length; i++) {
      await tester.tap(find.byTooltip('Следующая визитка'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 210));
      expect(face, findsNWidgets(2));
      expect(listEquals(resting, await pixels()), isTrue);
      await tester.pumpAndSettle();
    }
  });

  testWidgets(
    'texture belongs to this account and survives reopening the wallet',
    (tester) async {
      await openHolder(tester);
      final original = tester
          .widget<CardFace>(face)
          .card
          .fields
          .design
          .toJson();
      WalletTexture texture() =>
          tester.widget<WalletPocket>(find.byType(WalletPocket)).texture;
      expect(texture(), WalletTexture.smooth);
      await tap(tester, find.text('Профиль'));
      await tap(tester, find.text('Фактура картхолдера'));
      for (final texture in WalletTexture.values) {
        expect(find.byKey(ValueKey(texture)), findsOneWidget);
      }
      await tap(tester, find.byKey(const ValueKey(WalletTexture.glass)));
      expect(texture(), WalletTexture.glass);
      await tap(tester, find.text('Визитки'));
      expect(texture(), WalletTexture.glass);
      expect(
        tester.widget<CardFace>(face).card.fields.design.toJson(),
        original,
      );
      Color tint() =>
          tester.widget<WalletPocket>(find.byType(WalletPocket)).tint;
      final originalTint = tint();
      await tester.tap(find.byTooltip('Следующая визитка'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 140));
      expect(tint(), originalTint);
      await tester.pump(const Duration(milliseconds: 130));
      final blend = tint();
      expect(blend, isNot(originalTint));
      await tester.pumpAndSettle();
      expect(tint(), isNot(blend));
      expect(tint(), isNot(originalTint));
      expect(texture(), WalletTexture.glass);
      await tester.pumpWidget(const SizedBox());
      await openHolder(tester);
      expect(texture(), WalletTexture.glass);
      for (final account in [
        WalletPreferences('other@test.dev', demo: true),
        WalletPreferences(DemoApi.email, demo: false),
      ]) {
        await account.restore();
        expect(account.texture, WalletTexture.smooth);
      }
    },
  );

  testWidgets(
    'texture picker scrolls at large text sizes and cancels without applying',
    (tester) async {
      await openHolder(tester);
      tester.view.physicalSize = const Size(320, 568);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpAndSettle();
      await tap(tester, find.text('Профиль'));
      await tap(tester, find.text('Фактура картхолдера'));
      await tap(tester, find.byKey(const ValueKey(WalletTexture.ribbed)));
      await tap(tester, find.text('Фактура картхолдера'));
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(
        tester.widget<WalletPocket>(find.byType(WalletPocket)).texture,
        WalletTexture.ribbed,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('design and face contacts belong to just the edited card', (
    tester,
  ) async {
    await openHolder(tester);
    final first = tester.widget<CardFace>(face).card.fields.design;
    await tap(tester, find.byTooltip('Следующая визитка'));
    const phone = '+7 (999) 123-45-67';
    const email = 'dan@orbita.example';
    expect(onFace(phone), findsOneWidget);
    await tap(tester, wallet);
    await tap(tester, find.text('Редактировать'));
    await tap(tester, design);
    await tap(tester, contacts);
    expect(onFace(phone), findsNothing);
    expect(onFace(email), findsNothing);
    await tap(tester, contacts);
    expect(onFace(phone), findsOneWidget);
    expect(onFace(email), findsOneWidget);
    for (final finish in CardFinish.values.reversed) {
      await tap(tester, find.byKey(ValueKey(finish)));
      expect(tester.widget<CardFace>(face).card.fields.design.finish, finish);
    }
    await tap(tester, find.text('Алюминий'));
    expect(find.byTooltip('Взлёт ракеты'), findsOneWidget);
    await tap(tester, find.text('Значки'));
    await tap(tester, find.byTooltip('Смайлик'));
    await tap(tester, find.byTooltip('Круги'));
    await tap(tester, find.byTooltip('Зелёный'));
    expect(tester.widget<CardFace>(face).card.fields.design.color, '#106854');
    await tap(tester, find.text('Палитра'));
    await tester.enterText(find.byKey(const Key('color-hex')), '#58439e');
    await tap(tester, find.text('Выбрать'));
    await tap(tester, find.text('Сохранить изменения'));
    await tap(tester, find.byTooltip('Назад'));
    await tap(tester, find.byTooltip('Обновить визитки'));
    final saved = tester.widget<CardFace>(face).card;
    expect(saved.fields.design.finish, CardFinish.metal);
    expect(saved.fields.design.icon, CardSymbol.happy);
    expect(saved.fields.design.pattern, CardPattern.rings);
    expect(saved.fields.design.color, '#58439E');
    expect(onFace(email), findsOneWidget);
    expect(onFace(phone), findsOneWidget);
    await tap(tester, find.byTooltip('Предыдущая визитка'));
    expect(
      tester.widget<CardFace>(face).card.fields.design.toJson(),
      first.toJson(),
    );
    expect(onFace('alisa@forma.example'), findsOneWidget);
    await tap(tester, find.byTooltip('Следующая визитка'));
    await tap(tester, wallet);
    await tap(tester, find.text('Редактировать'));
    await tap(tester, contacts);
    await tap(tester, find.text('Сохранить изменения'));
    expect(find.text(email), findsOneWidget);
    expect(find.text(phone), findsOneWidget);
    await tap(tester, find.byTooltip('Назад'));
    expect(onFace(email), findsNothing);
    expect(onFace(phone), findsNothing);
    expect(tester.widget<CardFace>(face).card.fields.design.color, '#58439E');
  });

  testWidgets('creating a card previews just the provided contacts', (
    tester,
  ) async {
    await openHolder(tester);
    await tap(tester, find.byTooltip('Добавить визитку'));
    await tap(tester, design);
    await tap(tester, contacts);
    await tap(tester, find.text('Софт-тач'));
    await tap(tester, find.byTooltip('Фотоаппарат'));
    await tap(tester, find.byTooltip('Без рисунка'));
    await tap(tester, find.byTooltip('Мятный'));
    await tester.enterText(find.byKey(const Key('card-full-name')), 'Валерия');
    await tester.enterText(find.byKey(const Key('card-phone')), '555');
    await tester.pumpAndSettle();
    expect(onFace('Валерия'), findsOneWidget);
    expect(onFace('555'), findsOneWidget);
    await tap(tester, find.text('Добавить визитку'));
    final card = tester.widget<CardFace>(face).card;
    expect(card.fields.design.finish, CardFinish.matte);
    expect(card.fields.design.pattern, CardPattern.none);
    expect(card.fields.design.color, '#A0E5CE');
    expect(card.fields.design.icon, CardSymbol.camera);
    expect(onFace('555'), findsOneWidget);
    expect(
      find.descendant(
        of: face,
        matching: find.byIcon(Icons.mail_outline_rounded),
      ),
      findsNothing,
    );
  });

  testWidgets('emoji selection survives switching tabs, saving and reopening', (
    tester,
  ) async {
    await openHolder(tester);
    await tap(tester, wallet);
    await tap(tester, find.text('Редактировать'));
    await tap(tester, design);
    CardSymbol preview() =>
        tester.widget<CardFace>(face).card.fields.design.icon;
    final initial = preview();
    await tap(tester, find.text('Эмодзи'));
    expect(preview(), initial);
    expect(find.byTooltip('Бейдж'), findsNothing);
    expect(find.byTooltip('Красное сердце'), findsOneWidget);
    await tap(tester, find.text('Все 40'));
    for (final emoji in CardSymbol.values.where((s) => s.isEmoji)) {
      expect(find.byTooltip(emoji.label), findsOneWidget);
    }
    await tap(tester, find.byTooltip('Лиса'));
    await tap(tester, find.text('Свернуть'));
    expect(find.byTooltip('Лиса'), findsOneWidget);
    await tap(tester, find.text('Значки'));
    expect(find.byTooltip('Лиса'), findsNothing);
    expect(preview(), CardSymbol.emojiFox);
    await tap(tester, find.text('Сохранить изменения'));
    await tap(tester, find.byTooltip('Назад'));
    await tap(tester, find.byTooltip('Обновить визитки'));
    expect(preview(), CardSymbol.emojiFox);
    await tap(tester, wallet);
    await tap(tester, find.text('Редактировать'));
    await tap(tester, design);
    expect(find.byTooltip('Лиса'), findsOneWidget);
    await tap(tester, find.text('Значки'));
    await tap(tester, find.byTooltip('Звезда'));
    expect(preview(), CardSymbol.star);
  });

  testWidgets('more designs stay selected when collapsed and saved', (
    tester,
  ) async {
    await openHolder(tester);
    await tap(tester, wallet);
    await tap(tester, find.text('Редактировать'));
    await tap(tester, design);
    expect(find.byTooltip('Ракета'), findsOneWidget);
    expect(find.byTooltip('Соты'), findsOneWidget);
    await tap(tester, find.text('Все 40'));
    await tap(tester, find.byTooltip('Велосипед'));
    await tap(tester, find.text('Свернуть'));
    expect(find.byTooltip('Велосипед'), findsOneWidget);
    await tap(tester, find.text('Все ${CardPattern.values.length}'));
    for (final pattern in CardPattern.values) {
      expect(find.byTooltip(pattern.label), findsOneWidget);
    }
    await tap(tester, find.byTooltip('Планета'));
    await tap(tester, find.text('Свернуть'));
    expect(find.byTooltip('Планета'), findsOneWidget);
    final preview = tester.widget<CardFace>(face).card.fields.design;
    expect(preview.icon, CardSymbol.bike);
    expect(preview.pattern, CardPattern.planet);
    await tap(tester, find.text('Сохранить изменения'));
    await tap(tester, find.byTooltip('Назад'));
    await tap(tester, find.byTooltip('Обновить визитки'));
    final saved = tester.widget<CardFace>(face).card;
    expect(saved.fields.design.toJson(), preview.toJson());
    expect(find.byIcon(Icons.directions_bike_rounded), findsOneWidget);
  });

  testWidgets(
    'cancelling the palette and discarding a style-only edit on a small phone',
    (tester) async {
      await openHolder(tester);
      final initial = tester.widget<CardFace>(face).card.fields.design;
      await tap(tester, wallet);
      await tap(tester, find.text('Редактировать'));
      tester.view.physicalSize = const Size(320, 568);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpAndSettle();
      await tap(tester, design);
      await tap(tester, find.byTooltip('Точки'));
      await tap(tester, find.text('Палитра'));
      await tester.enterText(find.byKey(const Key('color-hex')), '#F5F5F5');
      await tester.pumpAndSettle();
      await tap(tester, find.text('Отмена'));
      expect(
        tester.widget<CardFace>(face).card.fields.design.color,
        initial.color,
      );
      await tap(tester, find.byTooltip('Назад'));
      await tap(tester, find.text('Не сохранять'));
      await tap(tester, find.byTooltip('Назад'));
      await tester.scrollUntilVisible(
        wallet,
        150,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(
        tester.widget<CardFace>(face).card.fields.design.pattern,
        initial.pattern,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('color picker supports drags and rejects invalid hex input', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: Kit.theme,
        home: const Scaffold(body: CardColorPicker(Kit.accent)),
      ),
    );
    final hex = find.byKey(const Key('color-hex'));
    String value() => tester.widget<TextField>(hex).controller!.text;
    final original = value();
    await tester.drag(find.byKey(const Key('color-hue')), const Offset(45, 0));
    await tester.pumpAndSettle();
    final changed = value();
    expect(changed, isNot(original));
    await tester.drag(
      find.byKey(const Key('color-square')),
      const Offset(-40, 35),
    );
    await tester.pumpAndSettle();
    expect(value(), isNot(changed));
    await tester.enterText(hex, '#AAA');
    await tester.pumpAndSettle();
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );
  });

  testWidgets('large contact text clears the pocket at 320px', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    const email = 'very.long.address.for.a.business.card@example.com';
    await tester.pumpWidget(
      MaterialApp(
        theme: Kit.theme,
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 28),
            child: WalletDeck(
              cards: const [
                ContactCard(
                  id: '1',
                  fields: CardFields(
                    fullName: 'Имя',
                    company: 'Компания',
                    phone: '+1234567890',
                    email: email,
                    design: CardDesign(showContacts: true),
                  ),
                ),
              ],
              index: 0,
              onSelect: (_) {},
              onReorder: (_, _) {},
              onOpen: (_) {},
            ),
          ),
        ),
      ),
    );
    expect(
      tester.getRect(onFace(email)).bottom,
      lessThan(tester.getRect(wallet).bottom - 96),
    );
    expect(tester.takeException(), isNull);
  });

  test('legacy colors and readable text on custom backgrounds', () {
    CardPalette palette(String id, String color) => CardPalette.forCard(
      ContactCard(
        id: id,
        fields: CardFields(
          fullName: 'Имя',
          design: CardDesign(color: color),
        ),
      ),
    );
    expect(palette('1', '').base, const Color(0xFFD9002B));
    expect(palette('3', '').base, const Color(0xFFE6DFD7));
    expect(palette('2', '#FFFFFF').ink, Kit.ink);
    expect(palette('3', '#000000').ink, Kit.white);
  });
}
