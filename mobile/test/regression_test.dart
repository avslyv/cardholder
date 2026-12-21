import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kartholder/app.dart';
import 'package:kartholder/data/cardholder_api.dart';
import 'package:kartholder/data/demo_api.dart';
import 'package:kartholder/data/session_store.dart';

class DelayedApi extends DemoApi {
  final response = Completer<CardCollection>();
  @override
  Future<CardCollection> loadCards(Session session) => response.future;
}

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test('addresses with malformed domain labels fail before submission', () {
    for (final address in ['a@-org.ru', 'a@bad_org.ru', 'a@org-.ru']) {
      expect(InputRules.email(address), isNotNull);
    }
    expect(InputRules.email('anna+work@пример.рф'), isNull);
  });
  testWidgets(
    'registration hides and clears the previous password and validation errors',
    (tester) async {
      await tester.pumpWidget(
        CardholderApp(api: DemoApi(), store: MemorySessionStore(), demo: true),
      );
      await tester.pumpAndSettle();
      expect(find.text('Войдите, чтобы открыть визитки.'), findsNothing);
      await tester.enterText(find.byKey(const Key('auth-password')), 'secret');
      await tester.tap(find.byTooltip('Показать пароль'));
      await tester.tap(find.text('Войти'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Зарегистрироваться'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Зарегистрироваться'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('После регистрации создайте резервный код'),
        findsOneWidget,
      );
      expect(find.text('secret'), findsNothing);
      expect(find.text('Введите электронную почту'), findsNothing);
      expect(find.byTooltip('Показать пароль'), findsOneWidget);
    },
  );
  testWidgets('an initial load cannot race with a new card', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final api = DelayedApi();
    final store = MemorySessionStore();
    await store.write(await api.login(DemoApi.email, DemoApi.password));
    await tester.pumpWidget(CardholderApp(api: api, store: store, demo: false));
    await tester.pump();
    await tester.tap(find.byTooltip('Добавить визитку'), warnIfMissed: false);
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Новая визитка'), findsNothing);
    api.response.completeError(const ApiFailure('Нет сети'));
    await tester.pumpAndSettle();
    expect(find.text('Нет сети'), findsOneWidget);
    expect(find.text('Повторить'), findsOneWidget);
  });

  testWidgets('a revoked session closes the holder and clears storage', (
    tester,
  ) async {
    final api = DemoApi();
    final store = MemorySessionStore();
    final session = await api.login(DemoApi.email, DemoApi.password);
    await store.write(session);
    await api.logout(session);
    await tester.pumpWidget(CardholderApp(api: api, store: store, demo: false));
    await tester.pumpAndSettle();
    expect(find.text('Срок сеанса истёк. Войдите снова.'), findsOneWidget);
    expect(await store.read(), isNull);
    expect(find.byKey(const Key('wallet-deck')), findsNothing);
  });

  testWidgets('expiry during the first tour does not mark it as seen', (
    tester,
  ) async {
    final store = MemorySessionStore();
    Future<void> login(DemoApi api) async {
      await tester.pumpWidget(
        CardholderApp(key: UniqueKey(), api: api, store: store, demo: false),
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('auth-email')),
        DemoApi.email,
      );
      await tester.enterText(
        find.byKey(const Key('auth-password')),
        DemoApi.password,
      );
      await tester.tap(find.text('Войти'));
      await tester.pumpAndSettle();
      expect(find.text('Пропустить'), findsOneWidget);
    }

    final api = DelayedApi();
    await login(api);
    api.response.completeError(const ApiFailure('Сеанс истёк', status: 401));
    await tester.pumpAndSettle();
    expect(await store.read(), isNull);
    expect(find.text('Срок сеанса истёк. Войдите снова.'), findsOneWidget);
    await login(DemoApi());
  });

  testWidgets(
    'narrow screen with large text supports validation and navigation',
    (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(
        CardholderApp(api: DemoApi(), store: MemorySessionStore(), demo: true),
      );
      await tester.pumpAndSettle();
      Future<void> tap(Finder finder) async {
        await tester.ensureVisible(finder);
        await tester.pumpAndSettle();
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      await tap(find.text('Войти'));
      expect(find.text('Введите пароль'), findsOneWidget);
      await tap(find.text('Войти в демо'));
      await tap(find.text('Пропустить'));
      await tap(find.byTooltip('Добавить визитку'));
      await tap(find.text('Добавить визитку'));
      expect(find.text('Введите имя'), findsOneWidget);
      await tap(find.byTooltip('Назад'));
      await tap(find.text('Профиль'));
      await tap(find.text('Выйти'));
      expect(find.text('Вход'), findsOneWidget);
    },
  );

  for (final width in [390.0, 1100.0]) {
    testWidgets(
      'a large collection scrolls to the oldest card at width $width',
      (tester) async {
        tester.view.physicalSize = Size(width, 800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final api = DemoApi();
        final store = MemorySessionStore();
        final session = await api.register('many@example.test', 'many-cards');
        await store.write(session);
        for (var i = 0; i < 80; i++) {
          await api.createCard(session, CardFields(fullName: 'Имя $i'));
        }
        await tester.pumpWidget(
          CardholderApp(api: api, store: store, demo: false),
        );
        await tester.pumpAndSettle();
        expect(find.byType(ListTile).evaluate().length, lessThan(30));
        final oldest = find.widgetWithText(ListTile, 'Имя 0');
        await tester.scrollUntilVisible(
          oldest,
          430,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        await tester.tap(oldest);
        await tester.pumpAndSettle();
        expect(find.text('Визитка'), findsOneWidget);
        expect(find.text('Имя 0'), findsOneWidget);
      },
    );
  }
}
