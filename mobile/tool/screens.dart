import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart' show PointerScrollEvent;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:kartholder/app.dart';
import 'package:kartholder/data/cardholder_api.dart';
import 'package:kartholder/data/contact_qr.dart';
import 'package:kartholder/data/demo_api.dart';
import 'package:kartholder/data/session_store.dart';
import 'package:kartholder/data/photo_file.dart';
import 'package:kartholder/data/qr_scan.dart';
import 'package:kartholder/features/holder/card_list_options.dart';
import 'package:kartholder/features/holder/device_contacts_button.dart';
import 'package:kartholder/features/holder/photo_crop.dart';

import 'test_camera.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  // This tool runs as a widget test outside the test directory.
  // ignore: invalid_use_of_visible_for_testing_member
  FlutterSecureStorage.setMockInitialValues({});
  setUpAll(() async {
    for (final font in {
      'MaterialIcons': 'fonts/MaterialIcons-Regular.otf',
      'Golos Text': 'assets/fonts/GolosText-UI.ttf',
      'Unbounded': 'assets/fonts/Unbounded-Medium.ttf',
    }.entries) {
      await (FontLoader(font.key)..addFont(rootBundle.load(font.value))).load();
    }
    // Widget tests do not automatically load the platform emoji font.
    for (final (family, path) in [
      ('Apple Color Emoji', '/System/Library/Fonts/Apple Color Emoji.ttc'),
      ('Noto Color Emoji', '/usr/share/fonts/truetype/noto/NotoColorEmoji.ttf'),
    ]) {
      final file = File(path);
      if (await file.exists()) {
        final loader = FontLoader(family);
        loader.addFont(file.readAsBytes().then(ByteData.sublistView));
        await loader.load();
        break;
      }
    }
  });
  testWidgets('capture mobile screens from a complete user journey', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(780, 1688);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final frame = GlobalKey();
    final api = DemoApi();
    final store = MemorySessionStore();
    await tester.pumpWidget(
      RepaintBoundary(
        key: frame,
        child: CardholderApp(api: api, store: store, demo: true),
      ),
    );
    Future<void> capture(String name) async {
      await tester.pumpAndSettle();
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      final boundary =
          frame.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      await tester.runAsync(() async {
        final image = await boundary.toImage(pixelRatio: 2);
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        await File('../docs/screens/$name.png')
            .writeAsBytes(data!.buffer.asUint8List());
        image.dispose();
      });
    }

    Future<void> tap(Finder target) async {
      if (target.hitTestable().evaluate().isEmpty) {
        await tester.ensureVisible(target);
        await tester.pumpAndSettle();
      }
      await tester.tap(target);
      await tester.pumpAndSettle();
    }

    await tester.pumpAndSettle();
    await tester.runAsync(
      () => precacheImage(
        const AssetImage('assets/brand/symbol.png'),
        tester.element(find.byType(Scaffold)),
      ),
    );
    await capture('login');
    await tap(find.text('Забыли пароль?'));
    await capture('recovery');
    await tap(find.text('Вернуться ко входу'));
    await tap(find.text('Зарегистрироваться'));
    await capture('register');
    await tester.enterText(
      find.byKey(const Key('auth-email')),
      'owner@example.test',
    );
    await tester.enterText(
      find.byKey(const Key('auth-password')),
      'DemoCard2026!',
    );
    await tap(find.text('Создать аккаунт'));
    await capture('onboarding-add');
    await tap(find.text('Далее'));
    await capture('onboarding-stacks');
    await tap(find.text('Далее'));
    await capture('onboarding-qr');
    await tap(find.text('Готово'));
    await capture('empty');
    await tap(find.text('Как перенести контакты?'));
    await capture('transfer-help');
    await tap(find.text('Закрыть'));
    // Provide fictional contacts at the system picker boundary. The import
    // screen is shared with the VCF flow on iOS and Android.
    tester
        .widget<DeviceContactsButton>(find.byType(DeviceContactsButton))
        .onSelected(const [
          CardFields(
            fullName: 'Ирина Белова',
            company: 'Студия Маяк',
            email: 'irina@mayak.example',
          ),
          CardFields(
            fullName: 'Павел Орлов',
            company: 'Бюро Север',
            email: 'pavel@sever.example',
          ),
          CardFields(
            fullName: 'Анна Крылова',
            company: 'Форма',
            email: 'anna@forma.example',
          ),
        ]);
    await tester.pumpAndSettle();
    await tap(find.text('Павел Орлов'));
    await capture('import-list');
    await tap(find.byTooltip('Назад'));
    await tester.pumpAndSettle();
    await tap(find.byKey(const Key('empty-add')));
    await capture('new');
    await tap(find.text('Добавить визитку'));
    await capture('invalid');
    await tap(find.byTooltip('Назад'));
    await tester.pumpAndSettle();
    await tap(find.text('Профиль'));
    await tap(find.text('Выйти'));
    await tap(find.text('Войти в демо'));
    await tap(find.text('Пропустить'));
    // Image decoding runs outside the test clock. Wait for the visible
    // portraits before capturing the wallet and opening the first contact.
    final context = tester.element(find.byType(Scaffold));
    Future<void> waitForPortraits() async {
      final portraits = tester
          .widgetList<Image>(find.byType(Image))
          .map((image) => image.image)
          .whereType<MemoryImage>()
          .toSet();
      await tester.runAsync(() async {
        for (final portrait in portraits) {
          await precacheImage(portrait, context);
        }
      });
    }

    await waitForPortraits();
    await capture('holder');

    final deck = find.byKey(const Key('wallet-deck'));
    await tap(find.text('Профиль'));
    await waitForPortraits();
    await tap(find.text('Фактура картхолдера'));
    await capture('wallet-textures');
    await tap(find.text('Дымчатое стекло'));
    await tap(find.text('Визитки'));
    await waitForPortraits();
    await capture('wallet-glass');
    await tester.drag(deck, const Offset(0, 110));
    await tester.pumpAndSettle();
    expect(find.text('2 из ${DemoApi.seedCount}'), findsOneWidget);
    await capture('wallet-next');
    await tap(find.byTooltip('Скрыть телефон и почту'));
    await capture('wallet-hidden');
    await tap(find.byTooltip('Вернуть показ телефона и почты'));
    await tester.drag(deck, const Offset(0, -110));
    await tester.pumpAndSettle();
    expect(find.text('1 из ${DemoApi.seedCount}'), findsOneWidget);

    // Move the card back so later examples keep the original demo order.
    await tester.longPress(deck);
    await tester.pumpAndSettle();
    await tap(find.byTooltip('Переместить вправо'));
    await capture('wallet-move');
    await tap(find.byTooltip('Переместить влево'));
    await tap(find.text('Готово'));
    await tap(find.byTooltip('Как управлять стопкой'));
    await capture('wallet-help');
    await tap(find.text('Понятно'));

    tester.view.physicalSize = const Size(2280, 1520);
    await tester.pumpAndSettle();
    await tester.sendEventToBinding(
      PointerScrollEvent(
        position: tester.getCenter(deck),
        scrollDelta: const Offset(0, 120),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('2 из ${DemoApi.seedCount}'), findsOneWidget);
    await waitForPortraits();
    await capture('desktop');
    await tap(find.byTooltip('Предыдущая визитка'));
    tester.view.physicalSize = const Size(780, 1688);
    await tester.pumpAndSettle();
    await tap(find.text('Профиль'));
    await tap(find.text('Фактура картхолдера'));
    await tap(find.text('Гладкая'));
    await tap(find.text('Визитки'));
    await tap(find.text('Стопки'));
    await tap(find.text('Ближайшие дни рождения'));
    await waitForPortraits();
    await capture('birthdays');
    await tap(find.text('Все'));
    await tap(find.byTooltip('Поиск визиток'));
    await tester.enterText(find.byType(EditableText).first, 'портреты');
    await tester.pumpAndSettle();
    await capture('search-notes');
    await tap(find.byTooltip('Назад'));
    await tap(find.byTooltip('Сортировка'));
    await tap(
      find.widgetWithText(CheckedPopupMenuItem<CardOrder>, 'По алфавиту'),
    );
    await Scrollable.ensureVisible(
      tester.element(find.text('Все визитки')),
      alignment: .055,
    );
    await tester.pumpAndSettle();
    await waitForPortraits();
    await capture('alphabet');
    await tap(find.byTooltip('Сортировка'));
    await tap(
      find.widgetWithText(CheckedPopupMenuItem<CardOrder>, 'Как в стопке'),
    );
    await tap(find.byTooltip('Изменить порядок визиток'));
    await waitForPortraits();
    await capture('list-move');
    await tap(find.text('Готово'));
    await tap(find.byTooltip('Фильтры'));
    await tester.ensureVisible(find.text('Цвет визитки'));
    await tester.pumpAndSettle();
    await capture('filter-colors');
    await tap(find.text('Показать ${DemoApi.seedCount} визитку'));
    await tap(find.byIcon(Icons.wallet_rounded));
    await tap(find.byTooltip('Действия с визитками'));
    await capture('contact-display');
    await tap(find.text('Экспортировать все визитки в VCF'));
    await capture('export-confirm');
    await tap(find.text('Отмена'));
    await tap(find.byKey(const Key('my-card-qr')));
    await waitForPortraits();
    await capture('my-qr');
    await tap(find.text('Выбрать поля'));
    await capture('my-qr-fields');
    await tap(find.byTooltip('Отмена'));
    await tap(find.byTooltip('Закрыть QR-код'));
    await tap(find.byTooltip('Показать QR-код'));
    await capture('qr');
    await tap(find.text('Выбрать поля'));
    await tap(find.byKey(const ValueKey(QrField.company)));
    await capture('qr-fields');
    await tap(find.text('Применить'));
    await capture('qr-selected');
    await tap(find.byTooltip('Закрыть QR-код'));

    // Feed the actual screenshot through the image decoder, using a fixed
    // preview in place of hardware so the capture is reproducible.
    final qr = await tester.runAsync(() async {
      final bytes = await File('../docs/screens/qr-selected.png').readAsBytes();
      return PhotoFile.decode(bytes);
    });
    addTearDown(qr!.dispose);
    final camera = TestCamera()
      ..preview = RawImage(
        image: qr,
        fit: BoxFit.cover,
        alignment: const Alignment(0, -.12),
      );
    await tap(find.byTooltip('Сканировать QR-код'));
    await capture('scan');
    final code = await tester.runAsync(() => readQrImage(qr));
    camera.show(code!);
    await tester.pumpAndSettle();
    expect(find.text('Алиса Морозова'), findsOneWidget);
    expect(find.text('alisa@forma.example'), findsOneWidget);
    await capture('scan-review');
    await tap(find.byTooltip('Назад'));
    await tap(find.text('Не сохранять'));

    final personal = await tester.runAsync(() async {
      final image = await PhotoFile.decode(
        await File('../docs/screens/my-qr.png').readAsBytes(),
      );
      try {
        return await readQrImage(image);
      } finally {
        image.dispose();
      }
    });
    expect(contactFromQr(personal!)!.notes, contains('МФТИ'));
    await tap(find.byTooltip('Сканировать QR-код'));
    camera.show(personal);
    await tester.pumpAndSettle();
    await capture('my-qr-scan');
    await tap(find.byTooltip('Назад'));
    await tap(find.text('Не сохранять'));

    await tap(find.widgetWithText(ListTile, 'Алиса Морозова'));
    await tap(find.byTooltip('Добавить в избранное'));
    await capture('detail');
    await Scrollable.ensureVisible(
      tester.element(find.text('Ася Миронова')),
      alignment: .68,
    );
    await tester.pumpAndSettle();
    await waitForPortraits();
    await capture('colleagues');
    await tap(find.text('Добавить в стопку'));
    await tap(find.text('Создать стопку'));
    await tester.enterText(find.byKey(const Key('stack-name')), 'Работа');
    await capture('new-stack');
    await tap(find.text('Создать и добавить'));
    await capture('stack-picker');
    await tap(find.text('Готово'));
    await tap(find.byTooltip('Назад'));
    await tester.pumpAndSettle();
    await tap(find.byIcon(Icons.wallet_rounded));
    await tap(find.text('Избранное'));
    await capture('favorites');
    await tap(find.text('Стопки'));
    await capture('stacks');
    await tap(find.text('Работа'));
    await capture('stack');
    await tap(find.text('Все'));
    await tap(find.widgetWithText(ListTile, 'Алиса Морозова'));
    await tap(find.text('Редактировать'));
    await capture('edit');
    await tap(find.byKey(const Key('card-design')));
    await tap(find.text('Голография'));
    await tester.ensureVisible(find.byKey(const Key('card-design')));
    await capture('card-finish');
    await tap(find.text('Все 35'));
    await Scrollable.ensureVisible(
      tester.element(find.text('Цвет')),
      alignment: .04,
    );
    await capture('card-pattern');
    await tap(find.text('Софт-тач'));
    await tap(find.byKey(const Key('card-design')));
    await tester.ensureVisible(find.byKey(const Key('card-notes')));
    await capture('add-fields');
    await tap(find.byKey(const Key('add-social-profile')));
    await capture('pick-social');
    await tap(find.byTooltip('Отмена'));
    await tap(find.byKey(const Key('add-messenger')));
    await capture('pick-messenger');
    await tap(find.byTooltip('Отмена'));
    await tap(find.byTooltip('Назад'));
    await tester.pumpAndSettle();
    await tap(find.text('Удалить визитку'));
    await capture('delete');
    await tap(find.text('Отмена'));
    await tap(find.byTooltip('Назад'));
    await tester.pumpAndSettle();
    await tap(find.widgetWithText(ListTile, 'Вера Ким'));
    await tester.ensureVisible(find.text('Электронная почта'));
    await capture('contact-detail');
    await tap(find.text('Редактировать'));
    tester.view.physicalSize = const Size(780, 1768);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('card-notes')));
    await capture('contact-fields');
    tester.view.physicalSize = const Size(780, 1688);
    await tester.pumpAndSettle();
    await tap(find.byTooltip('Назад'));
    await tap(find.byTooltip('Назад'));
    await tap(find.text('Профиль'));
    await waitForPortraits();
    await capture('profile');
    await tap(find.byKey(const Key('profile-card')));
    await capture('my-card');
    await tap(find.byTooltip('Назад'));
    await tap(find.text('Сменить пароль'));
    await capture('change-password');
    await tap(find.text('Отмена'));
    await tap(find.text('Создать резервный код'));
    await capture('recovery-code');
    await tester.enterText(
      find.byKey(const Key('recovery-password')),
      DemoApi.password,
    );
    await tap(find.text('Создать код'));
    await tap(find.text('Готово'));
    await tap(find.text('Пересоздать резервный код'));
    await capture('replace-code');
    await tap(find.text('Отмена'));
    await tap(find.text('Визитки'));
    await tap(find.byTooltip('Добавить визитку'));
    await tap(find.byKey(const Key('card-kind-company')));
    await tester.enterText(
      find.byKey(const Key('card-company')),
      'Студия Маяк',
    );
    await tester.enterText(
      find.byKey(const Key('card-full-name')),
      'Ирина Белова',
    );
    await tester.enterText(find.byKey(const Key('card-position')), 'Директор');
    await tester.enterText(
      find.byKey(const Key('card-phone')),
      '+7 (999) 000-13-33',
    );
    await tester.enterText(
      find.byKey(const Key('card-email')),
      'info@mayak.example',
    );
    await Scrollable.ensureVisible(
      tester.element(find.text('Данные визитки')),
      alignment: .04,
    );
    await capture('company');
    await tap(find.text('Добавить визитку'));
    await tap(find.byKey(const Key('wallet-deck')));
    await capture('company-detail');
    await tap(find.byTooltip('Назад'));
    final session = (await store.read())!;
    final card = (await api.listCards(session))
        .firstWhere((c) => c.fields.fullName == 'Алиса Морозова');
    final source = (await tester.runAsync(() async {
      final portrait = await rootBundle.load('assets/demo/alisa.jpg');
      return PhotoFile.decode(Uint8List.sublistView(portrait));
    }))!;
    final cropped = tester
        .state<NavigatorState>(find.byType(Navigator))
        .push<Uint8List>(MaterialPageRoute(builder: (_) => PhotoCrop(source)));
    await tester.pumpAndSettle();
    await tap(find.byTooltip('Увеличить фото'));
    await capture('photo-crop');
    // Let the cropper encode the selected area outside the test clock.
    final save = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Готово'),
    );
    await tester.runAsync(save.onPressed! as Future<void> Function());
    await tester.pumpAndSettle();
    final bytes = (await cropped)!;
    await api.setPhoto(session, card, bytes);
    await tester.runAsync(
      () => precacheImage(
        MemoryImage(bytes),
        tester.element(find.byType(Scaffold)),
      ),
    );
    await tap(find.byTooltip('Обновить визитки'));
    await tap(find.widgetWithText(ListTile, 'Алиса Морозова'));
    await capture('photo-detail');
    await tap(find.byTooltip('Назад'));
    await tap(find.byTooltip('Добавить визитку'));
    await tester.enterText(
      find.byKey(const Key('card-full-name')),
      'Алиса Морозова',
    );
    await tester.enterText(
      find.byKey(const Key('card-email')),
      'alisa@forma.example',
    );
    await tap(find.text('Добавить визитку'));
    await tap(find.byTooltip('Действия с визитками'));
    await tap(find.text('Поиск дубликатов'));
    await capture('duplicates');
    await tap(find.text('Сравнить визитки'));
    await capture('merge-cards');
    await tester.ensureVisible(find.text('Оформление'));
    await capture('merge-design');
  });
}
