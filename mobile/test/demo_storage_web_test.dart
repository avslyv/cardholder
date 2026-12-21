@TestOn('browser')
library;

import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:kartholder/data/cardholder_api.dart';
import 'package:kartholder/data/demo_api.dart';
import 'package:kartholder/data/demo_storage_web.dart';
import 'package:web/web.dart' as web;

void main() {
  const key = 'kartholder.demo.v1';
  const legacyId = '95dca6bb-2829-45ed-834b-04a241c324de';
  final local = web.window.localStorage;
  final tab = web.window.sessionStorage;
  final cookie = '$key.session.${Uri.base.port}';

  void clearDemo() {
    for (final storage in [local, tab]) {
      for (var i = storage.length - 1; i >= 0; i--) {
        final name = storage.key(i)!;
        if (name == key || name.startsWith('$key.')) storage.removeItem(name);
      }
    }
    web.document.cookie = '$cookie=; Max-Age=0; Path=/';
  }

  DemoApi open() => DemoApi(storage: openDemoStorage()!);

  setUp(clearDemo);
  tearDown(clearDemo);

  test(
    'personal card edits persist after reopening the browser demo',
    () async {
      final api = open();
      final session = await api.login(DemoApi.email, DemoApi.password);
      await api.write(session);
      final personal = (await api.loadCards(session)).personal!;
      expect(personal.fields.url, 'https://www.linkedin.com/in/avslyv/');
      await api.replaceCard(
        session,
        personal.id,
        const CardFields(
          fullName: 'Лена',
          design: CardDesign(finish: CardFinish.metal),
        ),
      );
      final reopened = open();
      final collection = await reopened.loadCards((await reopened.read())!);
      expect(collection.personal!.fields.fullName, 'Лена');
      expect(collection.personal!.fields.design.finish, CardFinish.metal);
      expect(collection.cards, hasLength(DemoApi.seedCount));
    },
  );

  test('login survives cookie expiry until explicit logout', () async {
    final api = open();
    const email = 'holder@example.test';
    const password = 'TestPassword2026!';
    final owner = await api.register(email, password);
    await api.write(owner);
    final card = await api.createCard(owner, const CardFields(fullName: 'Ира'));
    final favorites = (await api.listStacks(owner)).single;
    await api.setMembership(owner, favorites.id, card.id, present: true);
    final work = await api.createStack(owner, 'Работа', cardId: card.id);
    final photo = Uint8List.fromList([1, 2, 3]);
    await api.setPhoto(owner, card, photo);

    expect(web.document.cookie, contains('$cookie='));
    expect(web.document.cookie, isNot(contains('holder@')));
    expect(local.getItem(key), isNot(contains(password)));
    expect(tab.getItem(key), isNull);
    web.document.cookie = '$cookie=; Max-Age=0; Path=/';
    final reopened = open();
    final restored = (await reopened.read())!;
    expect(restored.email, email);
    expect(reopened.persistence, DemoPersistence.cardsAndSession);
    expect(web.document.cookie, contains('$cookie='));
    expect(await reopened.getPhoto(restored, card.id), photo);
    expect((await reopened.listStacks(restored)).first.cardIds, {card.id});
    await reopened.logout(restored);
    expect(web.document.cookie, isNot(contains('$cookie=')));
    expect(local.getItem('$key.active'), isNull);
    expect(local.getItem('$key.login'), isNull);

    final signedOut = open();
    expect(await signedOut.read(), isNull);
    final again = await signedOut.login(email, password);
    expect((await signedOut.listCards(again)).single.fields.fullName, 'Ира');
    expect(await signedOut.getPhoto(again, card.id), photo);
    final stacks = await signedOut.listStacks(again);
    expect(stacks.map((s) => s.id), [favorites.id, work.id]);
    expect(stacks.last.cardIds, {card.id});
  });

  Future<void> seedLegacyLogin() async {
    final api = open();
    final session = await api.login(DemoApi.email, DemoApi.password);
    await api.write(session);
    await api.logout(session);
    local.setItem('$key.active', '$legacyId:${DemoApi.email}');
  }

  test(
    'a valid seven-day session is upgraded once without a new login',
    () async {
      await seedLegacyLogin();
      web.document.cookie = '$cookie=$legacyId; Max-Age=604800; Path=/';
      expect((await open().read())!.email, DemoApi.email);
      expect(local.getItem('$key.active'), isNull);
      web.document.cookie = '$cookie=; Max-Age=0; Path=/';
      final restored = open();
      final session = (await restored.read())!;
      expect(session.email, DemoApi.email);
      await restored.logout(session);
      web.document.cookie = '$cookie=$legacyId; Path=/';
      expect(await open().read(), isNull);
    },
  );

  test('an expired or mismatched legacy login is not revived', () async {
    for (final id in [null, 'unrelated']) {
      await seedLegacyLogin();
      if (id != null) web.document.cookie = '$cookie=$id; Path=/';
      expect(await open().read(), isNull);
      expect(local.getItem(key), isNotNull);
      expect(local.getItem('$key.active'), isNull);
    }
  });

  test('signing out of an old tab leaves a newer login intact', () async {
    final old = open();
    final demo = await old.login(DemoApi.email, DemoApi.password);
    await old.write(demo);
    final current = open();
    final owner = await current.register(
      'new@example.test',
      'TestPassword2026!',
    );
    await current.write(owner);
    await old.logout(demo);
    expect((await open().read())!.email, owner.email);
  });

  test(
    'upgrading an open tab preserves the account, cards and photos',
    () async {
      final api = open();
      final owner = await api.login(DemoApi.email, DemoApi.password);
      await api.write(owner);
      final card = await api.createCard(
        owner,
        const CardFields(fullName: 'Лев'),
      );
      final bytes = Uint8List.fromList([4, 5, 6]);
      await api.setPhoto(owner, card, bytes);
      final photoKey = '$key.photo.${card.id}';
      tab.setItem(key, local.getItem(key)!);
      tab.setItem(photoKey, local.getItem(photoKey)!);
      tab.setItem('$key.active', owner.email);
      tab.setItem('unrelated', 'keep');
      addTearDown(() => tab.removeItem('unrelated'));
      local.removeItem(key);
      local.removeItem(photoKey);
      await api.clear();

      final upgraded = open();
      final session = (await upgraded.read())!;
      expect(await upgraded.getPhoto(session, card.id), bytes);
      expect(tab.getItem(key), isNull);
      expect(tab.getItem(photoKey), isNull);
      expect(tab.getItem('unrelated'), 'keep');
      expect((await open().read())!.email, owner.email);
    },
  );

  test('a stale tab cannot overwrite newer cards or photos', () async {
    final api = open();
    final owner = await api.login(DemoApi.email, DemoApi.password);
    await api.write(owner);
    final other = open();
    final otherOwner = (await other.read())!;
    final card = (await api.listCards(owner)).first;
    final id = card.id;
    final bytes = Uint8List.fromList([7, 8, 9]);
    await api.setPhoto(owner, card, bytes);
    await expectLater(
      other.deleteCard(otherOwner, id),
      throwsA(isA<ApiFailure>()),
    );
    expect(await api.getPhoto(owner, id), bytes);
  });
}
