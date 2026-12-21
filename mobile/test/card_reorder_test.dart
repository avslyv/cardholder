import 'dart:ui' show PointerDeviceKind, SemanticsAction;

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kartholder/app.dart';
import 'package:kartholder/data/cardholder_api.dart';
import 'package:kartholder/data/demo_api.dart';
import 'package:kartholder/data/session_store.dart';
import 'package:kartholder/features/holder/card_details.dart';
import 'package:material_ui/material_ui.dart';

Future<void> showHolder(
  WidgetTester tester, {
  Size size = const Size(1140, 1000),
  int count = 4,
  bool demo = true,
  String email = 'order@example.test',
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final api = DemoApi();
  final store = MemorySessionStore();
  final session = await api.register(email, 'order-password');
  for (var i = 0; i < count; i++) {
    await api.createCard(session, CardFields(fullName: 'Контакт $i'));
  }
  await store.write(session);
  await tester.pumpWidget(CardholderApp(api: api, store: store, demo: demo));
  await tester.pumpAndSettle();
}

void main() {
  final wallet = find.byKey(const Key('wallet-deck'));
  final details = find.byType(CardDetails);
  final reorder = find.byTooltip('Изменить порядок визиток');
  final moveLeft = find.byTooltip('Переместить влево');
  final moveRight = find.byTooltip('Переместить вправо');

  List<String> names(WidgetTester tester) => tester
      .widgetList<ListTile>(find.byType(ListTile))
      .map((tile) => (tile.title! as Text).data!)
      .toList();

  Future<void> tap(WidgetTester tester, Finder target) async {
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  testWidgets('the wallet control row never opens or picks up the card', (
    tester,
  ) async {
    await showHolder(tester, size: const Size(430, 910), count: 2);
    final next = find.byTooltip('Следующая визитка');
    await tap(tester, next);
    final counter = find.text('2 из 2');
    final arrow = tester.getCenter(next);
    for (final point in [
      arrow,
      arrow + const Offset(25, 0),
      arrow - const Offset(25, 0),
      tester.getCenter(counter),
      // The help button's space is empty until both gestures are learned.
      Offset(tester.getRect(wallet).right - 40, arrow.dy),
    ]) {
      await tester.tapAt(point);
      await tester.pumpAndSettle();
      expect(details, findsNothing);
      expect(counter, findsOneWidget);
    }
    await tester.longPressAt(arrow + const Offset(25, 0));
    await tester.pumpAndSettle();
    expect(moveLeft, findsNothing);
    await tap(tester, wallet);
    expect(details, findsOneWidget);
  });

  testWidgets('the wallet shakes at either end on a tap or swipe', (
    tester,
  ) async {
    await showHolder(tester, count: 2);
    final face = find.descendant(of: wallet, matching: find.byType(Ink));
    final rest = tester.getCenter(face);
    final next = find.byTooltip('Следующая визитка');
    final previous = find.byTooltip('Предыдущая визитка');

    Future<void> checkEdge(Finder arrow, double dx, int page) async {
      final semantics = tester.getSemantics(arrow).getSemanticsData();
      expect(semantics.hasAction(SemanticsAction.tap), isFalse);
      final button = tester.getCenter(arrow);
      for (final swipe in [false, true]) {
        if (swipe) {
          await tester.drag(wallet, Offset(dx, 0));
        } else {
          await tester.tap(arrow, kind: PointerDeviceKind.mouse);
        }
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 35));
        final first = tester.getCenter(face).dx - rest.dx;
        await tester.pump(const Duration(milliseconds: 70));
        final second = tester.getCenter(face).dx - rest.dx;
        expect(first.abs(), greaterThan(1));
        expect(second.sign, -first.sign);
        expect(tester.getCenter(arrow), button);
        await tester.pumpAndSettle();
        expect(tester.getCenter(face), rest);
        expect(find.text('$page из 2'), findsOneWidget);
        expect(details, findsNothing);
      }
    }

    await checkEdge(previous, 110, 1);
    await tap(tester, next);
    await checkEdge(next, -110, 2);
    await tap(tester, previous);
    expect(find.text('1 из 2'), findsOneWidget);
  });

  group('wallet tips', () {
    final swipeTip = find.textContaining('Листайте вбок');
    final moveTip = find.textContaining('Удерживайте визитку');
    final help = find.byTooltip('Как управлять стопкой');

    testWidgets('only successful gestures count and help can be reopened', (
      tester,
    ) async {
      await showHolder(tester);
      await tester.drag(wallet, const Offset(110, 0));
      await tester.pumpAndSettle();
      final cancelled = await tester.startGesture(tester.getCenter(wallet));
      await cancelled.moveBy(const Offset(-110, 0));
      await cancelled.cancel();
      await tester.pumpAndSettle();
      await tap(tester, find.byTooltip('Следующая визитка'));
      expect(swipeTip, findsOneWidget);
      await tester.longPress(wallet);
      await tester.pumpAndSettle();
      await tap(tester, find.text('Готово'));
      expect(moveTip, findsOneWidget);
      await tester.drag(wallet, const Offset(110, 0));
      await tester.pumpAndSettle();
      expect(swipeTip, findsNothing);
      expect(moveTip, findsOneWidget);
      expect(help, findsNothing);

      await tester.longPress(wallet);
      await tester.pumpAndSettle();
      await tap(tester, moveRight);
      await tap(tester, find.text('Готово'));
      expect(moveTip, findsNothing);
      expect(swipeTip, findsNothing);
      expect(tester.getSize(help).shortestSide, greaterThanOrEqualTo(48));
      await tap(tester, help);
      final dialog = find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(SingleChildScrollView),
      );
      final tabs = tester.getRect(find.byType(NavigationBar));
      expect(tester.getSize(dialog).width, tabs.width);
      expect(tester.getCenter(dialog).dx, tabs.center.dx);
      expect(swipeTip, findsOneWidget);

      const halfScreen = Size(843, 1000);
      tester.view.physicalSize = halfScreen;
      await tester.pumpAndSettle();
      expect(tester.getSize(dialog).width, tabs.width);
      expect(tester.getCenter(dialog).dx, halfScreen.width / 2);
      await tap(tester, find.text('Понятно'));
      expect(swipeTip, findsNothing);
      expect(help.hitTestable(), findsOneWidget);
      await tap(tester, find.byTooltip('Следующая визитка'));
      expect(find.text('3 из 4'), findsOneWidget);
    });

    testWidgets('a drag swap and swipe are remembered per account', (
      tester,
    ) async {
      await showHolder(tester);
      final hold = await tester.startGesture(tester.getCenter(wallet));
      await tester.pump(const Duration(milliseconds: 600));
      await hold.moveBy(const Offset(-100, 0));
      await tester.pump();
      await hold.up();
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox.shrink());
      await showHolder(tester);
      expect(moveTip, findsNothing);
      expect(swipeTip, findsOneWidget);
      await tester.drag(wallet, const Offset(-110, 0));
      await tester.pumpAndSettle();
      expect(help, findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await showHolder(tester, email: 'other@example.test');
      expect(swipeTip, findsOneWidget);
      expect(moveTip, findsOneWidget);
      expect(help, findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await showHolder(tester, size: const Size(320, 568));
      await tester.ensureVisible(help);
      await tap(tester, help);
      await tap(tester, find.text('Понятно'));
      expect(help.hitTestable(), findsOneWidget);
    });
  });

  testWidgets('a long press lets the arrows move one card across the deck', (
    tester,
  ) async {
    await showHolder(tester);
    final original = names(tester);
    final active = find.descendant(
      of: wallet,
      matching: find.text(original.first),
    );
    await tester.longPress(wallet);
    await tester.pumpAndSettle();
    await tap(tester, moveLeft);
    expect(names(tester), original);
    for (var position = 2; position <= 4; position++) {
      await tap(tester, moveRight);
      expect(find.text('$position из 4'), findsOneWidget);
      expect(active, findsOneWidget);
    }
    await tap(tester, moveRight);
    expect(names(tester), [...original.skip(1), original.first]);
    await tap(tester, moveLeft);
    await tap(tester, moveLeft);
    await tap(tester, find.text('Готово'));
    expect(moveRight, findsNothing);
    expect(find.text('2 из 4'), findsOneWidget);
    expect(names(tester), [original[1], original.first, ...original.skip(2)]);
    await tap(tester, find.byTooltip('Следующая визитка'));
    expect(active, findsNothing);
    expect(find.text('3 из 4'), findsOneWidget);
    expect(names(tester)[1], original.first);
  });

  testWidgets('arrows can be tapped with a second finger during the hold', (
    tester,
  ) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await showHolder(tester);
    final original = names(tester);
    final hold = await tester.startGesture(tester.getCenter(wallet));
    await tester.pump(const Duration(milliseconds: 600));
    await tap(tester, moveRight);
    await tap(tester, moveRight);
    await hold.up();
    await tester.pumpAndSettle();
    expect(find.text('3 из 4'), findsOneWidget);
    expect(names(tester)[2], original.first);
    await tap(tester, wallet);
    expect(details, findsNothing);
    expect(moveRight, findsNothing);
    await tap(tester, wallet);
    expect(details, findsOneWidget);
  });

  testWidgets('keyboard arrows work during a mouse hold and after release', (
    tester,
  ) async {
    await showHolder(tester);
    final original = names(tester);
    final hold = await tester.startGesture(
      tester.getCenter(wallet),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    await hold.up();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(names(tester)[2], original.first);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(moveRight, findsNothing);
    expect(names(tester)[1], original.first);
  });

  testWidgets('a single card has no reorder controls', (tester) async {
    await showHolder(tester, count: 1);
    expect(find.text('Нажмите на визитку, чтобы открыть её.'), findsOneWidget);
    expect(find.byTooltip('Как управлять стопкой'), findsNothing);
    expect(reorder, findsNothing);
    await tester.longPress(wallet);
    await tester.pumpAndSettle();
    expect(moveRight, findsNothing);
    expect(find.text('Готово'), findsNothing);
  });

  testWidgets('an accessible long press exposes the same move controls', (
    tester,
  ) async {
    await showHolder(tester);
    final first = names(tester).first;
    final face = find.descendant(of: wallet, matching: find.text(first));
    final node = tester.getSemantics(face);
    node.owner!.performAction(node.id, SemanticsAction.longPress);
    await tester.pumpAndSettle();
    await tap(tester, moveRight);
    await tap(tester, moveRight);
    expect(names(tester)[2], first);
    expect(face, findsOneWidget);
    await tap(tester, find.text('Готово'));
    expect(moveRight, findsNothing);
  });

  for (final (width, kind) in [
    (1140.0, PointerDeviceKind.mouse),
    (390.0, PointerDeviceKind.touch),
  ]) {
    testWidgets('list handles insert at any position on a ${width}px screen', (
      tester,
    ) async {
      await showHolder(tester, size: Size(width, 844));
      await tap(tester, reorder);
      final original = names(tester);
      expect(find.byTooltip('Сортировка'), findsNothing);
      final handles = find.byType(ReorderableDragStartListener);
      expect(handles, findsNWidgets(4));
      Future<void> move(int from, int to) async {
        final offset =
            tester.getCenter(handles.at(to)) -
            tester.getCenter(handles.at(from));
        final gesture = await tester.startGesture(
          tester.getCenter(handles.at(from)),
          kind: kind,
        );
        for (var i = 0; i < 10; i++) {
          await gesture.moveBy(offset / 10);
          await tester.pump(const Duration(milliseconds: 40));
        }
        await gesture.up();
        await tester.pumpAndSettle();
      }

      await move(0, 3);
      expect(names(tester), [...original.skip(1), original.first]);
      expect(find.text('4 из 4'), findsOneWidget);
      await move(3, 1);
      final expected = [original[1], original.first, ...original.skip(2)];
      expect(names(tester), expected);
      await tap(tester, find.text('Готово'));
      expect(handles, findsNothing);
      await tap(tester, find.byTooltip('Обновить визитки'));
      expect(names(tester), expected);
      expect(find.text('2 из 4'), findsOneWidget);
      await tap(tester, find.widgetWithText(ListTile, original[2]));
      expect(details, findsOneWidget);
    });
  }

  testWidgets(
    'dragging to the edge scrolls a long list and keeps Done visible',
    (tester) async {
      await showHolder(
        tester,
        size: const Size(390, 844),
        count: 20,
        demo: false,
      );
      await tap(tester, reorder);
      final handles = find.byType(ReorderableDragStartListener);
      final start = tester.getCenter(handles.first);
      final bottom = tester.getTopLeft(find.byType(NavigationBar)).dy;
      final drag = await tester.startGesture(start);
      await drag.moveTo(Offset(start.dx, bottom - 2));
      for (var i = 0; i < 80; i++) {
        await tester.pump(const Duration(milliseconds: 40));
      }
      await drag.up();
      await tester.pumpAndSettle();
      expect(names(tester).last, 'Контакт 19');
      await tap(tester, find.text('Готово').hitTestable());
      await tap(tester, find.byTooltip('Обновить визитки'));
      expect(names(tester).last, 'Контакт 19');
      await tap(tester, find.byIcon(Icons.wallet_rounded));
      expect(find.text('20 из 20'), findsOneWidget);
      expect(names(tester).first, 'Контакт 18');
    },
  );
}
