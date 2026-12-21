// Regression cases from the independent review. No network or real contacts.
import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:kartholder/app.dart';
import 'package:kartholder/data/cardholder_api.dart';
import 'package:kartholder/data/demo_api.dart';
import 'package:kartholder/data/photo_cache.dart';
import 'package:kartholder/data/session_store.dart';
import 'package:kartholder/features/holder/card_editor.dart';
import 'package:material_ui/material_ui.dart';

class _ScenarioApi extends DemoApi {
  bool mixedFailure = false;
  int cardsStatus = 500;
  int stacksStatus = 401;
  bool loseNextCreateResponse = false;
  int loads = 0;
  int downloads = 0;
  final photos = Completer<Uint8List>();

  @override
  Future<CardCollection> loadCards(Session session) async {
    loads++;
    if (mixedFailure) throw ApiFailure('cards', status: cardsStatus);
    return super.loadCards(session);
  }

  @override
  Future<List<CardStack>> listStacks(Session session) async {
    if (mixedFailure) {
      await Future.delayed(const Duration(milliseconds: 20));
      throw ApiFailure('stacks', status: stacksStatus);
    }
    return super.listStacks(session);
  }

  @override
  Future<ContactCard> createCard(
    Session session,
    CardFields fields, {
    bool personal = false,
  }) async {
    final result = await super.createCard(session, fields, personal: personal);
    if (loseNextCreateResponse) {
      loseNextCreateResponse = false;
      throw const ApiFailure('Сервер не ответил вовремя. Попробуйте ещё раз.');
    }
    return result;
  }

  @override
  Future<Uint8List> getPhoto(Session session, String id) {
    downloads++;
    return photos.future;
  }
}

class _Store extends MemorySessionStore {
  int clears = 0;
  @override
  Future<void> clear() {
    clears++;
    return super.clear();
  }
}

Future<(_ScenarioApi, _Store, Session)> _open(WidgetTester tester) async {
  tester.view.physicalSize = const Size(414, 960);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final api = _ScenarioApi();
  final session = await api.register('test@example.test', 'ThisIsFake');
  await api.createCard(session, const CardFields(fullName: 'Анна'));
  final store = _Store();
  await store.write(session);
  await tester.pumpWidget(CardholderApp(api: api, store: store, demo: false));
  await tester.pumpAndSettle();
  expect(find.widgetWithText(ListTile, 'Анна'), findsOneWidget);
  return (api, store, session);
}

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.tap(target);
  await tester.pumpAndSettle();
}

void main() {
  for (final second in [401, 500]) {
    testWidgets('401 then $second closes private routes exactly once', (
      tester,
    ) async {
      final (api, store, _) = await _open(tester);
      api.mixedFailure = true;
      api.cardsStatus = 401;
      api.stacksStatus = second;
      await _tap(tester, find.byTooltip('Обновить визитки'));
      expect(store.clears, 1);
      expect(await store.read(), isNull);
      expect(find.text('Срок сеанса истёк. Войдите снова.'), findsOneWidget);
      expect(find.widgetWithText(ListTile, 'Анна'), findsNothing);
    });
  }
  testWidgets('A 401 still ends the session when another request fails first', (
    tester,
  ) async {
    final (api, store, _) = await _open(tester);
    api.mixedFailure = true;
    await _tap(tester, find.byTooltip('Обновить визитки'));
    expect(store.clears, 1);
    expect(find.text('Срок сеанса истёк. Войдите снова.'), findsOneWidget);
    expect(await store.read(), isNull);
    expect(find.widgetWithText(ListTile, 'Анна'), findsNothing);
  });

  testWidgets(
    'A manual retry after an ambiguous create should not duplicate the contact',
    (tester) async {
      final (api, _, session) = await _open(tester);
      api.loseNextCreateResponse = true;
      await _tap(tester, find.byTooltip('Добавить визитку'));
      await tester.enterText(
        find.byKey(const Key('card-full-name')),
        'Контакт',
      );
      await tester.pumpAndSettle();
      await _tap(tester, find.text('Добавить визитку'));
      Future<int> copies() async =>
          (await api.listCards(session))
              .where((c) => c.fields.fullName == 'Контакт')
              .length;
      expect(await copies(), 1);
      // If the app already reconciled the response, the editor may have closed.
      if (find.byType(CardEditor).evaluate().isNotEmpty &&
          find.text('Добавить визитку').evaluate().isNotEmpty) {
        await _tap(tester, find.text('Добавить визитку'));
      }
      expect(await copies(), 1);
    },
  );

  testWidgets('Closing the add route must not override a fresher list', (
    tester,
  ) async {
    final (api, _, session) = await _open(tester);
    final second = await api.login(session.email, 'ThisIsFake');
    await _tap(tester, find.byTooltip('Добавить визитку'));
    // Exercise the same callback that records a successful POST while the
    // editor is open, e.g. before the user finishes a photo or batch import.
    final editor = tester.widget<CardEditor>(find.byType(CardEditor));
    final card = await editor.onSave(
      const CardFields(fullName: 'Удалённая'),
      null,
    );
    await api.deleteCard(second, card.id);
    final previousLoads = api.loads;
    await tester.pump(const Duration(seconds: 31));
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pumpAndSettle();
    expect(api.loads, greaterThan(previousLoads));
    expect(
      (await api.listCards(session)).where((c) => c.id == card.id),
      isEmpty,
    );
    await _tap(tester, find.byTooltip('Назад'));
    expect(find.widgetWithText(ListTile, 'Удалённая'), findsNothing);
  });

  test('Coalesce an unfinished download even after 48 other photos', () async {
    final api = _ScenarioApi();
    final session = await api.register('test@example.test', 'ThisIsFake');
    final cache = PhotoCache(api, session);
    final items = List.generate(
      49,
      (i) => ContactCard(
        id: '$i',
        fields: const CardFields(fullName: 'Анна'),
        photoVersion: 'v',
      ),
    );
    for (final card in items) {
      unawaited(cache.load(card));
    }
    unawaited(cache.load(items.first));
    await Future.delayed(Duration.zero);
    expect(api.downloads, lessThanOrEqualTo(items.length));
  });
}
