import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter_test/flutter_test.dart';
import 'package:kartholder/app.dart';
import 'package:kartholder/data/cardholder_api.dart';
import 'package:kartholder/data/contact_qr.dart';
import 'package:kartholder/data/demo_api.dart';
import 'package:kartholder/data/qr_scan.dart';
import 'package:kartholder/data/session_store.dart';
import 'package:material_ui/material_ui.dart';

Future<void> open(WidgetTester tester, DemoApi api, Session session) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  final store = MemorySessionStore();
  await store.write(session);
  await tester.pumpWidget(CardholderApp(api: api, store: store, demo: true));
  await tester.pumpAndSettle();
}

Future<void> tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<CardFields> scan(WidgetTester tester) async {
  final view = find
      .ancestor(
        of: find.byKey(const Key('contact-qr')),
        matching: find.byType(RepaintBoundary),
      )
      .first;
  final boundary = tester.renderObject<RenderRepaintBoundary>(view);
  final text = await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 2);
    try {
      return await readQrImage(image);
    } finally {
      image.dispose();
    }
  });
  return contactFromQr(text!)!;
}

void main() {
  final shortcut = find.byKey(const Key('my-card-qr'));
  final preview = find.byKey(const Key('profile-card'));
  final close = find.byTooltip('Закрыть QR-код');
  final name = find.byKey(const Key('card-full-name'));
  const linkedin = 'https://www.linkedin.com/in/avslyv/';

  testWidgets(
    'one tap shares the demo project, but edited notes require explicit selection',
    (tester) async {
      final api = DemoApi();
      final session = await api.login(DemoApi.email, DemoApi.password);
      await open(tester, api, session);
      final original = await api.listCards(session);
      await tester.tap(shortcut);
      await tester.pumpAndSettle();
      final fields = await scan(tester);
      expect(fields.fullName, 'Артём');
      expect(fields.company, 'МТС');
      expect(fields.position, 'Lead Go');
      expect(fields.url, linkedin);
      final project = (await api.loadCards(session)).personal!.fields.notes;
      expect(project, contains('Технические основы продуктового менеджмента'));
      expect(fields.notes, project);
      expect(fields.email, isEmpty);
      expect(find.text('Lead Go · МТС'), findsOneWidget);
      await tap(tester, find.text('Выбрать поля'));
      await tap(tester, find.byKey(const ValueKey(QrField.company)));
      await tap(tester, find.byKey(const ValueKey(QrField.notes)));
      await tap(tester, find.text('Применить'));
      expect(find.text('Lead Go · МТС'), findsNothing);
      final reduced = await scan(tester);
      expect(reduced.company, isEmpty);
      expect(reduced.notes, isEmpty);
      await tap(tester, close);
      expect(find.text('1 из ${DemoApi.seedCount}'), findsOneWidget);
      await tap(tester, find.text('Профиль'));
      expect(find.text('Lead Go · МТС'), findsOneWidget);
      await tap(tester, preview);
      expect(find.text(linkedin), findsOneWidget);
      expect(
        find.textContaining('Технические основы продуктового менеджмента'),
        findsOneWidget,
      );
      expect(find.text('Добавить в стопку'), findsNothing);
      expect(find.byTooltip('Добавить в избранное'), findsNothing);
      await tap(tester, find.text('Редактировать'));
      await tester.enterText(name, 'Артём Л.');
      await tap(tester, find.text('Сохранить изменения'));
      expect(find.text('Артём Л.'), findsOneWidget);
      await tap(tester, find.byTooltip('Показать QR-код'));
      final fromDetails = await scan(tester);
      expect(fromDetails.url, linkedin);
      expect(fromDetails.notes, project);
      await tap(tester, close);
      await tap(tester, find.byTooltip('Назад'));
      expect(find.text('Артём Л.'), findsOneWidget);
      await tap(tester, find.byTooltip('Редактировать мою визитку'));
      await tester.enterText(find.byKey(const Key('card-position')), 'Go Lead');
      const private = 'Моя заметка\nТолько с разрешения';
      await tester.enterText(find.byKey(const Key('card-notes')), private);
      await tap(tester, find.text('Сохранить изменения'));
      expect(find.text('Go Lead · МТС'), findsOneWidget);
      await tap(tester, shortcut);
      final updated = await scan(tester);
      expect(updated.fullName, 'Артём Л.');
      expect(updated.position, 'Go Lead');
      expect(updated.notes, isEmpty);
      await tap(tester, find.text('Выбрать поля'));
      await tap(tester, find.byKey(const ValueKey(QrField.notes)));
      await tap(tester, find.text('Применить'));
      expect((await scan(tester)).notes, private);
      await tap(tester, close);
      expect(preview, findsOneWidget);
      expect(await api.listCards(session), original);
    },
  );

  testWidgets(
    'empty shortcut creates a personal card and shows its QR without adding to contacts',
    (tester) async {
      final api = DemoApi();
      final session = await api.register('new@example.test', 'myPassword!');
      await open(tester, api, session);
      await tap(tester, shortcut);
      expect(find.text('Импортировать из VCF'), findsNothing);
      await tap(tester, find.text('Создать мою визитку'));
      expect(find.text('Введите имя'), findsOneWidget);
      await tester.enterText(name, 'Ирина');
      await tester.enterText(find.byKey(const Key('card-notes')), 'Личное');
      await tap(tester, find.text('Создать мою визитку'));
      final fields = await scan(tester);
      expect(fields.fullName, 'Ирина');
      expect(fields.notes, isEmpty);
      expect(fields.email, isEmpty);
      await tap(tester, close);
      expect(find.text('У вас пока нет визиток'), findsOneWidget);
      await tap(tester, find.text('Профиль'));
      await tap(tester, preview);
      await tap(tester, find.text('Удалить визитку'));
      await tap(tester, find.text('Удалить'));
      expect((await api.loadCards(session)).personal, isNull);
      await tap(tester, find.text('Создать мою визитку'));
      await tester.enterText(name, 'Анна');
      await tap(tester, find.text('Создать мою визитку'));
      expect(find.text('Анна'), findsOneWidget);
      expect(await api.listCards(session), isEmpty);
      await tap(tester, find.text('Визитки'));
      await tap(tester, shortcut);
      expect((await scan(tester)).fullName, 'Анна');
    },
  );
}
