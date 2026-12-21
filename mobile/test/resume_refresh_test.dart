import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:kartholder/app.dart';
import 'package:kartholder/data/cardholder_api.dart';
import 'package:kartholder/data/demo_api.dart';
import 'package:kartholder/data/session_store.dart';
import 'package:kartholder/features/holder/card_details.dart';
import 'package:kartholder/features/holder/contact_widgets.dart';
import 'package:material_ui/material_ui.dart';

class _Api extends DemoApi {
  int lists = 0;
  int photos = 0;
  Completer<CardCollection>? delayed;

  @override
  Future<CardCollection> loadCards(Session session) {
    lists++;
    return delayed?.future ?? super.loadCards(session);
  }

  @override
  Future<Uint8List> getPhoto(Session session, String id) {
    photos++;
    return super.getPhoto(session, id);
  }
}

Future<(_Api, Session, ContactCard)> _show(WidgetTester tester) async {
  tester.view.physicalSize = const Size(414, 960);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final api = _Api();
  final session = await api.register('owner@example.com', 'myPassword!');
  final other = await api.login(session.email, 'myPassword!');
  final card = await api.createCard(other, const CardFields(fullName: 'Анна'));
  final store = MemorySessionStore();
  await store.write(session);
  await tester.pumpWidget(CardholderApp(api: api, store: store, demo: false));
  await tester.pumpAndSettle();
  expect(api.lists, 1);
  return (api, other, card);
}

void _resume(WidgetTester tester) {
  final change = tester.binding.handleAppLifecycleStateChanged;
  change(AppLifecycleState.inactive);
  change(AppLifecycleState.hidden);
  change(AppLifecycleState.paused);
  change(AppLifecycleState.hidden);
  change(AppLifecycleState.inactive);
  change(AppLifecycleState.resumed);
}

void main() {
  testWidgets('only a return from background after 30s refreshes the list', (
    tester,
  ) async {
    final (api, _, _) = await _show(tester);
    await tester.pump(const Duration(seconds: 29));
    _resume(tester);
    expect(api.lists, 1);
    await tester.pump(const Duration(seconds: 1));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    expect(api.lists, 1);
    _resume(tester);
    await tester.pumpAndSettle();
    expect(api.lists, 2);
    _resume(tester);
    expect(api.lists, 2);
    await tester.pump(const Duration(seconds: 20));
    await tester.tap(find.byTooltip('Обновить визитки'));
    await tester.pumpAndSettle();
    expect(api.lists, 3);
    await tester.pump(const Duration(seconds: 15));
    _resume(tester);
    expect(api.lists, 3);
    await tester.pump(const Duration(minutes: 2));
    expect(api.lists, 3);
    await tester.pumpWidget(const SizedBox());
    _resume(tester);
    expect(api.lists, 3);
  });

  testWidgets('resume coalesces in-flight requests and keeps data on failure', (
    tester,
  ) async {
    final (api, _, _) = await _show(tester);
    api.delayed = Completer();
    await tester.pump(const Duration(seconds: 30));
    _resume(tester);
    await tester.pump(const Duration(seconds: 31));
    _resume(tester);
    expect(api.lists, 2);
    api.delayed!.completeError(const ApiFailure('Нет сети'));
    api.delayed = null;
    await tester.pumpAndSettle();
    expect(find.text('Нет сети'), findsOneWidget);
    expect(find.widgetWithText(ListTile, 'Анна'), findsOneWidget);
    _resume(tester);
    await tester.pumpAndSettle();
    expect(api.lists, 3);
    expect(find.text('Нет сети'), findsNothing);
  });

  testWidgets(
    'an open card follows remote changes without downloading unchanged photos',
    (tester) async {
      final (api, other, card) = await _show(tester);
      await tester.tap(find.widgetWithText(ListTile, 'Анна'));
      await tester.pumpAndSettle();
      final avatar = find.descendant(
        of: find.byType(CardDetails),
        matching: find.byType(ContactAvatar),
      );
      Future<void> refresh() async {
        await tester.pump(const Duration(seconds: 30));
        _resume(tester);
        await tester.pumpAndSettle();
      }

      final image = img.Image(width: 32, height: 32);
      final first = await api.setPhoto(other, card, img.encodeJpg(image));
      await refresh();
      expect(
        tester.widget<ContactAvatar>(avatar).card.photoVersion,
        first.photoVersion,
      );
      expect(api.photos, 1);
      await api.replaceCard(
        other,
        card.id,
        const CardFields(fullName: 'Анна Левина'),
      );
      await refresh();
      expect(find.text('Анна Левина'), findsOneWidget);
      expect(api.photos, 1);
      img.fill(image, color: img.ColorRgb8(255, 0, 0));
      final second = await api.setPhoto(other, first, img.encodeJpg(image));
      await refresh();
      expect(
        tester.widget<ContactAvatar>(avatar).card.photoVersion,
        second.photoVersion,
      );
      expect(api.photos, 2);
      await api.setPhoto(other, second, null);
      await refresh();
      expect(tester.widget<ContactAvatar>(avatar).card.photoVersion, isNull);
      expect(api.photos, 2);
      await api.deleteCard(other, card.id);
      await refresh();
      expect(find.text('Визитка удалена.'), findsOneWidget);
      await tester.tap(find.byTooltip('Назад'));
      await tester.pumpAndSettle();
      expect(find.text('У вас пока нет визиток'), findsOneWidget);
    },
  );

  testWidgets('a stale editor cannot delete a newer photo after refresh', (
    tester,
  ) async {
    final (api, other, card) = await _show(tester);
    final image = img.Image(width: 32, height: 32);
    final first = await api.setPhoto(other, card, img.encodeJpg(image));
    await tester.pump(const Duration(seconds: 30));
    _resume(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ListTile, 'Анна'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Редактировать'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Удалить фото'));
    await tester.pumpAndSettle();

    img.fill(image, color: img.ColorRgb8(255, 0, 0));
    final newer = await api.setPhoto(other, first, img.encodeJpg(image));
    await tester.pump(const Duration(seconds: 30));
    _resume(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Сохранить изменения'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Фото изменилось'), findsOneWidget);
    expect(find.text('Сохранить изменения'), findsOneWidget);
    expect(
      (await api.listCards(other)).single.photoVersion,
      newer.photoVersion,
    );
  });

  testWidgets('a remote deletion leaves the editor draft intact', (
    tester,
  ) async {
    final (api, other, card) = await _show(tester);
    await tester.tap(find.widgetWithText(ListTile, 'Анна'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Редактировать'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('card-full-name')),
      'Мой черновик',
    );
    await api.deleteCard(other, card.id);
    await tester.pump(const Duration(seconds: 30));
    _resume(tester);
    await tester.pumpAndSettle();
    expect(find.text('Мой черновик'), findsOneWidget);
    await tester.tap(find.byTooltip('Назад'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Не сохранять'));
    await tester.pumpAndSettle();
    expect(find.text('Визитка удалена.'), findsOneWidget);
  });

  testWidgets('a late resume response cannot replace a draft or a newer save', (
    tester,
  ) async {
    final (api, _, card) = await _show(tester);
    await tester.tap(find.widgetWithText(ListTile, 'Анна'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Редактировать'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('card-full-name')),
      'Анна Левина',
    );
    await tester.pump(const Duration(seconds: 30));
    api.delayed = Completer();
    _resume(tester);
    await tester.pump();
    expect(api.lists, 2);
    expect(find.text('Анна Левина'), findsOneWidget);
    await tester.tap(find.text('Сохранить изменения'));
    await tester.pumpAndSettle();
    api.delayed!.complete((cards: [card], personal: null));
    await tester.pumpAndSettle();
    expect(find.text('Анна Левина'), findsOneWidget);
    await tester.tap(find.byTooltip('Назад'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(ListTile, 'Анна Левина'), findsOneWidget);
  });
}
