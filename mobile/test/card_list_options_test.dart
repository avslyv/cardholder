import 'package:flutter_test/flutter_test.dart';
import 'package:kartholder/app.dart';
import 'package:kartholder/data/cardholder_api.dart';
import 'package:kartholder/data/demo_api.dart';
import 'package:kartholder/data/session_store.dart';
import 'package:kartholder/features/holder/card_list_options.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('kind filter is independent of employer and sorting uses the title', () {
    const cards = [
      ContactCard(
        id: '1',
        fields: CardFields(fullName: 'Анна', company: 'Север'),
      ),
      ContactCard(
        id: '2',
        fields: CardFields(kind: CardKind.company, company: 'Север'),
      ),
      ContactCard(
        id: '3',
        fields: CardFields(
          kind: CardKind.company,
          company: 'Бюро',
          fullName: 'Яна',
          phone: '1',
        ),
      ),
    ];
    final options = const CardListOptions()
        .withKind(CardKind.company)
        .sortBy(CardOrder.name);
    expect(options.apply(cards).map((c) => c.id), ['3', '2']);
    expect(options.withFilters({CardFilter.phone}).apply(cards).single.id, '3');
    expect(options.withKind(CardKind.person).apply(cards).single.id, '1');
    expect(options.clearFilters().apply(cards).map((c) => c.id), [
      '1',
      '3',
      '2',
    ]);
  });

  test(
    'sorting is reversible and never mutates the wallet or invents dates',
    () {
      final cards = [
        ContactCard(
          id: 'a',
          fields: const CardFields(fullName: 'Ёлка', phone: '1'),
          createdAt: DateTime.utc(2025, 5),
          updatedAt: DateTime.utc(2025, 7),
        ),
        ContactCard(
          id: 'b',
          fields: const CardFields(
            fullName: 'анна',
            email: 'a@a.ru',
            phone: '2',
          ),
          createdAt: DateTime.utc(2025, 6),
          updatedAt: DateTime.utc(2025, 6),
        ),
        const ContactCard(
          id: 'c',
          fields: CardFields(fullName: 'Юлия'),
        ),
      ];
      const options = CardListOptions();
      String ids(CardListOptions settings) =>
          settings.apply(cards).map((card) => card.id).join();
      expect(ids(options.sortBy(CardOrder.name)), 'bac');
      expect(ids(options.sortBy(CardOrder.name).reversed()), 'cab');
      expect(ids(options.sortBy(CardOrder.created)), 'bac');
      expect(ids(options.sortBy(CardOrder.created).reversed()), 'abc');
      expect(ids(options.sortBy(CardOrder.updated)), 'abc');
      expect(ids(options.sortBy(CardOrder.updated).reversed()), 'bac');
      expect(
        ids(options.withFilters({CardFilter.email, CardFilter.phone})),
        'b',
      );
      expect(ids(options.withFilters({CardFilter.position})), isEmpty);
      expect(ids(options), 'abc');
    },
  );

  testWidgets(
    'sorting keeps selection by ID, filters work in search and can be reset',
    (tester) async {
      tester.view.physicalSize = const Size(1140, 1320);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final api = DemoApi();
      final store = MemorySessionStore();
      final session = await api.login(DemoApi.email, DemoApi.password);
      // Keep all four rows visible so we can assert their exact order.
      for (final card in (await api.listCards(session)).skip(4)) {
        await api.deleteCard(session, card.id);
      }
      await store.write(session);
      await tester.pumpWidget(
        CardholderApp(api: api, store: store, demo: true),
      );
      await tester.pumpAndSettle();

      Future<void> tap(Finder target) async {
        await tester.tap(target);
        await tester.pumpAndSettle();
      }

      List<String> names() => tester
          .widgetList<ListTile>(find.byType(ListTile))
          .map((tile) => (tile.title! as Text).data!)
          .toList();
      final original = names();
      final sort = find.byTooltip('Сортировка');
      final reorder = find.byTooltip('Изменить порядок визиток');
      expect(reorder, findsOneWidget);
      await tap(sort);
      await tap(
        find.widgetWithText(CheckedPopupMenuItem<CardOrder>, 'По алфавиту'),
      );
      expect(names(), [
        'Алиса Морозова',
        'Вера Ким',
        'Даниил Ветров',
        'Максим Орлов',
      ]);
      expect(reorder, findsNothing);
      await tap(find.text('По алфавиту, от А до Я'));
      expect(names().first, 'Максим Орлов');
      expect(
        tester.widget<ListTile>(find.byType(ListTile).last).selected,
        isTrue,
      );
      await tap(sort);
      await tap(
        find.widgetWithText(
          CheckedPopupMenuItem<CardOrder>,
          'По дате обновления',
        ),
      );
      expect(names().first, 'Даниил Ветров');
      await tap(find.byTooltip('Фильтры'));
      await tap(find.widgetWithText(ChoiceChip, 'Компании'));
      expect(names(), isEmpty);
      await tap(find.widgetWithText(ChoiceChip, 'Люди'));
      expect(names(), hasLength(4));
      await tap(find.widgetWithText(FilterChip, 'Телефон'));
      expect(names(), ['Даниил Ветров', 'Максим Орлов']);
      await tap(find.byTooltip('Поиск визиток'));
      expect(reorder, findsNothing);
      await tester.enterText(find.byKey(const Key('card-search')), 'Форма');
      await tester.pumpAndSettle();
      expect(names(), isEmpty);
      await tap(find.text('Сбросить фильтры'));
      expect(names(), ['Алиса Морозова']);
      await tap(find.byTooltip('Назад'));
      await tap(sort);
      await tap(
        find.widgetWithText(CheckedPopupMenuItem<CardOrder>, 'Как в стопке'),
      );
      expect(names(), original);
      expect(reorder, findsOneWidget);
      await tap(find.byTooltip('Фильтры'));
      await tap(find.widgetWithText(FilterChip, 'Телефон'));
      expect(reorder, findsNothing);
      await tap(find.text('Сбросить'));
      expect(reorder, findsOneWidget);
    },
  );
}
