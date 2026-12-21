import 'dart:ui' show PointerDeviceKind;

import 'package:flutter_test/flutter_test.dart';
import 'package:kartholder/app.dart';
import 'package:kartholder/data/demo_api.dart';
import 'package:kartholder/data/demo_seed.dart';
import 'package:kartholder/data/session_store.dart';
import 'package:kartholder/features/holder/card_details.dart';
import 'package:kartholder/features/holder/card_face.dart';
import 'package:kartholder/features/holder/wallet_deck.dart';
import 'package:kartholder/ui/shared.dart';
import 'package:material_ui/material_ui.dart';

Future<void> showHolder(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1140, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final api = DemoApi();
  final store = MemorySessionStore();
  await store.write(await api.login(DemoApi.email, DemoApi.password));
  await tester.pumpWidget(CardholderApp(api: api, store: store, demo: true));
  await tester.pumpAndSettle();
}

void main() {
  final wallet = find.byKey(const Key('wallet-deck'));
  final details = find.byType(CardDetails);
  final panel = find.ancestor(
    of: find.text('Добавить в стопку'),
    matching: find.byType(Panel),
  );

  final faces = find.descendant(of: wallet, matching: find.byType(Ink));
  final cards = find.descendant(of: wallet, matching: find.byType(CardFace));

  testWidgets('only real neighbours remain in the pocket during a QR lift', (
    tester,
  ) async {
    final stack = DemoSeed.cards.take(3).toList();
    var index = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: StatefulBuilder(
              builder: (_, update) => WalletDeck(
                cards: stack,
                index: index,
                onSelect: (value) => update(() => index = value),
                onReorder: null,
                onOpen: (_) {},
              ),
            ),
          ),
        ),
      ),
    );
    final edges = find.descendant(of: wallet, matching: find.byType(CardEdge));
    List<int> neighbours() => tester
        .widgetList<CardEdge>(edges)
        .map((edge) => stack.indexOf(edge.card))
        .toList();
    Future<void> tap(String label) async {
      await tester.tap(find.byTooltip(label));
      await tester.pumpAndSettle();
    }

    expect(neighbours(), [1]);
    await tap('Следующая визитка');
    expect(neighbours(), [2, 0]);
    final top = tester.getTopLeft(edges.first);
    final tucked = tester.getTopLeft(edges.last);
    final home = tester.getRect(cards);
    expect(top.dy, lessThan(home.top));
    expect(tucked.dy, inExclusiveRange(home.center.dy, home.bottom));

    await tester.tap(find.byTooltip('Показать QR-код'));
    await tester.pump();
    final flying = find.byType(CardFace);
    final mask = find
        .ancestor(of: flying, matching: find.byType(ClipPath))
        .first;
    final clip = tester.widget<ClipPath>(mask).clipper!.getClip(home.size);
    final rim = tester.getTopLeft(edges.last) - home.topLeft;
    // At the left, the tucked card starts just above the pocket. The flying
    // face must stay behind that edge when it leaves and when it returns.
    expect(clip.contains(Offset(24, rim.dy - 4)), isTrue);
    expect(clip.contains(Offset(24, rim.dy + 2)), isFalse);
    await tester.pump(const Duration(milliseconds: 170));
    expect(tester.widget<CardFace>(flying).card, stack[1]);
    expect(tester.getRect(flying).bottom, lessThan(tucked.dy));
    expect(cards, findsNothing);
    expect(neighbours(), [2, 0]);
    expect(tester.getTopLeft(edges.first), top);
    expect(tester.getTopLeft(edges.last), tucked);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(tester.getRect(cards), home);

    await tap('Следующая визитка');
    expect(tester.widget<CardFace>(cards).card, stack.last);
    expect(edges, findsNothing);
    await tester.tap(find.byTooltip('Показать QR-код'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 170));
    expect(cards, findsNothing);
    expect(edges, findsNothing);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tap('Предыдущая визитка');
    expect(neighbours(), [2, 0]);
  });

  testWidgets('back pulls the same card up along its path into the pocket', (
    tester,
  ) async {
    await showHolder(tester);
    final first = find.descendant(
      of: wallet,
      matching: find.text('Алиса Морозова'),
    );
    final rest = tester.getTopLeft(first);
    Future<List<Offset>> positions(String arrow) async {
      await tester.tap(find.byTooltip(arrow));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 105));
      final early = tester.getTopLeft(first);
      await tester.pump(const Duration(milliseconds: 210));
      final late = tester.getTopLeft(first);
      await tester.pumpAndSettle();
      return [early, late];
    }

    final down = await positions('Следующая визитка');
    expect(down.first.dy, greaterThan(rest.dy));
    expect(down.last.dy, greaterThan(down.first.dy));
    final up = await positions('Предыдущая визитка');
    expect(up, down.reversed.toList());
    expect(tester.getTopLeft(first), rest);
  });

  testWidgets('reflections follow the drag, reversal and return to rest', (
    tester,
  ) async {
    await showHolder(tester);
    final swipe = await tester.startGesture(tester.getCenter(wallet));
    await swipe.moveBy(const Offset(-25, 0));
    await swipe.moveBy(const Offset(-85, 0));
    await tester.pump();
    final first = tester.widget<CardFace>(cards.last).tilt;
    expect(first, greaterThan(0));
    await swipe.moveBy(const Offset(-125, 0));
    await tester.pump();
    expect(tester.widget<CardFace>(cards.last).tilt, greaterThan(first));
    expect(tester.widget<CardFace>(cards.first).tilt, lessThan(0));
    await swipe.moveBy(const Offset(125, 0));
    await tester.pump();
    expect(tester.widget<CardFace>(cards.last).tilt, closeTo(first, .001));
    await swipe.cancel();
    await tester.pumpAndSettle();
    expect(tester.widget<CardFace>(cards).tilt, 0);
  });

  testWidgets('refresh keeps the selected card at the same height', (
    tester,
  ) async {
    await showHolder(tester);
    final resting = tester.getRect(faces);
    // A small mouse movement starts a drag before the long-press threshold.
    await tester.drag(
      wallet,
      const Offset(-110, 0),
      kind: PointerDeviceKind.mouse,
      touchSlopX: 5,
    );
    await tester.pumpAndSettle();
    expect(find.text('2 из ${DemoApi.seedCount}'), findsOneWidget);
    expect(tester.getRect(faces), resting);

    await tester.tap(find.byTooltip('Обновить визитки'));
    await tester.pumpAndSettle();
    expect(find.text('2 из ${DemoApi.seedCount}'), findsOneWidget);
    expect(tester.getRect(faces), resting);
  });

  testWidgets('cards keep their size and slide inside the pocket', (
    tester,
  ) async {
    await showHolder(tester);
    final resting = tester.getRect(faces);
    final pocket = tester.getRect(wallet);
    final slot = find
        .descendant(of: wallet, matching: find.byType(ClipRect))
        .first;
    expect(tester.getRect(slot).bottom, resting.bottom);
    expect(tester.widget<ClipRect>(slot).clipBehavior, isNot(Clip.none));
    for (final arrow in ['Следующая визитка', 'Предыдущая визитка']) {
      await tester.tap(find.byTooltip(arrow));
      await tester.pump();
      var tucked = false;
      for (var i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 16));
        expect(faces, findsWidgets);
        for (final face in faces.evaluate()) {
          final box = face.renderObject! as RenderBox;
          final left = box.localToGlobal(Offset.zero);
          final right = box.localToGlobal(Offset(box.size.width, 0));
          expect((right - left).distance, closeTo(resting.width, .1));
          expect(left.dx, closeTo(resting.left, 13));
          expect(right.dx, closeTo(resting.right, 13));
          expect(left.dy, greaterThanOrEqualTo(pocket.top));
          expect(right.dy, greaterThanOrEqualTo(pocket.top));
          if (left.dy > resting.center.dy) {
            expect(
              find.ancestor(of: find.byWidget(face.widget), matching: slot),
              findsOneWidget,
            );
            tucked = true;
          }
        }
      }
      expect(tucked, isTrue);
      await tester.pumpAndSettle();
      expect(tester.getRect(faces), resting);
    }
  });

  testWidgets('a quick reversal keeps the same card against the pocket', (
    tester,
  ) async {
    await showHolder(tester);
    await tester.tap(find.byTooltip('Следующая визитка'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 220));
    final first = find.descendant(
      of: wallet,
      matching: find.text('Алиса Морозова'),
    );
    final before = tester.getTopLeft(first);
    await tester.tap(find.byTooltip('Предыдущая визитка'));
    await tester.pump();
    expect(tester.getTopLeft(first), before);
    await tester.pumpAndSettle();
    expect(faces, findsOneWidget);
    expect(find.text('1 из ${DemoApi.seedCount}'), findsOneWidget);
  });

  testWidgets('a reverse swipe picks up the card where it is moving', (
    tester,
  ) async {
    await showHolder(tester);
    await tester.tap(find.byTooltip('Следующая визитка'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 32));
    final outgoing = find.descendant(
      of: wallet,
      matching: find.text('Алиса Морозова'),
    );
    final before = tester.getTopLeft(outgoing);
    final swipe = await tester.startGesture(tester.getCenter(wallet));
    await swipe.moveBy(const Offset(24, 0));
    await swipe.moveBy(const Offset(45, 0));
    await tester.pump();
    final after = tester.getTopLeft(outgoing);
    expect(after.dx, greaterThan(before.dx));
    await swipe.up();
    await tester.pumpAndSettle();
    expect(find.text('1 из ${DemoApi.seedCount}'), findsOneWidget);
  });

  testWidgets('a cancelled swipe returns to the original card', (tester) async {
    await showHolder(tester);
    final resting = tester.getRect(faces);
    for (final direction in [const Offset(-1, 0), const Offset(0, 1)]) {
      final swipe = await tester.startGesture(tester.getCenter(wallet));
      await swipe.moveBy(direction * 25);
      await swipe.moveBy(direction * 90);
      await tester.pump();
      expect(faces, findsNWidgets(2));
      await swipe.cancel();
      await tester.pumpAndSettle();
      expect(find.text('1 из ${DemoApi.seedCount}'), findsOneWidget);
      expect(tester.getRect(faces), resting);
    }
    await tester.drag(wallet, const Offset(-110, 0));
    await tester.pumpAndSettle();
    expect(find.text('2 из ${DemoApi.seedCount}'), findsOneWidget);
  });

  testWidgets('a hold lifts a card and a deliberate drag swaps the contacts', (
    tester,
  ) async {
    await showHolder(tester);
    final top = tester.getTopLeft(faces).dy;
    final hold = await tester.startGesture(tester.getCenter(wallet));
    await tester.pump(const Duration(milliseconds: 550));
    await tester.pump(const Duration(milliseconds: 240));
    final lift = top - tester.getTopLeft(faces.last).dy;
    expect(lift, inInclusiveRange(18, 30));
    await hold.moveBy(const Offset(-100, -15));
    await tester.pump();
    expect(find.text('Поменять местами · Даниил Ветров'), findsOneWidget);
    await hold.up();
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Обновить визитки'));
    await tester.pumpAndSettle();
    expect(find.text('1 из ${DemoApi.seedCount}'), findsOneWidget);
    expect(
      find.descendant(of: wallet, matching: find.text('Даниил Ветров')),
      findsOneWidget,
    );
    expect(
      tester.getTopLeft(find.widgetWithText(ListTile, 'Даниил Ветров')).dy,
      lessThan(
        tester.getTopLeft(find.widgetWithText(ListTile, 'Алиса Морозова')).dy,
      ),
    );
  });

  testWidgets('a cancelled hold or drag past the first card keeps the order', (
    tester,
  ) async {
    await showHolder(tester);
    final first = find.widgetWithText(ListTile, 'Алиса Морозова');
    final firstPosition = tester.getTopLeft(first);
    final resting = tester.getRect(faces);
    for (final dx in [90.0, -90.0]) {
      final hold = await tester.startGesture(tester.getCenter(wallet));
      await tester.pump(const Duration(milliseconds: 600));
      await hold.moveBy(Offset(dx, 0));
      await tester.pump();
      expect(tester.getTopLeft(first), firstPosition);
      if (dx > 0) {
        expect(find.byTooltip('Переместить вправо'), findsOneWidget);
        expect(find.textContaining('Поменять местами ·'), findsNothing);
        await hold.up();
      } else {
        await hold.cancel();
      }
      await tester.pumpAndSettle();
      expect(tester.getRect(faces), resting);
      expect(tester.getTopLeft(first), firstPosition);
      expect(find.text('1 из ${DemoApi.seedCount}'), findsOneWidget);
    }
  });

  testWidgets('opening the wallet card reveals only the contact panel', (
    tester,
  ) async {
    await showHolder(tester);
    final screen = tester.getRect(find.byType(Scaffold));
    await tester.tap(wallet);
    await tester.pump();
    final start = tester.getRect(panel);
    expect(tester.getRect(details), screen);
    expect(wallet, findsNothing);

    await tester.pump(const Duration(milliseconds: 100));
    final middle = tester.getRect(panel);
    expect(tester.getRect(details), screen);
    expect(wallet, findsNothing);
    expect(middle.width, greaterThan(start.width));

    await tester.pumpAndSettle();
    expect(tester.getRect(panel).width, greaterThan(middle.width));
    expect(find.text('Алиса Морозова'), findsOneWidget);
  });

  testWidgets('reduced motion still allows swiping and swapping back', (
    tester,
  ) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await showHolder(tester);
    final resting = tester.getRect(faces);
    await tester.drag(wallet, const Offset(-100, 0));
    await tester.pump();
    expect(find.text('2 из ${DemoApi.seedCount}'), findsOneWidget);
    await tester.drag(wallet, const Offset(0, -100));
    await tester.pump();
    expect(find.text('1 из ${DemoApi.seedCount}'), findsOneWidget);
    await tester.drag(wallet, const Offset(0, 100));
    await tester.pump();
    expect(find.text('2 из ${DemoApi.seedCount}'), findsOneWidget);
    expect(tester.widget<CardFace>(cards).tilt, 0);
    final hold = await tester.startGesture(tester.getCenter(wallet));
    await tester.pump(const Duration(milliseconds: 600));
    await hold.moveBy(const Offset(90, 0));
    await tester.pump();
    expect(tester.getRect(faces), resting);
    expect(find.text('Поменять местами · Алиса Морозова'), findsOneWidget);
    await hold.up();
    await tester.pumpAndSettle();
    expect(find.text('2 из ${DemoApi.seedCount}'), findsOneWidget);
    expect(
      find.descendant(of: wallet, matching: find.text('Алиса Морозова')),
      findsOneWidget,
    );
  });

  testWidgets('reduced motion opens the card in its final position', (
    tester,
  ) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await showHolder(tester);
    await tester.tap(wallet);
    await tester.pump();
    final start = tester.getRect(panel);
    await tester.pumpAndSettle();
    expect(tester.getRect(panel), start);
  });

  testWidgets(
    'opening a list item covers the holder without flipping it',
    (tester) async {
      await showHolder(tester);
      final screen = tester.getRect(find.byType(Scaffold));
      await tester.tap(find.widgetWithText(ListTile, 'Даниил Ветров'));
      await tester.pump();
      expect(tester.getRect(details), screen);
      expect(wallet, findsNothing);
      expect(find.text('Даниил Ветров'), findsOneWidget);
      await tester.tap(find.byTooltip('Назад'));
      await tester.pump();
      expect(
        find.descendant(of: wallet, matching: find.text('Алиса Морозова')),
        findsNothing,
      );
      expect(find.text('2 из ${DemoApi.seedCount}'), findsOneWidget);
      await tester.pumpAndSettle();
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.macOS,
      TargetPlatform.iOS,
      TargetPlatform.android,
    }),
  );
}
