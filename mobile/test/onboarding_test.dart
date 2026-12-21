import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kartholder/app.dart';
import 'package:kartholder/data/demo_api.dart';
import 'package:kartholder/data/session_store.dart';
import 'package:kartholder/features/onboarding/onboarding_screen.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  final tour = find.byType(OnboardingScreen);

  Future<void> tap(WidgetTester tester, String label) async {
    final target = find.text(label);
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  Future<void> logout(WidgetTester tester) async {
    await tap(tester, 'Профиль');
    await tap(tester, 'Выйти');
  }

  testWidgets('first login, swipe, back, completion and replay from profile', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final api = DemoApi();
    final store = MemorySessionStore();
    await tester.pumpWidget(CardholderApp(api: api, store: store, demo: false));
    await tester.pumpAndSettle();

    Future<void> login(String password) async {
      await tester.enterText(
        find.byKey(const Key('auth-email')),
        DemoApi.email,
      );
      await tester.enterText(find.byKey(const Key('auth-password')), password);
      await tap(tester, 'Войти');
    }

    await login('wrong-password');
    expect(tour, findsNothing);
    expect(await store.read(), isNull);
    await login(DemoApi.password);
    expect(find.text('Добавьте визитку'), findsOneWidget);
    await tester.fling(find.byType(PageView), const Offset(-240, 0), 700);
    await tester.pumpAndSettle();
    expect(find.text('Стопки и избранное'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Добавьте визитку'), findsOneWidget);
    await tap(tester, 'Далее');
    await tap(tester, 'Далее');
    expect(find.text('Обмен по QR-коду'), findsOneWidget);
    await tap(tester, 'Готово');
    expect(find.byKey(const Key('wallet-deck')), findsOneWidget);
    await logout(tester);

    await login(DemoApi.password);
    expect(tour, findsNothing);
    final session = await store.read();
    await tap(tester, 'Профиль');
    await tap(tester, 'Повторить обучение');
    expect(find.text('Добавьте визитку'), findsOneWidget);
    await tap(tester, 'Далее');
    await tester.tap(find.byTooltip('Назад'));
    await tester.pumpAndSettle();
    expect(find.text('Добавьте визитку'), findsOneWidget);
    await tap(tester, 'Пропустить');
    expect(find.text('Повторить обучение'), findsOneWidget);
    expect(await store.read(), same(session));
    await tap(tester, 'Повторить обучение');
    await tap(tester, 'Далее');
    await tap(tester, 'Далее');
    await tap(tester, 'Готово');
    expect(find.text('Повторить обучение'), findsOneWidget);
    expect(await store.read(), same(session));
  });

  testWidgets('the built-in demo repeats the tour after skip and completion', (
    tester,
  ) async {
    final api = DemoApi();
    await tester.pumpWidget(CardholderApp(api: api, store: api, demo: true));
    await tester.pumpAndSettle();
    await tap(tester, 'Войти в демо');
    await tap(tester, 'Пропустить');
    await logout(tester);
    await tap(tester, 'Войти в демо');
    expect(find.text('Добавьте визитку'), findsOneWidget);
    await tap(tester, 'Далее');
    await tap(tester, 'Далее');
    await tap(tester, 'Готово');
    await logout(tester);

    await tester.enterText(
      find.byKey(const Key('auth-email')),
      DemoApi.email.toUpperCase(),
    );
    await tester.enterText(
      find.byKey(const Key('auth-password')),
      DemoApi.password,
    );
    await tap(tester, 'Войти');
    expect(find.text('Добавьте визитку'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('wallet-deck')), findsOneWidget);
  });

  testWidgets('personal accounts in demo remember skips per account and mode', (
    tester,
  ) async {
    final api = DemoApi();
    const email = 'another@example.test';
    const password = 'TestPassword!';
    await api.register(email, password);
    await api.register('other@example.test', password);

    Future<void> login(String address, {bool demo = true}) async {
      await tester.pumpWidget(
        CardholderApp(key: UniqueKey(), api: api, store: api, demo: demo),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('auth-email')), address);
      await tester.enterText(find.byKey(const Key('auth-password')), password);
      await tap(tester, 'Войти');
    }

    await login(email);
    await tap(tester, 'Пропустить');
    await logout(tester);
    await login(email);
    expect(tour, findsNothing);
    await logout(tester);
    await login('other@example.test');
    await tap(tester, 'Пропустить');
    await logout(tester);
    await login(email, demo: false);
    expect(tour, findsOneWidget);
  });
}
