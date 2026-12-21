import 'package:flutter_test/flutter_test.dart';
import 'package:kartholder/data/cardholder_api.dart';
import 'package:kartholder/features/holder/card_list.dart';
import 'package:kartholder/features/holder/card_list_options.dart';
import 'package:kartholder/ui/theme.dart';
import 'package:material_ui/material_ui.dart';

const byName = CardListOptions(order: CardOrder.name);
const letterLabel = 'Перейти к разделу ';

Finder letter(String value) => find.bySemanticsLabel('$letterLabel$value');

String selectedLetter(WidgetTester tester) {
  final markers = tester.widgetList<Semantics>(
    find.bySemanticsLabel(RegExp(letterLabel)),
  );
  final selected = markers.singleWhere((w) => w.properties.selected == true);
  return selected.properties.label!.substring(letterLabel.length);
}

Widget holder(
  List<ContactCard> cards, {
  CardListOptions options = byName,
  bool search = false,
}) => MaterialApp(
  theme: Kit.theme,
  home: Scaffold(
    body: CustomScrollView(
      slivers: [
        if (search) const PinnedHeaderSliver(child: SizedBox(height: 84)),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          sliver: CardList(
            cards: cards,
            options: options,
            onOptionsChanged: (_) {},
            onOpen: (_) => fail('Index gestures must not open a contact'),
          ),
        ),
      ],
    ),
  ),
);

void main() {
  const initials = 'АБВДЕЖКЛМНОПРСТФЮЯ';
  final contacts = [
    for (final initial in initials.split(''))
      ContactCard(
        id: initial,
        fields: CardFields(fullName: '$initial 1'),
      ),
  ];

  testWidgets('scrolling to the bottom selects the last letter', (
    tester,
  ) async {
    await tester.pumpWidget(holder(contacts));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -3000));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('Я')).hitTestable(), findsOneWidget);
    expect(selectedLetter(tester), 'Я');
  });

  testWidgets('scrolling follows every group in both directions under search', (
    tester,
  ) async {
    await tester.pumpWidget(
      holder(contacts, options: byName.reversed(), search: true),
    );
    await tester.pumpAndSettle();
    final position = tester
        .state<ScrollableState>(find.byType(Scrollable))
        .position;
    for (final down in [true, false]) {
      final visited = <String>[];
      for (var i = 0; i <= 60; i++) {
        final step = down ? i : 60 - i;
        position.jumpTo(position.maxScrollExtent * (step / 60));
        await tester.pumpAndSettle();
        final selected = selectedLetter(tester);
        if (visited.isEmpty || visited.last != selected) visited.add(selected);
        expect(find.byKey(ValueKey(selected)).hitTestable(), findsOneWidget);
      }
      expect(
        visited.join(),
        down ? initials.split('').reversed.join() : initials,
      );
    }
  });

  testWidgets('tapping late letters leaves room to scroll to the next one', (
    tester,
  ) async {
    await tester.pumpWidget(holder(contacts.skip(8).toList()));
    await tester.pumpAndSettle();
    final position = tester
        .state<ScrollableState>(find.byType(Scrollable))
        .position;
    expect(selectedLetter(tester), 'М');
    await tester.tap(letter('Ю'));
    await tester.pumpAndSettle();
    expect(selectedLetter(tester), 'Ю');
    expect(find.byKey(const ValueKey('Ю')).hitTestable(), findsOneWidget);
    expect(position.extentAfter, greaterThan(0));
    position.jumpTo(position.pixels + 2);
    await tester.pumpAndSettle();
    expect(selectedLetter(tester), 'Ю');
    await tester.tap(letter('Я'));
    await tester.pumpAndSettle();
    expect(selectedLetter(tester), 'Я');
    expect(position.extentAfter, 0);
  });

  testWidgets('a list that fits keeps the first or explicitly chosen letter', (
    tester,
  ) async {
    await tester.pumpWidget(holder(contacts.take(4).toList()));
    await tester.pumpAndSettle();
    expect(selectedLetter(tester), 'А');
    await tester.tap(letter('В'));
    await tester.pumpAndSettle();
    expect(selectedLetter(tester), 'В');
  });

  testWidgets('index follows visible titles, sort direction and filters', (
    tester,
  ) async {
    const cards = [
      ContactCard(
        id: '1',
        fields: CardFields(fullName: 'Ёлка'),
      ),
      ContactCard(
        id: '2',
        fields: CardFields(fullName: 'елена'),
      ),
      ContactCard(
        id: '3',
        fields: CardFields(
          fullName: 'Анна',
          company: 'Бюро',
          kind: CardKind.company,
        ),
      ),
      ContactCard(
        id: '4',
        fields: CardFields(fullName: 'Bob'),
      ),
      ContactCard(
        id: '5',
        fields: CardFields(fullName: '42'),
      ),
      ContactCard(
        id: '6',
        fields: CardFields(fullName: '🌿'),
      ),
    ];
    await tester.pumpWidget(holder(cards));
    await tester.pumpAndSettle();
    expect(letter('Е'), findsOneWidget);
    expect(letter('Ё'), findsNothing);
    expect(letter('А'), findsNothing);
    expect(letter('#'), findsOneWidget);
    expect(
      tester.getCenter(letter('B')).dy,
      lessThan(tester.getCenter(letter('Б')).dy),
    );
    await tester.pumpWidget(holder(cards, options: byName.reversed()));
    await tester.pumpAndSettle();
    expect(
      tester.getCenter(letter('Е')).dy,
      lessThan(tester.getCenter(letter('Б')).dy),
    );
    await tester.pumpWidget(
      holder(cards, options: byName.withKind(CardKind.person)),
    );
    await tester.pumpAndSettle();
    expect(letter('Б'), findsNothing);
    expect(letter('Е'), findsOneWidget);
    for (final options in [
      byName.withKind(CardKind.company),
      byName.withFilters({CardFilter.email}),
      byName.sortBy(CardOrder.created),
      const CardListOptions(),
    ]) {
      await tester.pumpWidget(holder(cards, options: options));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel(RegExp('Перейти к разделу')), findsNothing);
    }
  });

  for (final search in [false, true]) {
    testWidgets(
      'tap and drag reach variable-height groups, pinned search: $search',
      (tester) async {
        tester.view.physicalSize = const Size(320, 444);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);
        final cards = [
          for (final initial in 'АБВДЕЖКЛМНОПРСТФЯ'.split(''))
            for (int i = 0; i < (initial == 'Я' ? 1 : 8); i++)
              ContactCard(
                id: '$initial$i',
                fields: CardFields(
                  fullName: '$initial $i',
                  position: i.isEven ? '' : 'Длинное название должности',
                ),
              ),
        ];
        await tester.pumpWidget(holder(cards, search: search));
        await tester.pumpAndSettle();
        final top = search ? 84.0 : 0.0;
        await tester.tap(letter('М'));
        await tester.pumpAndSettle();
        expect(
          tester.getTopLeft(find.byKey(const ValueKey('М0'))).dy,
          closeTo(top, 1),
        );
        await tester.tap(letter('Я'));
        await tester.pumpAndSettle();
        expect(find.text('Я 0').hitTestable(), findsOneWidget);
        expect(letter('А').hitTestable(), findsOneWidget);
        await tester.tap(letter('А'));
        await tester.pumpAndSettle();
        expect(
          tester.getTopLeft(find.byKey(const ValueKey('А0'))).dy,
          closeTo(top, 1),
        );
        final drag = await tester.startGesture(tester.getCenter(letter('А')));
        await drag.moveTo(tester.getCenter(letter('В')));
        await tester.pumpAndSettle();
        await drag.moveTo(tester.getCenter(letter('П')));
        await tester.pumpAndSettle();
        await drag.up();
        await tester.pumpAndSettle();
        expect(
          tester.getTopLeft(find.byKey(const ValueKey('П0'))).dy,
          closeTo(top, 1),
        );
      },
    );
  }
}
