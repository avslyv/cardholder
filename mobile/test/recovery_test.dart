import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kartholder/app.dart';
import 'package:kartholder/data/cardholder_api.dart';
import 'package:kartholder/data/demo_api.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  const email = 'owner@example.test';
  const after = 'MyTestPassword2!';
  final forbidden = throwsA(
    isA<ApiFailure>().having((e) => e.status, 'status', 403),
  );
  final unauthorized = throwsA(
    isA<ApiFailure>().having((e) => e.status, 'status', 401),
  );

  test(
    'demo codes are single use, account bound and replaced on reset',
    () async {
      final api = DemoApi();
      final owner = await api.register(email, 'testPassword!');
      await api.write(owner);
      final second = await api.login(email, 'testPassword!');
      final demo = await api.login(DemoApi.email, DemoApi.password);
      final card = await api.createCard(
        owner,
        const CardFields(fullName: 'Анна'),
      );
      await expectLater(api.issueRecoveryCode(owner, after), forbidden);
      final old = await api.issueRecoveryCode(owner, 'testPassword!');
      expect(await api.hasRecoveryCode(owner), isTrue);
      await expectLater(
        api.issueRecoveryCode(owner, 'testPassword!'),
        throwsA(isA<ApiFailure>().having((e) => e.status, 'status', 409)),
      );
      final code = await api.issueRecoveryCode(
        owner,
        'testPassword!',
        replace: true,
      );
      await expectLater(api.resetPassword(email, old, after), forbidden);
      await expectLater(
        api.resetPassword(
          email,
          await api.issueRecoveryCode(demo, DemoApi.password),
          after,
        ),
        forbidden,
      );
      await expectLater(
        api.resetPassword('unknown@example.test', code, after),
        forbidden,
      );
      await expectLater(
        api.resetPassword(email, code, 'short'),
        throwsA(isA<ApiFailure>()),
      );
      expect(await api.read(), owner);
      final next = await api.resetPassword(
        email.toUpperCase(),
        code.toLowerCase(),
        after,
      );
      expect(await api.read(), isNull);
      await expectLater(api.listCards(owner), unauthorized);
      await expectLater(api.listCards(second), unauthorized);
      await expectLater(api.issueRecoveryCode(second, after), unauthorized);
      expect(await api.listCards(demo), hasLength(DemoApi.seedCount));
      await expectLater(api.login(email, 'testPassword!'), unauthorized);
      await expectLater(
        api.resetPassword(email, code, 'anotherPass'),
        forbidden,
      );
      expect(
        (await api.listCards(await api.login(email, after))).single.id,
        card.id,
      );
      await api.resetPassword(email, next, 'anotherPass');
    },
  );

  Future<void> tap(WidgetTester tester, String label) async {
    final button = find.text(label);
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
    await tester.tap(button);
    await tester.pumpAndSettle();
  }

  Finder field(String key) => find.byKey(Key(key));

  void expectNoPasswordHint() {
    expect(find.text('Тестовый аккаунт'), findsNothing);
    expect(find.textContaining(DemoApi.password), findsNothing);
    expect(find.text(after), findsNothing);
    expect(find.byTooltip('Скопировать пароль'), findsNothing);
  }

  void expectChangedDemoHint() {
    expect(find.text('Тестовый аккаунт'), findsOneWidget);
    expect(find.text(DemoApi.email), findsWidgets);
    expect(find.byTooltip('Скопировать почту'), findsOneWidget);
    expect(
      find.textContaining('Начальный пароль ${DemoApi.password}'),
      findsOneWidget,
    );
    expect(find.textContaining('новый пароль'), findsOneWidget);
    expect(find.textContaining(after), findsNothing);
    expect(find.byTooltip('Скопировать пароль'), findsNothing);
    expect(find.text('Войти в демо'), findsNothing);
  }

  testWidgets('only the demo login screen shows copyable initial credentials', (
    tester,
  ) async {
    final copied = <String>[];
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied.add(call.arguments['text'] as String);
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    Future<void> openLogin({required bool demo}) async {
      final api = DemoApi();
      await tester.pumpWidget(
        CardholderApp(key: UniqueKey(), api: api, store: api, demo: demo),
      );
      await tester.pumpAndSettle();
    }

    await openLogin(demo: true);
    expect(find.text('Вход'), findsOneWidget);
    expect(find.text(DemoApi.email), findsOneWidget);
    expect(find.text('Тестовый аккаунт'), findsOneWidget);
    expect(find.text(DemoApi.password), findsOneWidget);
    for (final label in ['Скопировать почту', 'Скопировать пароль']) {
      final button = find.byTooltip(label);
      await tester.ensureVisible(button);
      await tester.pumpAndSettle();
      await tester.tap(button);
      await tester.pumpAndSettle();
    }
    expect(copied, [DemoApi.email, DemoApi.password]);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    await tap(tester, 'Зарегистрироваться');
    expectNoPasswordHint();
    await tap(tester, 'У меня есть аккаунт');
    expect(find.text('Тестовый аккаунт'), findsOneWidget);
    await tester.enterText(field('auth-email'), copied.first);
    await tester.enterText(field('auth-password'), copied.last);
    await tap(tester, 'Войти');
    await tap(tester, 'Пропустить');
    await tap(tester, 'Профиль');
    expectNoPasswordHint();
    await tap(tester, 'Выйти');
    expect(find.text('Тестовый аккаунт'), findsOneWidget);
    await openLogin(demo: false);
    expectNoPasswordHint();
  });

  testWidgets(
    'built-in account must use the last profile code and enter its new password',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final api = DemoApi();
      await tester.pumpWidget(CardholderApp(api: api, store: api, demo: true));
      await tester.pumpAndSettle();
      await tap(tester, 'Войти в демо');
      await tap(tester, 'Пропустить');
      await tap(tester, 'Профиль');
      await tap(tester, 'Создать резервный код');
      expect(find.textContaining('перестанет действовать'), findsNothing);
      await tester.enterText(field('recovery-password'), DemoApi.password);
      await tap(tester, 'Создать код');
      String shownCode() =>
          tester.widget<SelectableText>(find.byType(SelectableText)).data!;
      final first = shownCode();
      await tap(tester, 'Готово');
      await tap(tester, 'Пересоздать резервный код');
      expect(
        find.textContaining('старый код перестанет действовать'),
        findsOneWidget,
      );
      await tap(tester, 'Отмена');
      await tap(tester, 'Пересоздать резервный код');
      await tester.enterText(field('recovery-password'), DemoApi.password);
      await tap(tester, 'Пересоздать код');
      final second = shownCode();
      expect(second, isNot(first));
      await tap(tester, 'Готово');
      await tap(tester, 'Выйти');
      await tester.enterText(field('auth-password'), 'sensitive');
      await tap(tester, 'Забыли пароль?');
      expect(find.text(DemoApi.email), findsNothing);
      await tester.enterText(field('recovery-email'), DemoApi.email);
      await tester.pumpAndSettle();
      expect(find.text('Подставить демокод'), findsNothing);
      await tester.enterText(field('recovery-code'), first);
      await tester.enterText(field('recovery-password'), after);
      await tester.enterText(field('recovery-repeat'), 'mismatch');
      await tap(tester, 'Сменить пароль');
      expect(find.text('Пароли не совпадают'), findsOneWidget);
      await tester.enterText(field('recovery-repeat'), after);
      await tap(tester, 'Сменить пароль');
      expect(find.text('Проверьте почту и резервный код.'), findsOneWidget);
      await tester.enterText(field('recovery-code'), second);
      await tap(tester, 'Сменить пароль');
      expect(find.text('Пароль изменён'), findsOneWidget);
      expect(await api.read(), isNull);
      await tap(tester, 'Перейти ко входу');
      expectChangedDemoHint();
      expect(
        tester.widget<TextFormField>(field('auth-email')).controller!.text,
        DemoApi.email,
      );
      expect(find.text('sensitive'), findsNothing);
      expect(find.text(after), findsNothing);
      await expectLater(
        api.login(DemoApi.email, DemoApi.password),
        unauthorized,
      );
      await tester.enterText(field('auth-password'), after);
      await tap(tester, 'Войти');
      await tap(tester, 'Пропустить');
      expect(find.text('1 из ${DemoApi.seedCount}'), findsOneWidget);
      await tap(tester, 'Профиль');
      expectNoPasswordHint();
      expect(find.text('Пересоздать резервный код'), findsOneWidget);
      await tap(tester, 'Выйти');
      expectChangedDemoHint();
    },
  );

  testWidgets(
    'change from profile verifies current password, keeps code and closes other sessions',
    (tester) async {
      final api = DemoApi();
      final owner = await api.login(DemoApi.email, DemoApi.password);
      final second = await api.login(DemoApi.email, DemoApi.password);
      final code = await api.issueRecoveryCode(owner, DemoApi.password);
      await api.write(owner);
      await tester.pumpWidget(CardholderApp(api: api, store: api, demo: true));
      await tester.pumpAndSettle();
      await tap(tester, 'Профиль');
      expectNoPasswordHint();
      await tap(tester, 'Сменить пароль');
      await tester.enterText(field('current-password'), 'bad password');
      await tester.enterText(field('recovery-password'), after);
      await tester.enterText(field('recovery-repeat'), after);
      await tap(tester, 'Сменить пароль');
      expect(find.text('Проверьте текущий пароль.'), findsOneWidget);
      await tester.enterText(field('current-password'), DemoApi.password);
      await tester.enterText(field('recovery-password'), DemoApi.password);
      await tap(tester, 'Сменить пароль');
      expect(
        find.text('Новый пароль должен отличаться от текущего'),
        findsOneWidget,
      );
      await tester.enterText(field('recovery-password'), after);
      await tap(tester, 'Сменить пароль');
      expect(find.text('Пароль изменён'), findsOneWidget);
      expectNoPasswordHint();
      expect(find.text('Пересоздать резервный код'), findsOneWidget);
      expect(await api.read(), owner);
      expect(await api.listCards(owner), hasLength(DemoApi.seedCount));
      await expectLater(api.listCards(second), unauthorized);
      await expectLater(
        api.login(DemoApi.email, DemoApi.password),
        unauthorized,
      );
      await tap(tester, 'Выйти');
      expect(find.text('Вход'), findsOneWidget);
      expectChangedDemoHint();
      await api.login(DemoApi.email, after);
      await api.resetPassword(DemoApi.email, code, 'anotherPass');
    },
  );

  testWidgets('profile code works without demo controls or automatic sign-in', (
    tester,
  ) async {
    final api = DemoApi();
    await api.write(await api.register(email, 'testPassword!'));
    await tester.pumpWidget(CardholderApp(api: api, store: api, demo: false));
    await tester.pumpAndSettle();
    await tap(tester, 'Профиль');
    await tap(tester, 'Создать резервный код');
    await tester.enterText(field('recovery-password'), 'wrongPassword');
    await tap(tester, 'Создать код');
    expect(find.text('Проверьте текущий пароль.'), findsOneWidget);
    await tester.enterText(field('recovery-password'), 'testPassword!');
    await tap(tester, 'Создать код');
    final code = tester
        .widget<SelectableText>(find.byType(SelectableText))
        .data!;
    await tap(tester, 'Готово');
    await tap(tester, 'Выйти');
    await tester.enterText(field('auth-email'), email);
    await tap(tester, 'Забыли пароль?');
    expect(find.text(email), findsOneWidget);
    expect(find.text('Подставить демокод'), findsNothing);
    await tester.enterText(field('recovery-code'), code);
    await tester.enterText(field('recovery-password'), after);
    await tester.enterText(field('recovery-repeat'), after);
    await tap(tester, 'Сменить пароль');
    expect(find.text('Новый резервный код'), findsOneWidget);
    await tap(tester, 'Перейти ко входу');
    expect(await api.read(), isNull);
    await tester.enterText(field('auth-password'), after);
    await tap(tester, 'Войти');
    await tap(tester, 'Пропустить');
    expect(find.text('У вас пока нет визиток'), findsOneWidget);
  });

  testWidgets(
    'narrow screen with enlarged text supports editing and cancelling',
    (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final api = DemoApi();
      await tester.pumpWidget(CardholderApp(api: api, store: api, demo: true));
      await tester.pumpAndSettle();
      await tap(tester, 'Забыли пароль?');
      await tester.enterText(field('recovery-email'), email);
      await tester.pumpAndSettle();
      expect(find.text('Подставить демокод'), findsNothing);
      await tap(tester, 'Сменить пароль');
      expect(find.text('Введите резервный код'), findsOneWidget);
      await tap(tester, 'Вернуться ко входу');
      expect(find.text('Вход'), findsOneWidget);
    },
  );
}
