import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:image/image.dart' as img;
import 'package:kartholder/data/photo_cache.dart';
import 'package:kartholder/data/cardholder_api.dart';
import 'package:kartholder/data/rest_api.dart';
import 'package:kartholder/data/demo_api.dart';

void main() {
  const origin = String.fromEnvironment('TEST_API');
  if (origin.isEmpty) return;
  // Share two sessions so the complete suite stays within the 20 auth
  // requests per minute allowed by a fresh API instance.
  group('two devices', () {
    final client = http.Client();
    final api = RestApi(Uri.parse(origin), client);
    late Session owner;
    late Session second;
    setUpAll(() async {
      final email =
          'devices-${DateTime.now().microsecondsSinceEpoch}@example.test';
      const password = 'TestPassword!';
      owner = await api.register(email, password);
      second = await api.login(email, password);
    });
    tearDownAll(() async {
      await api.logout(owner);
      await api.logout(second);
      client.close();
    });
    test('a lost creation reply, a second device and an old edit', () async {
      final fields = CardFields(fullName: 'Анна', draftId: newCardId());
      await api.createCard(owner, fields); // Discard the first response.
      final saved = await api.createCard(owner, fields);
      expect(saved.id, fields.draftId);
      expect((await api.listCards(second)).single.id, saved.id);
      await api.replaceCard(
        second,
        saved.id,
        const CardFields(fullName: 'Анна Ли'),
        expectedUpdatedAt: saved.updatedAt,
      );
      await expectLater(
        api.replaceCard(
          owner,
          saved.id,
          fields,
          expectedUpdatedAt: saved.updatedAt,
        ),
        throwsA(isA<ApiFailure>().having((e) => e.status, 'conflict', 409)),
      );
      expect((await api.listCards(owner)).single.fields.fullName, 'Анна Ли');
      await expectLater(
        api.createCard(owner, fields),
        throwsA(isA<ApiFailure>().having((e) => e.status, 'conflict', 409)),
      );
      await api.deleteCard(second, saved.id);
      expect(await api.listCards(owner), isEmpty);
      final recreated = await api.createCard(owner, fields);
      expect(recreated.id, saved.id);
      expect((await api.listCards(second)).single.fields.fullName, 'Анна');
      await api.deleteCard(owner, saved.id);
    });
    test('only the device that saw the current photo can change it', () async {
      final card = await api.createCard(
        owner,
        const CardFields(fullName: 'Ира'),
      );
      addTearDown(() => api.deleteCard(owner, card.id));
      final image = img.Image(width: 320, height: 320);
      final black = img.encodeJpg(image);
      final first = await api.setPhoto(owner, card, black);
      final other = (await api.listCards(second)).single;
      img.fill(image, color: img.ColorRgb8(255, 0, 0));
      final red = img.encodeJpg(image);
      final latest = await api.setPhoto(second, other, red);
      // Repeating the same request after losing its reply is harmless.
      final retried = await api.setPhoto(second, other, red);
      expect(retried.updatedAt, latest.updatedAt);
      final conflict = throwsA(
        isA<ApiFailure>()
            .having((e) => e.status, 'status', 409)
            .having((e) => e.message, 'message', contains('Фото изменилось')),
      );
      await expectLater(api.setPhoto(owner, first, null), conflict);
      await expectLater(api.setPhoto(owner, first, black), conflict);
      await expectLater(api.setPhoto(owner, card, black), conflict);
      final current = (await api.listCards(owner)).single;
      expect(current.photoVersion, latest.photoVersion);
      expect(current.updatedAt, latest.updatedAt);
      final removed = await api.setPhoto(owner, current, null);
      expect(removed.photoVersion, isNull);
      await expectLater(api.setPhoto(second, latest, red), conflict);
    });

    test('web demo, editor and Go agree on URLs', () async {
      final demo = DemoApi();
      final local = await demo.register('urls@example.test', 'Apassword!');
      for (final (url, valid) in [
        ('https://@example.org', false),
        ('https://user:pass@example.org', false),
        ('https://example.org?q=10%', false),
        ('https://example.org?q=%GG', false),
        for (final char in ['|', '{', '}', ']', '^', '`', '<', '>', '"'])
          ('https://a${char}b.example/', false),
        for (final port in [
          '-1',
          '+1',
          '0x12',
          '65536',
          '9999999999999999999999',
        ])
          ('http://example.org:$port/', false),
        ('http://[::1]:65535/', true),
        ('HTTPS://пример.рф:443/путь', true),
        ('https://example.org?q=a|b', true),
        ('https://example.org/путь?q=10%25#@name', true),
        ('http://example.org:8080/a@b', true),
        ('https://example.org?q=me@example.org', true),
      ]) {
        final fields = CardFields(fullName: 'Контакт', url: url);
        expect(InputRules.card(fields) == null, valid, reason: url);
        for (final (client, session) in [
          (demo as CardholderApi, local),
          (api, owner),
        ]) {
          if (valid) {
            final c = await client.createCard(session, fields);
            expect(c.fields.url, url);
            await client.deleteCard(session, c.id);
          } else {
            await expectLater(
              client.createCard(session, fields),
              throwsA(isA<ApiFailure>().having((e) => e.status, 'status', 400)),
            );
          }
        }
      }
    });
    test('stacks and personal cards stay separate across sessions', () async {
      final card = await api.createCard(
        owner,
        const CardFields(fullName: 'Анна'),
      );
      final favorites = (await api.listStacks(owner)).single;
      expect(favorites.isFavorites, isTrue);
      await api.setMembership(owner, favorites.id, card.id, present: true);
      final stack = await api.createStack(owner, 'Команда', cardId: card.id);
      await api.renameStack(owner, stack.id, 'Работа');
      final session = second;
      await _checkPersonalCard(api, owner, session, card);
      final stacks = await api.listStacks(session);
      expect(stacks.map((s) => s.name), ['Избранное', 'Работа']);
      expect(stacks.every((s) => s.cardIds.contains(card.id)), isTrue);
      await api.setMembership(session, favorites.id, card.id, present: false);
      await api.deleteStack(session, stack.id);
      expect((await api.listStacks(session)).single.cardIds, isEmpty);
      expect((await api.listCards(session)).single.id, card.id);
      await api.deleteCard(session, card.id);
    });
  });
  test(
    'a recovery code replaces the password and revokes existing sessions',
    () async {
      final client = http.Client();
      addTearDown(client.close);
      final api = RestApi(Uri.parse(origin), client);
      final email =
          'reset-${DateTime.now().microsecondsSinceEpoch}@example.test';
      const original = 'Локальный тест!';
      const updated = 'Новый тестовый пароль';
      final owner = await api.register(email, original);
      final forbidden = throwsA(
        isA<ApiFailure>().having((e) => e.status, 'status', 403),
      );
      final expired = throwsA(
        isA<ApiFailure>().having((e) => e.status, 'status', 401),
      );
      await expectLater(api.issueRecoveryCode(owner, updated), forbidden);
      expect(await api.hasRecoveryCode(owner), isFalse);
      final previous = await api.issueRecoveryCode(owner, original);
      expect(await api.hasRecoveryCode(owner), isTrue);
      await expectLater(
        api.issueRecoveryCode(owner, original),
        throwsA(isA<ApiFailure>().having((e) => e.status, 'status', 409)),
      );
      final code = await api.issueRecoveryCode(owner, original, replace: true);
      await expectLater(api.resetPassword(email, previous, updated), forbidden);
      const intermediate = 'Промежуточный пароль';
      await expectLater(
        api.changePassword(owner, updated, intermediate),
        forbidden,
      );
      await api.changePassword(owner, original, intermediate);
      expect(await api.hasRecoveryCode(owner), isTrue);
      await expectLater(api.login(email, original), expired);
      await api.logout(await api.login(email, intermediate));
      final next = await api.resetPassword(email, code, updated);
      expect(next, isNot(code));
      await expectLater(api.listCards(owner), expired);
      await expectLater(api.login(email, original), expired);
      await expectLater(api.resetPassword(email, code, original), forbidden);
      await api.logout(await api.login(email, updated));
    },
  );
  test('a 320px JPEG survives a merge, which checks both versions and preserves stack links', () async {
    final client = http.Client();
    addTearDown(client.close);
    final api = RestApi(Uri.parse(origin), client);
    final session = await api.register(
      'photo-${DateTime.now().microsecondsSinceEpoch}@example.test',
      'Локальный тест!',
    );
    addTearDown(() => api.logout(session));
    final card = await api.createCard(
      session,
      const CardFields(fullName: 'Анна'),
    );
    addTearDown(() => api.deleteCard(session, card.id));
    final saved = await api.setPhoto(
      session,
      card,
      img.encodeJpg(img.Image(width: 320, height: 320)),
    );
    expect(saved.photoVersion, hasLength(64));
    final cache = PhotoCache(api, session);
    final bytes = await cache.load(saved);
    expect(img.decodeJpg(bytes)!.width, 320);
    expect(
      (await api.listCards(session)).single.photoVersion,
      saved.photoVersion,
    );
    final second = await api.createCard(session, card.fields);
    final folder = await api.createStack(session, 'Коллеги', cardId: second.id);
    const result = CardFields(fullName: 'Анна', company: 'Лес');
    await expectLater(
      api.mergeCards(session, card, second, result),
      throwsA(isA<ApiFailure>().having((e) => e.status, 'stale', 409)),
    );
    final merged = await api.mergeCards(session, saved, second, result);
    expect(merged.id, card.id);
    expect(merged.fields.company, 'Лес');
    expect((await api.listCards(session)).single.id, card.id);
    expect(await api.getPhoto(session, card.id), bytes);
    expect((await api.listStacks(session)).last.cardIds, {card.id});
    await api.deleteStack(session, folder.id);
    final removed = await api.setPhoto(session, merged, null);
    expect(removed.photoVersion, isNull);
    expect(
      (await api.setPhoto(session, merged, null)).updatedAt,
      removed.updatedAt,
    );
    await expectLater(
      api.getPhoto(session, card.id),
      throwsA(isA<ApiFailure>().having((e) => e.status, 'status', 404)),
    );
  });

  test(
    'the server accepts every icon, pattern and finish in the editor',
    () async {
      final client = http.Client();
      addTearDown(client.close);
      final api = RestApi(Uri.parse(origin), client);
      final owner = await api.register(
        'design-${DateTime.now().microsecondsSinceEpoch}@example.test',
        'Локальный тест!',
      );
      addTearDown(() => api.logout(owner));
      final card = await api.createCard(
        owner,
        const CardFields(fullName: 'Анна'),
      );
      addTearDown(() => api.deleteCard(owner, card.id));
      const icons = CardSymbol.values;
      const patterns = CardPattern.values;
      for (var i = 0; i < math.max(icons.length, patterns.length); i++) {
        final design = CardDesign(
          icon: icons[i % icons.length],
          pattern: patterns[i % patterns.length],
          finish: CardFinish.values[i % CardFinish.values.length],
        );
        final updated = await api.replaceCard(
          owner,
          card.id,
          CardFields(fullName: 'Анна', design: design),
        );
        expect(updated.fields.design.toJson(), design.toJson());
      }
    },
  );

  test(
    'Flutter client persists cards through login and revokes sessions',
    () async {
      final client = http.Client();
      addTearDown(client.close);
      final api = RestApi(Uri.parse(origin), client);
      final email =
          'mobile-${DateTime.now().microsecondsSinceEpoch}@example.test';
      const password = 'Локальный тест!';
      final owner = await api.register(email, password);
      expect(await api.listCards(owner), isEmpty);
      const design = CardDesign(
        icon: CardSymbol.happy,
        color: '#58439E',
        pattern: CardPattern.rings,
        finish: CardFinish.metal,
        showContacts: true,
      );
      final card = await api.createCard(
        owner,
        const CardFields(
          fullName: ' Мария Жукова ',
          phone: '+7 000 000-00-00',
          position: 'Менеджер',
          company: 'Север',
          email: 'maria@example.test',
          url: 'https://sever.example',
          address: 'Вологда, ул. Мира, 2',
          birthday: '2000-02-29',
          socialProfile: '1:@maria,5:https://vk.com/maria',
          messenger: '1:https://t.me/maria,4:maria_zh',
          notes: 'Позвонить в пятницу\nОбсудить договор',
          design: design,
        ),
      );
      expect(card.createdAt, isNotNull);
      expect(card.updatedAt, card.createdAt);
      final other = await api.createCard(
        owner,
        const CardFields(
          kind: CardKind.company,
          company: 'Север',
          design: CardDesign(icon: CardSymbol.code),
        ),
      );
      await api.logout(owner);
      await expectLater(
        api.listCards(owner),
        throwsA(isA<ApiFailure>().having((e) => e.status, 'status', 401)),
      );
      final session = await api.login(email, password);
      final cards = await api.listCards(session);
      expect(cards.first.id, other.id);
      expect(cards.first.fields.kind, CardKind.company);
      expect(cards.first.fields.fullName, isEmpty);
      expect(cards.first.fields.displayName, 'Север');
      expect(cards.last.fields.kind, CardKind.person);
      expect(cards.first.fields.design.icon, CardSymbol.code);
      expect(cards.first.fields.design.showContacts, isFalse);
      await api.deleteCard(session, other.id);
      final restored = cards.last;
      expect(restored.id, card.id);
      expect(restored.createdAt, card.createdAt);
      expect(restored.updatedAt, card.updatedAt);
      expect(restored.fields.fullName, 'Мария Жукова');
      expect(restored.fields.company, 'Север');
      expect(restored.fields.position, 'Менеджер');
      expect(restored.fields.phone, '+7 000 000-00-00');
      expect(restored.fields.email, 'maria@example.test');
      expect(restored.fields.url, 'https://sever.example');
      expect(restored.fields.address, 'Вологда, ул. Мира, 2');
      expect(restored.fields.birthday, '2000-02-29');
      expect(restored.fields.socialProfile, '1:@maria,5:https://vk.com/maria');
      expect(restored.fields.messenger, '1:https://t.me/maria,4:maria_zh');
      expect(restored.fields.notes, 'Позвонить в пятницу\nОбсудить договор');
      expect(restored.organizationLine, 'Менеджер · Север');
      expect(restored.fields.design.icon, design.icon);
      expect(restored.fields.design.color, design.color);
      expect(restored.fields.design.pattern, design.pattern);
      expect(restored.fields.design.finish, design.finish);
      expect(restored.fields.design.showContacts, design.showContacts);
      final edited = await api.replaceCard(
        session,
        card.id,
        const CardFields(fullName: 'Мария'),
      );
      expect(edited.fields.phone, isEmpty);
      expect(edited.fields.socialProfile, isEmpty);
      expect(edited.fields.messenger, isEmpty);
      expect(
        edited.fields.toJson(),
        const CardFields(fullName: 'Мария').toJson(),
      );
      expect(edited.createdAt, card.createdAt);
      expect(edited.updatedAt!.isAfter(card.updatedAt!), isTrue);
      expect(edited.fields.design.toJson(), isEmpty);
      expect((await api.listCards(session)).single.fields.fullName, 'Мария');
      await api.deleteCard(session, card.id);
      expect(await api.listCards(session), isEmpty);
      await api.logout(session);
    },
  );
}

// Share the two sessions so the suite stays within the sign-in rate limit.
Future<void> _checkPersonalCard(
  RestApi api,
  Session owner,
  Session second,
  ContactCard contact,
) async {
  expect((await api.loadCards(second)).personal, isNull);
  const fields = CardFields(
    fullName: 'Артём',
    company: 'МТС',
    position: 'Lead Go',
    url: 'https://www.linkedin.com/in/avslyv/',
    notes: 'Студент МФТИ',
  );
  final mine = await api.createCard(owner, fields, personal: true);
  final collection = await api.loadCards(second);
  expect(collection.cards.single.id, contact.id);
  expect(collection.personal!.id, mine.id);
  expect(collection.personal!.fields.toJson(), fields.toJson());
  await expectLater(
    api.createCard(second, fields, personal: true),
    throwsA(isA<ApiFailure>().having((e) => e.status, 'conflict', 409)),
  );
  final photo = await api.setPhoto(
    second,
    mine,
    img.encodeJpg(img.Image(width: 320, height: 320)),
  );
  await api.replaceCard(
    second,
    mine.id,
    const CardFields(fullName: 'Артём Л.'),
  );
  final updated = (await api.loadCards(owner)).personal!;
  expect(updated.fields.fullName, 'Артём Л.');
  expect(updated.photoVersion, isNotNull);
  expect(updated.photoVersion, photo.photoVersion);
  await api.deleteCard(owner, mine.id);
  expect((await api.loadCards(second)).personal, isNull);
  expect((await api.listCards(second)).single.id, contact.id);
}
