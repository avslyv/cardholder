import 'package:material_ui/material_ui.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kartholder/app.dart';
import 'package:kartholder/data/demo_api.dart';
import 'package:kartholder/data/session_store.dart';

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  testWidgets('system back from signup returns to login with only the email', (
    tester,
  ) async {
    await tester.pumpWidget(
      CardholderApp(api: DemoApi(), store: MemorySessionStore(), demo: true),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Зарегистрироваться'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('auth-email')),
      'name@test.dev',
    );
    await tester.enterText(
      find.byKey(const Key('auth-password')),
      'example123',
    );
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Вход'), findsOneWidget);
    expect(find.text('name@test.dev'), findsOneWidget);
    expect(find.text('example123'), findsNothing);
  });

  testWidgets('the demo holder fits a small phone with enlarged text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 720);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    final api = DemoApi();
    final store = MemorySessionStore();
    await store.write(await api.login(DemoApi.email, DemoApi.password));
    await tester.pumpWidget(CardholderApp(api: api, store: store, demo: true));
    await tester.pumpAndSettle();

    expect(find.text('1 из ${DemoApi.seedCount}'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('demo visitor can pull another card from the holder', (
    tester,
  ) async {
    await tester.pumpWidget(
      CardholderApp(api: DemoApi(), store: MemorySessionStore(), demo: true),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Войти в демо'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Пропустить'));
    await tester.pumpAndSettle();
    expect(find.text('1 из ${DemoApi.seedCount}'), findsOneWidget);

    await tester.drag(
      find.byKey(const Key('wallet-deck')),
      const Offset(-100, 0),
    );
    await tester.pumpAndSettle();
    expect(find.text('2 из ${DemoApi.seedCount}'), findsOneWidget);
  });

  testWidgets(
    'registration starts empty and a user can add, edit and remove a card',
    (tester) async {
      tester.view.physicalSize = const Size(414, 960);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        CardholderApp(api: DemoApi(), store: MemorySessionStore(), demo: true),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Зарегистрироваться'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('auth-email')),
        'owner@example.com',
      );
      await tester.enterText(
        find.byKey(const Key('auth-password')),
        'myPassword!',
      );
      await tester.tap(find.text('Создать аккаунт'));
      await tester.pumpAndSettle();
      expect(find.text('Добавьте визитку'), findsOneWidget);
      await tester.tap(find.text('Далее'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Далее'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Готово'));
      await tester.pumpAndSettle();
      expect(find.text('У вас пока нет визиток'), findsOneWidget);

      await tester.tap(find.byKey(const Key('empty-add')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('card-full-name')),
        'Илья Романов',
      );
      await tester.tap(find.text('Добавить визитку'));
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(ListTile, 'Илья Романов'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Редактировать'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('card-company')), 'Бюро');
      await tester.tap(find.text('Сохранить изменения'));
      await tester.pumpAndSettle();
      expect(find.text('Бюро'), findsOneWidget);

      await tester.tap(find.text('Удалить визитку'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Удалить'));
      await tester.pumpAndSettle();
      expect(find.text('У вас пока нет визиток'), findsOneWidget);

      await tester.tap(find.text('Профиль'));
      await tester.pumpAndSettle();
      expect(find.text('owner@example.com'), findsOneWidget);
      final logout = find.text('Выйти');
      await tester.ensureVisible(logout);
      await tester.pumpAndSettle();
      await tester.tap(logout);
      await tester.pumpAndSettle();
      expect(find.text('Вход'), findsOneWidget);
    },
  );
}
