import 'package:flutter_test/flutter_test.dart';
import 'package:kartholder/app.dart';
import 'package:kartholder/data/cardholder_api.dart';
import 'package:kartholder/data/demo_api.dart';
import 'package:kartholder/data/session_store.dart';
import 'package:kartholder/features/holder/card_list.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('demo isolates memberships and deletes only links', () async {
    final api = DemoApi();
    final owner = await api.login(DemoApi.email, DemoApi.password);
    final other = await api.register('other@example.org', 'testPass!');
    final card = (await api.listCards(owner)).first;
    final favorites = (await api.listStacks(owner)).single;
    final work = await api.createStack(owner, '  Работа  ', cardId: card.id);
    final failure = throwsA(isA<ApiFailure>());
    await expectLater(api.renameStack(owner, favorites.id, 'Новое'), failure);
    await expectLater(api.deleteStack(owner, favorites.id), failure);
    await expectLater(api.createStack(owner, 'РАБОТА'), failure);
    await expectLater(
      api.createStack(other, 'Личное', cardId: card.id),
      failure,
    );
    await expectLater(api.deleteStack(other, work.id), failure);
    expect(await api.listStacks(other), hasLength(1));
    await api.setMembership(owner, favorites.id, card.id, present: true);
    await api.deleteStack(owner, work.id);
    expect((await api.listStacks(owner)).single.cardIds, {card.id});
    await api.deleteCard(owner, card.id);
    expect((await api.listStacks(owner)).single.cardIds, isEmpty);
  });

  testWidgets(
    'favorites and folder counts share the same right edge',
    (tester) async {
      final api = DemoApi();
      final session = await api.login(DemoApi.email, DemoApi.password);
      final store = MemorySessionStore();
      await store.write(session);
      final folder = await api.createStack(session, 'Работа');
      for (final card in (await api.listCards(session)).take(10)) {
        await api.setMembership(session, folder.id, card.id, present: true);
      }
      await tester.pumpWidget(
        CardholderApp(api: api, store: store, demo: true),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Выбрать или создать стопку'));
      await tester.pumpAndSettle();

      final sheet = find.byType(BottomSheet);
      double right(String count) => tester
          .getTopRight(find.descendant(of: sheet, matching: find.text(count)))
          .dx;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      for (final scale in [1.0, 2.0]) {
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        await tester.pumpAndSettle();
        expect(right('0'), right('10'));
      }
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.macOS,
      TargetPlatform.android,
    }),
  );

  testWidgets('a small phone can switch stacks with large text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final api = DemoApi();
    final session = await api.login(DemoApi.email, DemoApi.password);
    final store = MemorySessionStore();
    await store.write(session);
    final longName = 'Я' * 60;
    await api.createStack(session, longName);
    await tester.pumpWidget(CardholderApp(api: api, store: store, demo: true));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Избранное'));
    await tester.pumpAndSettle();
    expect(find.text('В избранном пока пусто'), findsOneWidget);
    await tester.tap(find.byTooltip('Выбрать или создать стопку'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text(longName),
      155,
      scrollable: find
          .descendant(
            of: find.byType(BottomSheet),
            matching: find.byType(Scrollable),
          )
          .last,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text(longName));
    await tester.pumpAndSettle();
    expect(find.text('В стопке пока нет визиток'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('reorder inside a stack maps nonadjacent cards to the wallet', (
    tester,
  ) async {
    final api = DemoApi();
    final session = await api.register('order@example.org', 'testPass!');
    final store = MemorySessionStore();
    await store.write(session);
    final fav = (await api.listStacks(session)).single;
    for (final name in ['Аня', 'Вера', 'Кирилл']) {
      final card = await api.createCard(session, CardFields(fullName: name));
      if (name != 'Вера') {
        await api.setMembership(session, fav.id, card.id, present: true);
      }
    }
    await tester.pumpWidget(CardholderApp(api: api, store: store, demo: true));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Избранное'));
    await tester.pumpAndSettle();
    await tester.longPress(find.byKey(const Key('wallet-deck')));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Переместить вправо'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<CardList>(find.byType(CardList))
          .cards
          .map((c) => c.fields.fullName),
      ['Аня', 'Кирилл'],
    );
    expect((await api.listCards(session)).map((c) => c.fields.fullName), [
      'Вера',
      'Аня',
      'Кирилл',
    ]);
  });

  for (final size in [const Size(390, 844), const Size(1140, 800)]) {
    testWidgets('star, file, find and remove without deleting at $size', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final api = DemoApi();
      final session = await api.register('owner@example.org', 'password!');
      final card = await api.createCard(
        session,
        const CardFields(fullName: 'Вера'),
      );
      await api.createCard(session, const CardFields(fullName: 'Алёна'));
      final store = MemorySessionStore();
      await store.write(session);
      await tester.pumpWidget(
        CardholderApp(api: api, store: store, demo: true),
      );
      await tester.pumpAndSettle();
      Future<void> tap(Finder finder) async {
        if (finder.hitTestable().evaluate().isEmpty) {
          await tester.ensureVisible(finder);
        }
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      final back = find.byTooltip('Назад');
      final field = find.byKey(const Key('stack-name'));
      final deck = find.byKey(const Key('wallet-deck'));
      List<String> visible() => tester
          .widget<CardList>(find.byType(CardList))
          .cards
          .map((e) => e.fields.fullName)
          .toList();
      await tap(find.text('Стопки'));
      await tap(find.text('Создать стопку'));
      await tester.enterText(field, 'Коллеги');
      await tap(find.text('Создать'));
      expect(find.text('В стопке пока нет визиток'), findsOneWidget);
      await tap(find.text('Все'));
      await tap(deck);
      await tap(find.byTooltip('Добавить в избранное'));
      await tap(find.text('Добавить в стопку'));
      await tap(find.text('Коллеги'));
      await tap(find.text('Создать стопку'));
      await tester.enterText(field, 'коллеги');
      await tap(find.text('Создать и добавить'));
      expect(find.text('Стопка с таким названием уже есть.'), findsOneWidget);
      await tester.enterText(field, 'Город');
      await tap(find.text('Создать и добавить'));
      expect(
        tester
            .widgetList<CheckboxListTile>(find.byType(CheckboxListTile))
            .where((tile) => tile.value == true),
        hasLength(3),
      );
      await tap(find.text('Готово'));
      await tap(back);
      await tap(find.text('Избранное'));
      expect(visible(), ['Алёна']);
      expect(find.text('1 из 1'), findsOneWidget);
      expect(find.byTooltip('Показать QR-код').hitTestable(), findsOneWidget);
      expect(find.byTooltip('Предыдущая визитка'), findsNothing);
      expect(find.byTooltip('Следующая визитка'), findsNothing);
      await tap(find.byTooltip('Поиск визиток'));
      await tester.enterText(find.byKey(const Key('card-search')), 'Вера');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      expect(find.text('Ничего не найдено'), findsOneWidget);
      await tap(back);
      await tap(deck);
      await tap(find.byTooltip('Убрать из избранного'));
      await tap(back);
      expect(find.text('В избранном пока пусто'), findsOneWidget);
      await tap(find.text('Стопки'));
      await tap(find.text('Коллеги'));
      expect(visible(), ['Алёна']);
      await tap(find.byTooltip('Выбрать или создать стопку'));
      await tap(find.byTooltip('Действия со стопкой «Коллеги»'));
      await tap(find.text('Переименовать'));
      await tester.enterText(field, 'Работа');
      await tap(find.text('Сохранить'));
      await tap(find.byTooltip('Действия со стопкой «Работа»'));
      await tap(find.text('Удалить стопку'));
      await tap(find.text('Удалить'));
      await tap(find.text('Готово'));
      expect(visible(), ['Алёна', 'Вера']);
      final city = (await api.listStacks(session)).last;
      expect(city.name, 'Город');
      await api.setMembership(session, city.id, card.id, present: true);
      await tap(find.byTooltip('Обновить визитки'));
      await tap(find.text('Стопки'));
      await tap(find.text('Город'));
      expect(visible(), ['Алёна', 'Вера']);
      expect(find.byTooltip('Предыдущая визитка'), findsOneWidget);
      expect(find.byTooltip('Следующая визитка'), findsOneWidget);
    });
  }
}
