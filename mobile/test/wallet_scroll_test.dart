import 'package:flutter/gestures.dart'
    show PointerDeviceKind, PointerScrollEvent, PointerScrollInertiaCancelEvent;
import 'package:flutter_test/flutter_test.dart';
import 'package:kartholder/data/demo_seed.dart';
import 'package:kartholder/features/holder/card_face.dart';
import 'package:kartholder/features/holder/wallet_deck.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  final deck = find.byKey(const Key('wallet-deck'));
  final cards = DemoSeed.cards.take(9).toList();
  final selected = <int>[];

  Future<void> showDeck(WidgetTester tester, {int start = 0}) async {
    selected.clear();
    var index = start;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: StatefulBuilder(
              builder: (_, update) => WalletDeck(
                cards: cards,
                index: index,
                onSelect: (value) {
                  selected.add(value);
                  update(() => index = value);
                },
                onReorder: null,
                onOpen: (_) {},
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> scroll(
    WidgetTester tester,
    double dy, {
    bool trackpad = false,
  }) async {
    await tester.sendEventToBinding(
      PointerScrollEvent(
        kind: trackpad ? PointerDeviceKind.trackpad : PointerDeviceKind.mouse,
        position: tester.getCenter(deck),
        timeStamp: Duration(
          microseconds: tester.binding.clock.now().microsecondsSinceEpoch,
        ),
        scrollDelta: Offset(0, dy),
      ),
    );
    await tester.pump();
  }

  testWidgets('a stronger flick seats each card, then stops at the end', (
    tester,
  ) async {
    await showDeck(tester);
    await scroll(tester, 100);
    await tester.pumpAndSettle();
    expect(selected, [1]);
    await scroll(tester, 520);
    expect(selected, [1, 2]);
    final seated = <int>{};
    for (var frame = 0; frame < 60; frame++) {
      await tester.pump(const Duration(milliseconds: 16));
      final faces = tester.widgetList<CardFace>(find.byType(CardFace));
      if (faces.length == 1) seated.add(cards.indexOf(faces.single.card));
    }
    expect(selected, [1, 2, 3, 4]);
    expect(seated, containsAllInOrder([2, 3, 4]));
    await scroll(tester, 2000);
    await tester.pumpAndSettle();
    expect(selected, [1, 2, 3, 4, 5, 6, 7, 8]);
    expect(find.byType(CardEdge), findsNothing);
    selected.clear();
    await scroll(tester, -2000);
    await tester.pumpAndSettle();
    expect(selected, [7, 6, 5, 4, 3, 2]);
  });

  testWidgets('equal travel turns more cards at higher speed', (tester) async {
    await showDeck(tester);
    for (final interval in [32, 8]) {
      for (var i = 0; i < 10; i++) {
        await scroll(tester, 20);
        await tester.pump(Duration(milliseconds: interval));
      }
      await tester.pumpAndSettle();
      expect(selected.length, interval == 32 ? 1 : 2);
      selected.clear();
    }
  });

  testWidgets('a light reversal brakes, a full reversal steps back', (
    tester,
  ) async {
    await showDeck(tester);
    await scroll(tester, 1500);
    await tester.pump(const Duration(milliseconds: 70));
    await scroll(tester, -3);
    await tester.pumpAndSettle();
    expect(selected, [1]);
    await scroll(tester, 1500);
    await tester.pump(const Duration(milliseconds: 70));
    await scroll(tester, -100);
    await tester.pumpAndSettle();
    expect(selected, [1, 2, 1]);
  });

  for (final direction in [1, -1]) {
    testWidgets(
      'touching the trackpad stops on the visible face ($direction)',
      (tester) async {
        await showDeck(tester, start: 4);
        for (final elapsed in [24, 102]) {
          await scroll(tester, direction * 1500.0);
          await tester.pump(Duration(milliseconds: elapsed));
          expect(find.byType(CardFace), findsNWidgets(2));
          final visible = elapsed == 24 ? 4 : 4 + direction;
          expect(find.text('${visible + 1} из 9'), findsOneWidget);
          await tester.sendEventToBinding(
            PointerScrollInertiaCancelEvent(
              kind: PointerDeviceKind.trackpad,
              position: tester.getCenter(deck),
            ),
          );
          await tester.pump();
          expect(
            tester.widget<CardFace>(find.byType(CardFace)).card,
            cards[visible],
          );
          expect(find.text('${visible + 1} из 9'), findsOneWidget);
          await tester.pumpAndSettle();
          expect(selected.last, visible);
        }
        await scroll(tester, direction * 100.0);
        await tester.pumpAndSettle();
        expect(selected.last, 4 + 2 * direction);
      },
    );
  }

  testWidgets('a new trackpad contact stops the deck before any pan', (
    tester,
  ) async {
    await showDeck(tester);
    await scroll(tester, 1300);
    await tester.pump(const Duration(milliseconds: 100));
    final trackpad = await tester.createGesture(
      kind: PointerDeviceKind.trackpad,
    );
    await trackpad.panZoomStart(tester.getCenter(find.text('2 из 9')));
    await tester.pumpAndSettle();
    await trackpad.panZoomEnd();
    await tester.pumpAndSettle();
    expect(selected, [1]);
  });

  testWidgets('an interrupted trackpad stream stops on the last visible card', (
    tester,
  ) async {
    await showDeck(tester);
    const flick = <double>[8, 40, 120, 160, 140, 92, 70, 58, 43, 30];
    Future<void> glide(List<double> samples) async {
      for (final dy in samples) {
        await scroll(tester, dy, trackpad: true);
        await tester.pump(const Duration(milliseconds: 16));
      }
      await tester.pumpAndSettle();
    }

    await glide(flick);
    expect(selected.last, 1);
    expect(tester.widget<CardFace>(find.byType(CardFace)).card, cards[1]);

    // A natural glide tails off to tiny deltas and completes all turns.
    await glide([...flick, 16, 8, 3, 1]);
    expect(selected.last, 7);
  });

  testWidgets('the counter stays put while a trackpad stop is detected', (
    tester,
  ) async {
    await showDeck(tester);
    for (final dy in <double>[8, 40, 120, 160, 140, 92, 70]) {
      await scroll(tester, dy, trackpad: true);
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(find.text('1 из 9'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 20));
    expect(find.text('1 из 9'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(selected.last, 0);
    expect(find.text('1 из 9'), findsOneWidget);
  });

  testWidgets('a native trackpad fling turns several cards in order', (
    tester,
  ) async {
    await showDeck(tester);
    final trackpad = await tester.createGesture(
      kind: PointerDeviceKind.trackpad,
    );
    await trackpad.panZoomStart(tester.getCenter(deck));
    for (var i = 1; i <= 8; i++) {
      await trackpad.panZoomUpdate(
        tester.getCenter(deck),
        pan: Offset(0, -90.0 * i),
      );
      await tester.pump(const Duration(milliseconds: 16));
    }
    await trackpad.panZoomEnd();
    await tester.pumpAndSettle();
    expect(selected.length, inInclusiveRange(3, 6));
    expect(selected, List.generate(selected.length, (i) => i + 1));
  });

  testWidgets('reduced motion lands immediately and accepts the next flick', (
    tester,
  ) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await showDeck(tester);
    await scroll(tester, 520);
    expect(find.text('4 из 9'), findsOneWidget);
    await scroll(tester, -520);
    expect(find.text('1 из 9'), findsOneWidget);
    await tester.pumpAndSettle();
  });
}
