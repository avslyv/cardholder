import 'dart:convert';
import 'dart:io';

import 'package:flutter/gestures.dart'
    show PointerDeviceKind, PointerScrollEvent;
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kartholder/app.dart';
import 'package:kartholder/data/cardholder_api.dart';
import 'package:kartholder/data/contact_links.dart';
import 'package:kartholder/data/demo_api.dart';
import 'package:kartholder/data/session_store.dart';
import 'package:kartholder/features/holder/card_face.dart';
import 'package:kartholder/features/holder/card_list.dart';
import 'package:kartholder/ui/shared.dart';
import 'package:material_ui/material_ui.dart';

Future<void> showCards(
  WidgetTester tester, {
  Size size = const Size(390, 844),
  CardFields? extra,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  final api = DemoApi();
  final session = await api.login(DemoApi.email, DemoApi.password);
  final store = MemorySessionStore();
  await store.write(session);
  if (extra != null) await api.createCard(session, extra);
  await tester.pumpWidget(CardholderApp(api: api, store: store, demo: true));
  await tester.pumpAndSettle();
}

Future<void> tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

void main() {
  final search = find.byKey(const Key('card-search'));
  final name = find.byKey(const Key('card-full-name'));
  final company = find.byKey(const Key('card-company'));
  final back = find.byTooltip('Назад');
  final wallet = find.byKey(const Key('wallet-deck'));

  testWidgets('the logo and brand name return from profile to cards', (
    tester,
  ) async {
    await showCards(tester);
    for (final target in [find.byType(BrandMark), find.text('Картхолдер')]) {
      await tap(tester, find.text('Профиль'));
      expect(wallet, findsNothing);
      await tap(tester, target);
      expect(wallet, findsOneWidget);
    }
  });

  testWidgets('a small phone shows the required field before optional design', (
    tester,
  ) async {
    await showCards(tester, size: const Size(320, 568));
    await tap(tester, find.byTooltip('Добавить визитку'));
    expect(name.hitTestable(), findsOneWidget);
    await tap(tester, find.byKey(const Key('card-kind-company')));
    expect(company.hitTestable(), findsOneWidget);
    await tester.enterText(find.byKey(const Key('card-position')), 'Директор');
    await tester.testTextInput.receiveAction(TextInputAction.next);
    await tester.pumpAndSettle();
    final phone = find.descendant(
      of: find.byKey(const Key('card-phone')),
      matching: find.byType(TextField),
    );
    expect(tester.widget<TextField>(phone).focusNode!.hasFocus, isTrue);
  });

  testWidgets('a long contact can be edited and a removed field restored', (
    tester,
  ) async {
    await showCards(tester, size: const Size(320, 568));
    await tap(tester, find.byTooltip('Поиск визиток'));
    await tester.enterText(search, 'репортаж');
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Снимает портреты и репортажи.'),
      findsOneWidget,
    );
    expect(find.textContaining('Писать после'), findsNothing);
    await tap(tester, find.widgetWithText(ListTile, 'Вера Ким'));
    final edit = find.text('Редактировать');
    expect(edit.hitTestable(), findsOneWidget);
    await tester.ensureVisible(find.text('Заметки'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(AppBar, 'Вера Ким'), findsOneWidget);
    await tester.ensureVisible(
      find.descendant(
        of: find.byType(ActionPageBody),
        matching: find.text('Вера Ким'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.widgetWithText(AppBar, 'Визитка'), findsOneWidget);
    await tap(tester, edit);
    await tap(tester, find.byTooltip('Убрать поле «Адрес»'));
    expect(find.byKey(const Key('card-address')), findsNothing);
    await tap(tester, find.byTooltip('Вернуть поле «Адрес»'));
    expect(find.text('Москва, ул. Садовая, 12'), findsOneWidget);
    await tap(tester, back);
    expect(find.text('Выйти без сохранения?'), findsNothing);
    expect(find.text('Москва, ул. Садовая, 12'), findsOneWidget);
  });

  testWidgets('results close the filters and individual chips keep the query', (
    tester,
  ) async {
    await showCards(tester, size: const Size(320, 568));
    await tap(tester, find.byTooltip('Поиск визиток'));
    await tester.enterText(search, 'Ветров');
    await tester.pumpAndSettle();
    await tap(tester, find.byTooltip('Фильтры'));
    await tap(tester, find.widgetWithText(ChoiceChip, 'Люди'));
    await tap(tester, find.widgetWithText(FilterChip, 'Телефон'));
    await tap(tester, find.text('Показать 1 визитку'));
    expect(find.byType(FilterChip), findsNothing);
    expect(
      find.widgetWithText(ListTile, 'Даниил Ветров').hitTestable(),
      findsOneWidget,
    );
    await tap(tester, find.byTooltip('Снять фильтр «Телефон»'));
    expect(find.text('Ветров'), findsOneWidget);
    expect(find.text('Телефон'), findsNothing);
    expect(find.byTooltip('Снять фильтр «Люди»'), findsOneWidget);
    await tap(tester, find.byTooltip('Снять фильтр «Люди»'));
    expect(find.text('Сбросить'), findsNothing);
    expect(find.text('Ветров'), findsOneWidget);
  });

  testWidgets('expanding a stack search keeps the query and filters', (
    tester,
  ) async {
    await showCards(tester);
    await tester.tap(wallet);
    await tester.pumpAndSettle();
    await tap(tester, find.byTooltip('Добавить в избранное'));
    await tap(tester, back);
    await tap(tester, find.text('Избранное'));
    await tap(tester, find.byTooltip('Поиск визиток'));
    await tap(tester, find.byTooltip('Фильтры'));
    await tap(tester, find.widgetWithText(ChoiceChip, 'Люди'));
    await tap(tester, find.text('Показать 1 визитку'));
    await tester.enterText(search, 'Ветров');
    await tester.pumpAndSettle();
    expect(find.text('Ничего не найдено'), findsOneWidget);
    await tap(tester, find.text('Искать во всех визитках'));
    expect(find.text('Ветров'), findsOneWidget);
    expect(find.byTooltip('Снять фильтр «Люди»'), findsOneWidget);
    expect(find.widgetWithText(ListTile, 'Даниил Ветров'), findsOneWidget);
    expect(find.text('Искать во всех визитках'), findsNothing);
  });

  testWidgets(
    'collapsed filters stay visible and reset without losing the query',
    (tester) async {
      await showCards(tester);
      await tap(tester, find.byTooltip('Поиск визиток'));
      await tap(tester, find.byTooltip('Фильтры'));
      expect(tester.widget<TextField>(search).focusNode!.hasFocus, isFalse);
      await tap(tester, find.widgetWithText(FilterChip, 'Телефон'));
      await tap(tester, find.byTooltip('Фильтры'));
      expect(find.text('Телефон'), findsOneWidget);
      expect(find.text('Сбросить'), findsOneWidget);
      await tester.enterText(search, 'неизвестный');
      await tester.pumpAndSettle();
      expect(find.byTooltip('Фильтры'), findsOneWidget);
      await tap(tester, find.text('Сбросить фильтры'));
      expect(find.text('неизвестный'), findsOneWidget);
      expect(find.text('Ничего не найдено'), findsOneWidget);
      await tap(tester, find.byTooltip('Очистить поиск'));
      expect(find.text('Все визитки'), findsOneWidget);
      expect(
        tester.widget<CardList>(find.byType(CardList)).cards,
        hasLength(DemoApi.seedCount),
      );
    },
  );

  testWidgets('vertical swipes turn the deck without scrolling the page', (
    tester,
  ) async {
    await showCards(tester);
    final top = tester.getTopLeft(wallet);
    final first = find.descendant(
      of: wallet,
      matching: find.text('Алиса Морозова'),
    );
    final home = tester.getTopLeft(first);
    final down = await tester.startGesture(tester.getCenter(wallet));
    await down.moveBy(const Offset(0, 25));
    await down.moveBy(const Offset(3, 60));
    await tester.pump();
    expect(tester.getTopLeft(first).dy, greaterThan(home.dy));
    expect(tester.getTopLeft(wallet), top);
    await down.up();
    await tester.pumpAndSettle();
    expect(find.text('2 из ${DemoApi.seedCount}'), findsOneWidget);
    expect(find.byType(RefreshProgressIndicator), findsNothing);

    await tester.drag(wallet, const Offset(0, -100));
    await tester.pumpAndSettle();
    expect(find.text('1 из ${DemoApi.seedCount}'), findsOneWidget);
    expect(tester.getTopLeft(first), home);
    expect(tester.getTopLeft(wallet), top);

    await tester.drag(
      find.widgetWithText(ListTile, 'Алиса Морозова'),
      const Offset(0, -80),
    );
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(wallet).dy, lessThan(top.dy));
    expect(find.text('1 из ${DemoApi.seedCount}'), findsOneWidget);
  });

  testWidgets('the wallet pocket opens its card and pull to refresh keeps it', (
    tester,
  ) async {
    await showCards(tester);
    await tester.tap(find.byTooltip('Следующая визитка'));
    await tester.pumpAndSettle();
    // The QR button occupies the left side. Tap the plain leather at the seam.
    await tester.tapAt(tester.getBottomRight(wallet) + const Offset(-60, -18));
    await tester.pumpAndSettle();
    expect(find.text('Даниил Ветров'), findsOneWidget);
    await tap(tester, back);
    await tester.drag(
      find.widgetWithText(ListTile, 'Алиса Морозова'),
      const Offset(0, 360),
    );
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(RefreshProgressIndicator), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.text('2 из ${DemoApi.seedCount}'), findsOneWidget);
  });

  testWidgets(
    'company needs only its name and can be converted without losing data',
    (tester) async {
      await showCards(tester, size: const Size(320, 568));
      await tap(tester, find.byTooltip('Добавить визитку'));
      final personKind = find.byKey(const Key('card-kind-person'));
      final companyKind = find.byKey(const Key('card-kind-company'));
      final save = find.text('Добавить визитку');
      await tap(tester, save);
      expect(find.text('Введите имя'), findsOneWidget);
      await tap(tester, companyKind);
      await tap(tester, save);
      expect(find.text('Введите имя'), findsNothing);
      expect(find.text('Введите название компании'), findsOneWidget);
      await tester.enterText(company, 'Маяк');
      await tester.enterText(find.byKey(const Key('card-notes')), 'Партнёр');
      await tap(tester, save);
      expect(
        find.descendant(of: wallet, matching: find.text('Маяк')),
        findsOneWidget,
      );
      await tap(tester, wallet);
      expect(find.text('Маяк'), findsOneWidget);
      expect(find.text('Контактное лицо'), findsNothing);
      await tap(tester, find.text('Редактировать'));
      await tester.enterText(name, 'Ирина Белова');
      await tap(tester, personKind);
      await tap(tester, companyKind);
      await tap(tester, find.text('Сохранить изменения'));
      expect(find.text('Контактное лицо'), findsOneWidget);
      expect(find.text('Ирина Белова'), findsOneWidget);
      await tap(tester, find.text('Редактировать'));
      await tap(tester, personKind);
      await tap(tester, find.text('Сохранить изменения'));
      expect(find.text('Контактное лицо'), findsNothing);
      expect(find.text('Ирина Белова'), findsOneWidget);
      expect(find.text('Маяк'), findsOneWidget);
      expect(find.text('Партнёр'), findsOneWidget);
      await tap(tester, back);
      await tester.drag(
        find.byType(CustomScrollView).first,
        const Offset(0, -320),
      );
      await tester.pumpAndSettle();
      expect(find.widgetWithText(ListTile, 'Ирина Белова'), findsOneWidget);
    },
  );

  testWidgets('editing one value preserves every field in CardInput', (
    tester,
  ) async {
    const contact = {
      'full_name': 'Ольга Соколова',
      'company': 'Бюро Соколовой',
      'position': 'Архитектор',
      'phone': '+7 000 111-22-33',
      'email': 'office@example.test',
      'url': 'https://bureau.example',
      'address': 'Казань, ул. Садовая, 7',
      'social_profile': '@studio',
      'messenger': 'Telegram @olga',
      'notes': 'Презентация\nОтправить макет',
    };
    // Non-default values make omitted fields visible in the saved payload.
    const input = {
      ...contact,
      'birthday': '2000-02-29',
      'kind': 'company',
      'icon': 'palette',
      'color': '#58439E',
      'pattern': 'rings',
      'finish': 'metal',
      'show_contacts': true,
    };
    final spec = jsonDecode(File('../docs/openapi.json').readAsStringSync());
    final schema = spec['components']['schemas']['CardInput'];
    final properties = schema['properties'] as Map<String, dynamic>;
    expect(input.keys, unorderedEquals(properties.keys));
    await showCards(tester, extra: CardFields.fromJson(input));
    await tap(tester, wallet);
    const displayed = {...contact, 'birthday': '29.02.2000'};
    for (final entry in displayed.entries) {
      expect(find.text(entry.value), findsOneWidget, reason: entry.key);
    }
    await tap(tester, find.text('Редактировать'));
    for (final entry in displayed.entries) {
      final id = entry.key.replaceAll('_', '-');
      final field = tester.widget<TextFormField>(find.byKey(Key('card-$id')));
      expect(field.controller!.text, entry.value, reason: entry.key);
    }
    await tester.enterText(company, 'Бюро проектов');
    await tap(tester, find.text('Сохранить изменения'));
    await tap(tester, back);
    await tap(tester, find.byTooltip('Обновить визитки'));
    final saved = tester.widget<CardFace>(find.byType(CardFace)).card;
    expect(saved.fields.toJson(), {...input, 'company': 'Бюро проектов'});
  });

  testWidgets(
    'multiple networks and messengers can be filled and cleared independently',
    (tester) async {
      await showCards(tester, size: const Size(320, 568));
      await tap(tester, find.byTooltip('Добавить визитку'));
      await tester.enterText(name, 'Ольга');
      await tester.pumpAndSettle();
      final footnote = find.textContaining('Компания Meta признана');
      const contacts = {
        ContactService.instagram: '@olga.studio',
        ContactService.vk: 'https://vk.com/olga',
        ContactService.telegram: '@olga_tg',
        ContactService.whatsapp: '+7 000 111-22-33',
      };
      for (final entry in contacts.entries) {
        final service = entry.key;
        final social = service.group == ContactGroup.social;
        await tap(
          tester,
          find.byKey(Key(social ? 'add-social-profile' : 'add-messenger')),
        );
        if (service == ContactService.instagram) {
          for (final title in [
            'Instagram*',
            'X',
            'LinkedIn',
            'Facebook*',
            'ВКонтакте',
          ]) {
            expect(find.text(title), findsOneWidget);
          }
          expect(footnote, findsOneWidget);
        }
        if (service == ContactService.telegram) {
          for (final title in ['Telegram', 'WhatsApp*', 'Signal', 'WeChat']) {
            expect(find.text(title), findsOneWidget);
          }
        }
        if (service == ContactService.vk) {
          expect(
            find.byKey(const ValueKey(ContactService.instagram)),
            findsNothing,
          );
        }
        await tap(tester, find.byKey(ValueKey(service)));
        final input = find.byKey(Key('card-${service.name}'));
        expect(tester.widget<TextFormField>(input).controller!.text, isEmpty);
        await tester.enterText(input, entry.value);
        await tester.pumpAndSettle();
      }
      expect(footnote, findsOneWidget);
      final vk = find.byKey(const Key('card-vk'));
      await tester.enterText(vk, 'ю' * 500);
      await tap(tester, find.text('Добавить визитку'));
      expect(find.textContaining('превышен лимит'), findsOneWidget);
      await tester.enterText(vk, contacts[ContactService.vk]!);
      await tap(tester, find.text('Добавить визитку'));
      CardFields saved() =>
          tester.widget<CardFace>(find.byType(CardFace)).card.fields;
      expect(saved().socialProfile, '1:@olga.studio,5:https://vk.com/olga');
      expect(saved().messenger, '1:@olga_tg,2:+7 000 111-22-33');
      await tap(tester, wallet);
      for (final entry in contacts.entries) {
        expect(find.text(entry.key.label), findsOneWidget);
        expect(find.text(entry.value), findsOneWidget);
      }
      expect(footnote, findsOneWidget);
      await tap(tester, find.text('Редактировать'));
      for (final service in contacts.keys) {
        await tap(tester, find.byTooltip('Убрать поле «${service.label}»'));
      }
      expect(footnote, findsNothing);
      await tap(tester, find.text('Сохранить изменения'));
      await tap(tester, back);
      expect(saved().socialProfile, isEmpty);
      expect(saved().messenger, isEmpty);
    },
  );

  testWidgets('additional contacts can be added, corrected and removed', (
    tester,
  ) async {
    await showCards(tester, size: const Size(320, 568));
    await tap(tester, find.byTooltip('Добавить визитку'));
    await tester.enterText(name, 'Ольга');
    await tester.pumpAndSettle();
    final save = find.text('Добавить визитку');
    const values = {
      'url': 'https://studio.example',
      'address': 'Казань, ул. Садовая, 7',
      'birthday': '29.02.2000',
      'social-profile': '@studio',
      'messenger': 'Telegram @olga',
      'notes': 'Презентация\nОтправить макет',
    };
    for (final entry in values.entries) {
      if (entry.key != 'notes') {
        await tap(tester, find.byKey(Key('add-${entry.key}')));
        if (entry.key == 'social-profile') {
          await tap(tester, find.text('Другая соцсеть'));
        }
        if (entry.key == 'messenger') {
          await tap(tester, find.text('Другой мессенджер'));
        }
      }
      final field = find.byKey(Key('card-${entry.key}'));
      await tester.enterText(field, entry.value);
      await tester.pumpAndSettle();
    }
    final birthday = find.byKey(const Key('card-birthday'));
    await tester.enterText(birthday, '29.02.2025');
    await tap(tester, save);
    expect(find.text('Введите корректную дату'), findsOneWidget);
    expect(find.text('29.02.2025'), findsOneWidget);
    await tester.enterText(birthday, '29.02.2000');
    await tap(tester, find.byTooltip('Выбрать дату'));
    expect(find.byType(DatePickerDialog), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tap(tester, save);
    await tap(tester, wallet);
    for (final value in values.values) {
      expect(find.text(value), findsOneWidget);
    }
    await tap(tester, find.text('Редактировать'));
    await tap(tester, find.byTooltip('Убрать поле «День рождения»'));
    expect(find.text('Добавить день рождения'), findsOneWidget);
    await tap(tester, back);
    await tap(tester, find.text('Остаться'));
    await tap(tester, find.text('Сохранить изменения'));
    expect(find.text('29.02.2000'), findsNothing);
    expect(find.text(values['notes']!), findsOneWidget);
    await tap(tester, back);
    await tap(tester, find.byTooltip('Поиск визиток'));
    await tester.enterText(search, 'Казань макет');
    await tester.pumpAndSettle();
    expect(find.widgetWithText(ListTile, 'Ольга'), findsOneWidget);
  });

  testWidgets(
    'saving stays reachable above the keyboard and inside a short viewport',
    (tester) async {
      await showCards(tester);
      await tap(tester, find.byTooltip('Добавить визитку'));
      final save = find.text('Добавить визитку');
      await tester.enterText(name, 'Ольга Соколова');
      tester.view.viewInsets = const FakeViewPadding(bottom: 312);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpAndSettle();
      expect(save.hitTestable(), findsOneWidget);
      expect(tester.getBottomLeft(save).dy, lessThan(844 - 312));
      tester.view.physicalSize = const Size(568, 320);
      tester.view.viewInsets = const FakeViewPadding(bottom: 152);
      await tester.pumpAndSettle();
      await tap(tester, save);
      tester.view.resetViewInsets();
      tester.view.physicalSize = const Size(390, 844);
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: wallet, matching: find.text('Ольга Соколова')),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'narrow search with enlarged text can open and return from a card',
    (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await showCards(tester, size: const Size(320, 568));
      await tap(tester, find.byTooltip('Поиск визиток'));
      await tester.enterText(search, 'ветров');
      await tester.pumpAndSettle();
      await tap(tester, find.widgetWithText(ListTile, 'Даниил Ветров'));
      expect(find.text('Визитка'), findsOneWidget);
      await tap(tester, back);
      expect(find.text('ветров'), findsOneWidget);
    },
  );

  testWidgets('the selected card exposes reordering without a drag', (
    tester,
  ) async {
    await showCards(tester);
    final first = find.descendant(
      of: wallet,
      matching: find.text('Алиса Морозова'),
    );
    final node = tester.getSemantics(first);
    final actions = node.getSemanticsData().customSemanticsActionIds!;
    expect(actions, hasLength(1));
    expect(
      CustomSemanticsAction.getAction(actions.single)?.label,
      'Поменять местами со следующей визиткой',
    );
    node.owner!.performAction(
      node.id,
      SemanticsAction.customAction,
      actions.single,
    );
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: wallet, matching: find.text('Даниил Ветров')),
      findsOneWidget,
    );
    expect(find.text('1 из ${DemoApi.seedCount}'), findsOneWidget);
  });

  testWidgets('primary controls have accessible labels and touch targets', (
    tester,
  ) async {
    await showCards(tester);
    Future<void> checkControls() async {
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    }

    await checkControls();
    await tap(tester, find.byTooltip('Поиск визиток'));
    await checkControls();
    await tap(tester, find.widgetWithText(ListTile, 'Даниил Ветров'));
    await checkControls();
    await tap(tester, find.text('Редактировать'));
    await checkControls();
  });

  testWidgets('small phones show the deck arrows and list controls together', (
    tester,
  ) async {
    await showCards(tester, size: const Size(320, 568));
    final next = find.byTooltip('Следующая визитка');
    final filters = find.byTooltip('Фильтры');
    expect(next.hitTestable(), findsOneWidget);
    expect(filters.hitTestable(), findsOneWidget);
    await tester.tap(find.byTooltip('Предыдущая визитка'));
    await tester.pumpAndSettle();
    expect(wallet, findsOneWidget);
    tester.platformDispatcher.textScaleFactorTestValue = 1.65;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpAndSettle();
    expect(next.hitTestable(), findsOneWidget);
  });

  testWidgets('wide screens align the header and group the bottom tabs', (
    tester,
  ) async {
    await showCards(tester, size: const Size(1920, 1000));
    final add = find.ancestor(
      of: find.text('Добавить визитку'),
      matching: find.bySubtype<FilledButton>(),
    );
    final tabs = find.byType(NavigationBar);
    for (final width in [1920.0, 1024.0]) {
      tester.view.physicalSize = Size(width, 1000);
      await tester.pumpAndSettle();
      final margin = tester.getTopLeft(find.byType(PageHeading)).dx;
      expect(tester.getTopLeft(find.byType(BrandMark)).dx, margin);
      expect(tester.getTopRight(add).dx, width - margin);
      expect(tester.getCenter(tabs).dx, width / 2);
      expect(tester.getSize(tabs).width, lessThan(width - 2 * margin));

      await tap(tester, find.byTooltip('Поиск визиток'));
      expect(tester.getTopLeft(find.byType(BackButton)).dx, margin);
      expect(tester.getTopRight(add).dx, width - margin);
      await tap(tester, back);
    }

    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpAndSettle();
    expect(tester.getSize(tabs).width, 390);
    expect(find.byTooltip('Добавить визитку').hitTestable(), findsOneWidget);
  });

  testWidgets('desktop card actions stay within the contact column', (
    tester,
  ) async {
    await showCards(tester, size: const Size(1920, 1000));
    final edit = find.ancestor(
      of: find.text('Редактировать'),
      matching: find.bySubtype<FilledButton>(),
    );
    void checkLayout(String title) {
      final card = tester.getRect(find.byType(Panel).first);
      expect(tester.getCenter(find.text(title)).dx, card.center.dx);
      expect(tester.getCenter(back).dx, greaterThan(card.left));
      final qr = find.byTooltip('Показать QR-код');
      expect(tester.getCenter(qr).dx, lessThan(card.right));
      expect(tester.getCenter(edit).dx, card.center.dx);
      expect(tester.getSize(edit).width, lessThan(card.width));
    }

    await tap(tester, wallet);
    checkLayout('Визитка');
    expect(
      find.byTooltip('Добавить в избранное').hitTestable(),
      findsOneWidget,
    );
    await tap(tester, back);
    await tap(tester, find.text('Профиль'));
    await tap(tester, find.byKey(const Key('profile-card')));
    checkLayout('Моя визитка');
    expect(find.byTooltip('Добавить в избранное'), findsNothing);

    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpAndSettle();
    expect(
      tester.getSize(edit).width,
      tester.getSize(find.byType(Panel).first).width,
    );
  });

  testWidgets('duplicate search keeps Back near the empty state on desktop', (
    tester,
  ) async {
    await showCards(tester, size: const Size(1920, 1000));
    await tap(tester, find.byTooltip('Действия с визитками'));
    await tap(tester, find.text('Поиск дубликатов'));
    expect(find.text('Дубликаты не найдены'), findsOneWidget);
    expect(tester.getCenter(find.text('Поиск дубликатов')).dx, 960);
    expect(tester.getTopLeft(find.byType(BackButton)).dx, 680);

    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpAndSettle();
    expect(tester.getCenter(find.byType(BackButton)).dx, kToolbarHeight / 2);
    await tap(tester, back);
    expect(wallet, findsOneWidget);
  });

  testWidgets(
    'duplicate results, comparison and editor share desktop margins',
    (tester) async {
      await showCards(
        tester,
        size: const Size(1280, 800),
        extra: const CardFields(fullName: 'Аня', phone: '1234567890'),
      );
      await tap(tester, find.byTooltip('Действия с визитками'));
      await tap(tester, find.text('Поиск дубликатов'));
      final column = tester.getRect(find.byType(Panel).first);
      final arrow = find.byType(BackButton);
      expect(tester.getTopLeft(arrow).dx, column.left);
      await tap(tester, find.text('Сравнить визитки'));
      void checkActions(String label) {
        final action = find.widgetWithText(FilledButton, label);
        expect(tester.getTopLeft(arrow).dx, column.left);
        expect(tester.getCenter(action).dx, column.center.dx);
        expect(tester.getSize(action).width, lessThan(column.width));
      }

      checkActions('Объединить визитки');
      await tap(tester, back);
      await tap(tester, back);
      await tap(tester, find.text('Добавить визитку'));
      checkActions('Добавить визитку');
    },
  );

  for (final size in [const Size(390, 844), const Size(1140, 800)]) {
    testWidgets('wheel and trackpad over the wallet only turn cards at $size', (
      tester,
    ) async {
      await showCards(tester, size: size);
      final top = tester.getTopLeft(wallet);
      final center = tester.getCenter(wallet);
      final counter = tester.getCenter(find.text('1 из ${DemoApi.seedCount}'));
      Future<void> scroll(Offset position, double dy) async {
        await tester.sendEventToBinding(
          PointerScrollEvent(position: position, scrollDelta: Offset(0, dy)),
        );
        await tester.pump(const Duration(milliseconds: 16));
      }

      // One wheel notch, then a stream of smaller browser trackpad events.
      await scroll(center, 120);
      await tester.pumpAndSettle();
      expect(find.text('2 из ${DemoApi.seedCount}'), findsOneWidget);
      for (var i = 0; i < 40; i++) {
        await scroll(counter, 4);
      }
      await tester.pumpAndSettle();
      expect(find.text('3 из ${DemoApi.seedCount}'), findsOneWidget);
      await scroll(center, -120);
      await tester.pumpAndSettle();
      expect(find.text('2 из ${DemoApi.seedCount}'), findsOneWidget);

      // Native trackpads pan the content in the opposite direction to scroll.
      for (final (position, direction) in [(center, 1), (counter, -1)]) {
        final gesture = await tester.createGesture(
          kind: PointerDeviceKind.trackpad,
        );
        await gesture.panZoomStart(position);
        for (var i = 1; i <= 6; i++) {
          await gesture.panZoomUpdate(
            position,
            pan: Offset(0, -30.0 * direction * i),
          );
          await tester.pump(const Duration(milliseconds: 16));
        }
        await gesture.panZoomEnd();
        await tester.pumpAndSettle();
        expect(
          find.text('${direction == 1 ? 3 : 2} из ${DemoApi.seedCount}'),
          findsOneWidget,
        );
      }
      expect(tester.getTopLeft(wallet), top);
      expect(
        find.widgetWithText(ListTile, 'Алиса Морозова').hitTestable(),
        findsOneWidget,
      );
    });
  }

  testWidgets('a second flick can start during the first trackpad glide', (
    tester,
  ) async {
    await showCards(tester, size: const Size(1140, 800));
    final center = tester.getCenter(wallet);
    final start = tester.binding.clock.now();
    Future<void> scroll(double dy, {int interval = 16}) async {
      await tester.sendEventToBinding(
        PointerScrollEvent(
          timeStamp: tester.binding.clock.now().difference(start),
          position: center,
          scrollDelta: Offset(0, dy),
        ),
      );
      await tester.pump(Duration(milliseconds: interval));
    }

    // Two acceleration peaks, with no idle gap between them.
    for (final direction in [1.0, -1.0]) {
      for (var flick = 1; flick <= 2; flick++) {
        for (final dy in [3, 10, 23, 35, 29, 21, 17, 12, 8, 6, 4, 3]) {
          await scroll(direction * dy);
        }
        final index = direction > 0 ? 1 + flick : 3 - flick;
        expect(find.text('$index из ${DemoApi.seedCount}'), findsOneWidget);
      }
      for (var i = 0; i < 50; i++) {
        await scroll(direction * 2);
      }
      await tester.pumpAndSettle();
      expect(
        find.text('${direction > 0 ? 3 : 1} из ${DemoApi.seedCount}'),
        findsOneWidget,
      );
    }

    // Two short flicks with a 56 ms gap and two separate wheel notches.
    for (var i = 0; i < 2; i++) {
      await scroll(5);
      await scroll(8, interval: 56);
    }
    await scroll(100, interval: 64);
    await scroll(100);
    await tester.pumpAndSettle();
    expect(find.text('5 из ${DemoApi.seedCount}'), findsOneWidget);

    // A slow browser may deliver samples of a single glide 50 ms apart.
    for (final dy in [3.0, 10.0, 23.0, 58.0, 29.0, 16.0, 8.0, 4.0, 2.0]) {
      await scroll(dy, interval: 50);
    }
    await tester.pumpAndSettle();
    expect(find.text('6 из ${DemoApi.seedCount}'), findsOneWidget);
  });

  testWidgets('only contact rows scroll in the wide layout', (tester) async {
    await showCards(tester, size: const Size(1140, 800));
    final fixed = [
      find.byType(PageHeading),
      find.text('Стопки'),
      wallet,
      find.text('Все визитки'),
      find.byTooltip('Сортировка'),
      find.byTooltip('Фильтры'),
    ];
    final original = fixed.map(tester.getRect).toList();
    final first = find.widgetWithText(ListTile, 'Алиса Морозова');
    expect(first.hitTestable(), findsOneWidget);
    await tester.drag(find.byType(ListTile).at(4), const Offset(0, -600));
    await tester.pumpAndSettle();
    expect(first.hitTestable(), findsNothing);
    await tester.sendEventToBinding(
      PointerScrollEvent(
        position: tester.getCenter(wallet),
        scrollDelta: const Offset(0, -800),
      ),
    );
    await tester.pumpAndSettle();
    expect(first.hitTestable(), findsNothing);
    expect(find.text('1 из ${DemoApi.seedCount}'), findsOneWidget);
    await tester.sendEventToBinding(
      PointerScrollEvent(
        position: tester.getCenter(find.byType(PageHeading)),
        scrollDelta: const Offset(0, -800),
      ),
    );
    await tester.pumpAndSettle();
    expect(first.hitTestable(), findsOneWidget);
    await tester.sendEventToBinding(
      PointerScrollEvent(
        position: tester.getCenter(first),
        scrollDelta: const Offset(0, 340),
      ),
    );
    await tester.pumpAndSettle();
    expect(first.hitTestable(), findsNothing);
    for (final (i, element) in fixed.indexed) {
      expect(tester.getRect(element), original[i], reason: element.toString());
    }
    expect(find.byTooltip('Фильтры').hitTestable(), findsOneWidget);
    await tester.tap(find.byTooltip('Следующая визитка'));
    await tester.pumpAndSettle();
    expect(
      find.text('2 из ${DemoApi.seedCount}').hitTestable(),
      findsOneWidget,
    );
  });

  testWidgets('a short desktop window keeps the filter actions reachable', (
    tester,
  ) async {
    await showCards(tester, size: const Size(960, 510));
    final filters = find.byTooltip('Фильтры');
    final original = tester.getRect(filters);
    await tester.tap(filters);
    await tester.pumpAndSettle();
    final show = find.text('Показать ${DemoApi.seedCount} визитку');
    await tester.ensureVisible(show);
    await tester.pumpAndSettle();
    expect(tester.getRect(filters), original);
    expect(find.byTooltip('Следующая визитка').hitTestable(), findsOneWidget);
    await tester.tap(show);
    await tester.pumpAndSettle();
    expect(find.byType(ListTile).first.hitTestable(), findsOneWidget);
  });

  testWidgets('Next skips buttons and visits only the visible contact fields', (
    tester,
  ) async {
    await showCards(tester);
    await tap(tester, find.byTooltip('Добавить визитку'));
    await tap(tester, find.byKey(const Key('add-address')));
    await tap(tester, find.byKey(const Key('add-messenger')));
    await tap(tester, find.byKey(const ValueKey(ContactService.telegram)));
    await tester.enterText(
      find.byKey(const Key('card-email')),
      'name@example.test',
    );
    for (final id in ['address', 'telegram', 'notes']) {
      await tester.testTextInput.receiveAction(TextInputAction.next);
      await tester.pumpAndSettle();
      final field = find.descendant(
        of: find.byKey(Key('card-$id')),
        matching: find.byType(TextField),
      );
      expect(tester.widget<TextField>(field).focusNode!.hasFocus, isTrue);
    }
  });

  testWidgets('Next skips visibility buttons when changing a password', (
    tester,
  ) async {
    await showCards(tester);
    await tap(tester, find.text('Профиль'));
    await tap(tester, find.text('Сменить пароль'));
    for (final (current, next) in [
      ('current-password', 'recovery-password'),
      ('recovery-password', 'recovery-repeat'),
    ]) {
      await tester.enterText(find.byKey(Key(current)), 'example-password');
      await tester.testTextInput.receiveAction(TextInputAction.next);
      await tester.pumpAndSettle();
      final input = find.descendant(
        of: find.byKey(Key(next)),
        matching: find.byType(TextField),
      );
      expect(tester.widget<TextField>(input).focusNode!.hasFocus, isTrue);
    }
  });

  testWidgets('search shows service names without storage IDs', (tester) async {
    await showCards(
      tester,
      extra: const CardFields(
        fullName: 'Ольга',
        messenger: '1:@olya,2:+123,4:fox_15',
      ),
    );
    await tap(tester, find.byTooltip('Поиск визиток'));
    await tester.enterText(search, 'wechat');
    await tester.pumpAndSettle();
    expect(find.text('WeChat fox_15', findRichText: true), findsOneWidget);
    expect(find.textContaining('1:@olya'), findsNothing);
    expect(find.textContaining('Компания Meta признана'), findsNothing);
    await tester.enterText(search, 'whatsapp');
    await tester.pumpAndSettle();
    expect(find.text('WhatsApp* +123', findRichText: true), findsOneWidget);
    expect(find.textContaining('Компания Meta признана'), findsOneWidget);
  });

  testWidgets('search matches contact fields and keeps the selected card', (
    tester,
  ) async {
    await showCards(tester, extra: const CardFields(fullName: 'Алёна Ли'));
    await tap(tester, find.byTooltip('Поиск визиток'));
    expect(tester.widget<TextField>(search).focusNode!.hasFocus, isTrue);
    for (final (query, expected) in [
      ('  АЛЕНА ', 'Алёна Ли'),
      ('архит МОДУЛЬ', 'Максим Орлов'),
      ('dan@orbita', 'Даниил Ветров'),
      ('+79991234567', 'Даниил Ветров'),
    ]) {
      await tester.enterText(search, query);
      await tester.pumpAndSettle();
      expect(find.byType(ListTile), findsOneWidget);
      expect(find.widgetWithText(ListTile, expected), findsOneWidget);
    }
    await tap(tester, find.byType(ListTile));
    expect(find.text('Визитка'), findsOneWidget);
    await tap(tester, back);
    expect(find.text('+79991234567'), findsOneWidget);
    await tester.enterText(search, 'несуществующая компания');
    await tester.pumpAndSettle();
    expect(find.text('Ничего не найдено'), findsOneWidget);
    await tap(tester, find.byTooltip('Очистить поиск'));
    expect(
      tester.widget<CardList>(find.byType(CardList)).cards,
      hasLength(DemoApi.seedCount + 1),
    );
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: wallet, matching: find.text('Даниил Ветров')),
      findsOneWidget,
    );
    expect(find.text('3 из ${DemoApi.seedCount + 1}'), findsOneWidget);
  });

  testWidgets('search highlights the original spelling and formatted number', (
    tester,
  ) async {
    await showCards(
      tester,
      extra: const CardFields(fullName: 'Алёна Ли', phone: '+1 (202) 555-0199'),
    );
    await tap(tester, find.byTooltip('Поиск визиток'));
    Future<void> check(String query, String value, String match) async {
      await tester.enterText(search, query);
      await tester.pumpAndSettle();
      final text = tester.widget<Text>(find.text(value));
      expect(text.semanticsLabel, value);
      final span = text.textSpan! as TextSpan;
      final emphasis = span.children!.whereType<TextSpan>().where(
        (s) => s.style != null,
      );
      expect(emphasis.single.text, match);
    }

    await check('АЛЕНА', 'Алёна Ли', 'Алёна');
    await check('2025550199', '+1 (202) 555-0199', '202) 555-0199');
  });

  testWidgets(
    'copy uses the displayed value and keeps text selectable on failure',
    (tester) async {
      await showCards(tester);
      final writes = <String>[];
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          writes.add(call.arguments['text'] as String);
          if (writes.length == 2) throw PlatformException(code: 'denied');
        }
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      await tap(tester, find.byTooltip('Следующая визитка'));
      await tap(tester, wallet);
      await tap(tester, find.byTooltip('Скопировать телефон'));
      expect(writes, ['+7 (999) 123-45-67']);
      expect(find.text('Скопировано'), findsOneWidget);
      await tap(tester, find.byTooltip('Скопировать почту'));
      expect(writes.last, 'dan@orbita.example');
      expect(find.textContaining('Не удалось скопировать'), findsOneWidget);
      expect(
        find.widgetWithText(SelectableText, 'dan@orbita.example'),
        findsOneWidget,
      );
    },
  );

  testWidgets('back only prompts when edits would be lost', (tester) async {
    await showCards(tester);
    await tap(tester, wallet);
    await tap(tester, find.text('Редактировать'));
    await tester.enterText(company, 'Бюро');
    await tester.pump();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Выйти без сохранения?'), findsOneWidget);
    await tap(tester, find.text('Остаться'));
    expect(find.text('Бюро'), findsOneWidget);
    await tester.enterText(company, 'Форма ');
    await tester.pump();
    await tap(tester, back);
    expect(find.text('Визитка'), findsOneWidget);
    await tap(tester, back);
    await tap(tester, find.byTooltip('Добавить визитку'));
    await tester.enterText(name, 'Черновик');
    await tester.pump();
    await tap(tester, back);
    await tap(tester, find.text('Не сохранять'));
    expect(find.text('1 из ${DemoApi.seedCount}'), findsOneWidget);
    expect(find.text('Черновик'), findsNothing);
  });

  testWidgets(
    'a failed submit reveals the first invalid field on a short screen',
    (tester) async {
      await showCards(tester, size: const Size(320, 568));
      await tap(tester, find.byTooltip('Добавить визитку'));
      await tester.enterText(company, 'Пример');
      await tester.pumpAndSettle();
      expect(find.text('Введите имя'), findsNothing);
      await tap(tester, find.text('Добавить визитку'));
      expect(find.text('Введите имя').hitTestable(), findsOneWidget);
      final field = find.descendant(of: name, matching: find.byType(TextField));
      expect(tester.widget<TextField>(field).focusNode!.hasFocus, isTrue);
      await tester.enterText(name, 'Татьяна');
      await tester.pumpAndSettle();
      expect(find.text('Введите имя'), findsNothing);
    },
  );
}
