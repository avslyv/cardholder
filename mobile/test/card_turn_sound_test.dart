@TestOn('vm')
library;

import 'package:flutter/gestures.dart'
    show PointerScrollEvent, PointerScrollInertiaCancelEvent;
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kartholder/app.dart';
import 'package:kartholder/data/demo_api.dart';
import 'package:kartholder/data/session_store.dart';
import 'package:kartholder/data/wallet_preferences.dart';
import 'package:kartholder/features/holder/wallet_deck.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  const channel = MethodChannel('kartholder/card_audio');
  final calls = <MethodCall>[];
  final wallet = find.byKey(const Key('wallet-deck'));
  final next = find.byTooltip('Следующая визитка');
  final previous = find.byTooltip('Предыдущая визитка');

  List<Map> plays() => [
    for (final call in calls)
      if (call.method == 'play') call.arguments as Map,
  ];

  Future<void> open(WidgetTester tester) async {
    final api = DemoApi();
    final store = MemorySessionStore();
    await store.write(await api.login(DemoApi.email, DemoApi.password));
    await tester.pumpWidget(CardholderApp(api: api, store: store, demo: true));
    await tester.pumpAndSettle();
  }

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    calls.clear();
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
  });

  testWidgets('a turn sounds once at the lip, in either direction', (
    tester,
  ) async {
    await open(tester);
    expect(calls.single.method, 'prepare');
    final assets = calls.single.arguments as List;
    await tester.tap(previous);
    await tester.pumpAndSettle();
    expect(plays(), isEmpty);
    await tester.tap(next);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 45));
    expect(plays(), isEmpty);
    await tester.pump(const Duration(milliseconds: 65));
    expect(plays().single['asset'], contains('slide'));
    await tester.pumpAndSettle();
    await tester.drag(wallet, const Offset(170, 0));
    await tester.pumpAndSettle();
    expect(plays(), hasLength(2));
    expect(plays().first['asset'], isNot(plays().last['asset']));
    for (final play in plays()) {
      expect(assets, contains(play['asset']));
      expect(play['volume'], inExclusiveRange(0, .28));
      expect(play['rate'], inExclusiveRange(.89, 1.1));
    }
  });

  testWidgets('no rustle for a cancelled drag, an early brake or reordering', (
    tester,
  ) async {
    await open(tester);
    final center = tester.getCenter(wallet);
    final finger = await tester.startGesture(center);
    await finger.moveBy(const Offset(-30, 0));
    await finger.moveBy(const Offset(-110, 0));
    await finger.cancel();
    await tester.pumpAndSettle();
    await tester.sendEventToBinding(
      PointerScrollEvent(position: center, scrollDelta: const Offset(0, 1300)),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 12));
    await tester.sendEventToBinding(
      PointerScrollInertiaCancelEvent(position: center),
    );
    await tester.pumpAndSettle();
    await tester.longPress(wallet);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Переместить вправо'));
    await tester.pumpAndSettle();
    expect(plays(), isEmpty);
  });

  testWidgets('a six-card flick gets quieter and slows down', (tester) async {
    await open(tester);
    await tester.sendEventToBinding(
      PointerScrollEvent(
        position: tester.getCenter(wallet),
        scrollDelta: const Offset(0, 1500),
      ),
    );
    await tester.pumpAndSettle(const Duration(milliseconds: 16));
    final turns = plays();
    expect(turns, hasLength(6));
    expect(turns.last['rate'], lessThan(turns.first['rate']));
    for (var i = 1; i < turns.length; i++) {
      expect(turns[i]['asset'], contains('flick'));
      expect(turns[i]['asset'], isNot(turns[i - 1]['asset']));
      expect(turns[i]['volume'], lessThan(turns.first['volume'] * .7));
    }
  });

  testWidgets('muting in Profile survives restart for just this account', (
    tester,
  ) async {
    await open(tester);
    await tester.tap(find.text('Профиль'));
    await tester.pumpAndSettle();
    expect(calls.last.method, 'dispose');
    await tester.tap(find.text('Звук перелистывания'));
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox.shrink());
    calls.clear();
    await open(tester);
    expect(
      tester.widget<WalletDeck>(find.byType(WalletDeck)).soundEnabled,
      isFalse,
    );
    await tester.tap(next);
    await tester.pumpAndSettle();
    expect(calls, isEmpty);
    final other = WalletPreferences('other@example.org', demo: true);
    await other.restore();
    expect(other.turnSound, isTrue);
  });
}
