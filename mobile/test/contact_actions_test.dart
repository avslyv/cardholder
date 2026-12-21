import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kartholder/data/cardholder_api.dart';
import 'package:kartholder/features/holder/contact_actions.dart';
import 'package:kartholder/ui/theme.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  const fields = CardFields(
    phone: '+1 (202) 555-01-47',
    email: 'alex+test?team@example.org',
    url: 'https://example.org/a?b=1',
  );

  Future<void> show(WidgetTester tester, CardFields fields) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: Kit.theme,
        home: Scaffold(
          body: SizedBox(width: 318, child: ContactActions(fields)),
        ),
      ),
    );
  }

  testWidgets('only a deliberate tap opens the chosen contact method', (
    tester,
  ) async {
    const channel = MethodChannel('plugins.flutter.io/url_launcher');
    final messenger = tester.binding.defaultBinaryMessenger;
    final opened = <String>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      opened.add(call.arguments['url'] as String);
      if (opened.length == 2) throw PlatformException(code: 'no-mail');
      return opened.length != 1;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await show(tester, fields);
    expect(opened, isEmpty);
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await tester.tap(find.text('Позвонить'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Скопируйте телефон'), findsOneWidget);
    await tester.tap(find.text('Написать'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Скопируйте адрес'), findsOneWidget);
    await tester.tap(find.text('Сайт'));
    await tester.pumpAndSettle();
    expect(opened, [
      'tel:+12025550147',
      'mailto:alex%2Btest%3Fteam@example.org',
      fields.url,
    ]);
  });

  testWidgets('unsupported values do not become external actions', (
    tester,
  ) async {
    await show(
      tester,
      const CardFields(phone: '123 доб. 45', url: 'file:///contact'),
    );
    expect(find.byType(TextButton), findsNothing);
  });

  testWidgets('larger text stacks the actions without truncation', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await show(tester, fields);
    expect(
      tester.getBottomLeft(find.text('Позвонить')).dy,
      lessThan(tester.getTopLeft(find.text('Написать')).dy),
    );
    expect(find.text('Сайт').hitTestable(), findsOneWidget);
  });
}
