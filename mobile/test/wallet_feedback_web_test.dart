@TestOn('browser')
library;

import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:flutter/gestures.dart' show PointerScrollEvent;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kartholder/data/demo_seed.dart';
import 'package:kartholder/features/holder/wallet_deck.dart';
import 'package:material_ui/material_ui.dart';
import 'package:web/web.dart' as web;

@JS('Object.defineProperty')
external void _defineProperty(
  JSObject target,
  String name,
  JSObject descriptor,
);

void main() {
  testWidgets(
    'the first wheel turn asks the browser for audio without vibrating',
    (tester) async {
      // Observe the real constructor without changing the browser's policy.
      final original = globalContext['AudioContext']!;
      var attempts = 0;
      _defineProperty(
        globalContext,
        'AudioContext',
        JSObject()
          ..['configurable'] = true.toJS
          ..['get'] = (() {
            attempts++;
            return original;
          }).toJS,
      );
      addTearDown(
        () => _defineProperty(
          globalContext,
          'AudioContext',
          JSObject()
            ..['configurable'] = true.toJS
            ..['writable'] = true.toJS
            ..['value'] = original,
        ),
      );

      final messenger = tester.binding.defaultBinaryMessenger;
      final vibrations = <MethodCall>[];
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'HapticFeedback.vibrate') vibrations.add(call);
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );

      final selected = <int>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: WalletDeck(
              cards: DemoSeed.cards.take(2).toList(),
              index: 0,
              onSelect: selected.add,
              onReorder: null,
              onOpen: (_) {},
            ),
          ),
        ),
      );
      expect(web.window.navigator.userActivation.hasBeenActive, isFalse);
      await tester.sendEventToBinding(
        PointerScrollEvent(
          position: tester.getCenter(find.byKey(const Key('wallet-deck'))),
          scrollDelta: const Offset(0, 120),
        ),
      );
      await tester.pumpAndSettle();
      expect(selected, [1]);
      expect(vibrations, isEmpty);
      expect(attempts, 1);
    },
  );
}
