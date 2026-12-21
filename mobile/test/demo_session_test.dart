import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kartholder/app.dart';
import 'package:kartholder/data/cardholder_api.dart';
import 'package:kartholder/data/demo_api.dart';
import 'package:kartholder/ui/shared.dart';
import 'package:material_ui/material_ui.dart';

class _Tab implements DemoStorage {
  final photos = <String, String>{};
  @override
  String? readPhoto(String id) => photos[id];
  @override
  void writePhoto(String id, String? value) {
    if (value == null) {
      photos.remove(id);
    } else {
      photos[id] = value;
    }
  }

  @override
  String? activeEmail;
  @override
  String? data;

  @override
  Future<String> passwordHash(String password, {String? previous}) async =>
      password == 'testPassword!' ? 'match' : 'different';
}

class _FullTab extends _Tab {
  @override
  set data(String? value) =>
      throw const ApiFailure('Storage full', status: 507);
}

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test(
    'a draft UUID survives reload, conflicts and is reusable after deletion',
    () async {
      final tab = _Tab();
      final api = DemoApi(storage: tab);
      final owner = await api.register('first@example.test', 'testPassword!');
      final id = newCardId();
      final draft = CardFields(draftId: id, fullName: 'Вера');
      final original = await api.createCard(owner, draft);
      expect(original.id, id);
      final reloaded = DemoApi(storage: tab);
      final session = await reloaded.login(owner.email, 'testPassword!');
      final other = await reloaded.register(
        'other@example.test',
        'testPassword!',
      );
      expect((await reloaded.createCard(session, draft)).id, id);
      expect(await reloaded.listCards(session), hasLength(1));
      final conflict = throwsA(
        isA<ApiFailure>().having((e) => e.status, 'status', 409),
      );
      await expectLater(reloaded.createCard(other, draft), conflict);
      await expectLater(
        reloaded.createCard(session, draft, personal: true),
        conflict,
      );
      await expectLater(
        reloaded.createCard(
          session,
          CardFields(draftId: id, fullName: 'Другая'),
        ),
        conflict,
      );
      expect(await reloaded.listCards(other), isEmpty);
      await reloaded.deleteCard(session, id);
      expect((await reloaded.createCard(session, draft)).id, id);
      expect(
        (await reloaded.createCard(
          session,
          const CardFields(fullName: 'Вера'),
        )).id,
        isNot(id),
      );
    },
  );

  test(
    'v6 demo refreshes only original designs and respects later edits',
    () async {
      final tab = _Tab();
      final api = DemoApi(storage: tab);
      final session = await api.login(DemoApi.email, DemoApi.password);
      await api.write(session);
      final seed = await api.listCards(session);
      final snapshot = jsonDecode(tab.data!) as Map<String, dynamic>;
      snapshot['seedVersion'] = 6;
      final dan = seed[1].toJson()
        ..remove('finish')
        ..['icon'] = 'rocket'
        ..['notes'] = 'Встретились летом';
      final alice = seed.first.toJson()..remove('finish');
      final customFinish = seed[2].toJson()
        ..['icon'] = 'camera'
        ..['finish'] = 'embossed';
      final customIcon = seed[3].toJson()
        ..remove('finish')
        ..['icon'] = 'emojiFox';
      final imported = {...dan, 'id': 'imported'};
      snapshot['cards'][DemoApi.email] = [
        dan,
        customIcon,
        alice,
        customFinish,
        imported,
      ];
      tab.data = jsonEncode(snapshot);

      final upgraded = DemoApi(storage: tab);
      final owner = (await upgraded.read())!;
      final result = await upgraded.listCards(owner);
      expect(result.map((card) => card.toJson()), [
        {...dan, 'icon': 'emojiRocket', 'finish': 'holographic'},
        customIcon,
        {...alice, 'finish': 'matte'},
        customFinish,
        imported,
      ]);

      // Choosing the old design explicitly after the upgrade must stick.
      await upgraded.replaceCard(
        owner,
        result.first.id,
        CardFields.fromJson(dan),
      );
      final reopened = DemoApi(storage: tab);
      final saved = await reopened.listCards((await reopened.read())!);
      expect(saved.first.fields.design.icon, CardSymbol.rocket);
      expect(saved.first.fields.design.finish, CardFinish.plain);
    },
  );

  test('the original v5 profile gains a portrait once without replacing saved data', () async {
    final tab = _Tab();
    final api = DemoApi(storage: tab);
    final owner = await api.login(DemoApi.email, DemoApi.password);
    await api.write(owner);
    final mine = (await api.loadCards(owner)).personal!;
    final edited = await api.replaceCard(
      owner,
      mine.id,
      const CardFields(fullName: 'Артём', notes: 'Моя заметка'),
    );
    final snapshot = jsonDecode(tab.data!) as Map<String, dynamic>;
    snapshot['seedVersion'] = 5;
    snapshot['personalCards'][owner.email].remove('photo_version');
    tab.data = jsonEncode(snapshot);
    final upgraded = DemoApi(storage: tab);
    final user = (await upgraded.read())!;
    final result = (await upgraded.loadCards(user)).personal!;
    expect(result.toJson(), edited.toJson());
    expect(result.photoVersion, isNotNull);
    final removed = await upgraded.setPhoto(user, result, null);
    final reopened = DemoApi(storage: tab);
    expect(
      (await reopened.loadCards((await reopened.read())!))
          .personal!
          .photoVersion,
      isNull,
    );
    final custom = await upgraded.setPhoto(
      user,
      removed,
      Uint8List.fromList([1, 2, 3]),
    );
    tab.data = jsonEncode((jsonDecode(tab.data!) as Map)..['seedVersion'] = 5);
    final preserved = DemoApi(storage: tab);
    expect(
      (await preserved.loadCards((await preserved.read())!))
          .personal!
          .photoVersion,
      custom.photoVersion,
    );
  });

  test('existing demo gets a profile once, separate from saved contacts and other accounts', () async {
    final tab = _Tab();
    final first = DemoApi(storage: tab);
    final owner = await first.login(DemoApi.email, DemoApi.password);
    await first.write(owner);
    final contact = await first.createCard(
      owner,
      const CardFields(fullName: 'Новый контакт'),
    );
    tab.data = jsonEncode(
      (jsonDecode(tab.data!) as Map)..remove('personalCards'),
    );
    final upgraded = DemoApi(storage: tab);
    final session = (await upgraded.read())!;
    final collection = await upgraded.loadCards(session);
    expect(collection.cards.first.id, contact.id);
    expect(collection.cards, hasLength(DemoApi.seedCount + 1));
    final mine = collection.personal!;
    expect(mine.fields.fullName, 'Артём');
    final other = await upgraded.register(
      'other@example.test',
      'testPassword!',
    );
    expect((await upgraded.loadCards(other)).personal, isNull);
    await expectLater(
      upgraded.replaceCard(other, mine.id, contact.fields),
      throwsA(isA<ApiFailure>()),
    );
    await expectLater(
      upgraded.createCard(session, mine.fields, personal: true),
      throwsA(isA<ApiFailure>().having((e) => e.status, 'conflict', 409)),
    );
    await expectLater(
      upgraded.createStack(session, 'Работа', cardId: mine.id),
      throwsA(isA<ApiFailure>()),
    );
    final photo = Uint8List.fromList([1, 2, 3]);
    await upgraded.setPhoto(session, mine, photo);
    await upgraded.replaceCard(
      session,
      mine.id,
      const CardFields(fullName: 'Артём Л.'),
    );
    final saved = DemoApi(storage: tab);
    final reopened = (await saved.read())!;
    expect(
      (await saved.loadCards(reopened)).personal!.fields.fullName,
      'Артём Л.',
    );
    expect(await saved.getPhoto(reopened, mine.id), photo);
    await saved.deleteCard(reopened, mine.id);
    final deleted = DemoApi(storage: tab);
    final result = await deleted.loadCards((await deleted.read())!);
    expect(result.personal, isNull);
    expect(result.cards.first.id, contact.id);
    expect(tab.photos.containsKey(mine.id), isFalse);
  });

  test(
    'old snapshots gain favorites, then keep cards and stacks together',
    () async {
      final storage = _Tab();
      final api = DemoApi(storage: storage);
      await api.write(await api.login(DemoApi.email, DemoApi.password));
      final old = jsonDecode(storage.data!) as Map<String, dynamic>;
      storage.data = jsonEncode(
        old
          ..remove('stacks')
          ..remove('nextStack'),
      );
      final upgraded = DemoApi(storage: storage);
      final session = (await upgraded.read())!;
      final card = (await upgraded.listCards(session)).first;
      final favorites = (await upgraded.listStacks(session)).single;
      expect(favorites.isFavorites, isTrue);
      await upgraded.setMembership(
        session,
        favorites.id,
        card.id,
        present: true,
      );
      await upgraded.createStack(session, 'Работа', cardId: card.id);
      final restored = DemoApi(storage: storage);
      final owner = (await restored.read())!;
      final stacks = await restored.listStacks(owner);
      expect(stacks.map((s) => s.name), ['Избранное', 'Работа']);
      expect(stacks.every((s) => s.cardIds.contains(card.id)), isTrue);
      await restored.deleteCard(owner, card.id);
      final next = DemoApi(storage: storage);
      expect(
        (await next.listStacks((await next.read())!))
            .every((s) => s.cardIds.isEmpty),
        isTrue,
      );
    },
  );

  test('v7 updates only unchanged phones on their original cards', () async {
    final tab = _Tab();
    final api = DemoApi(storage: tab);
    final session = await api.login(DemoApi.email, DemoApi.password);
    await api.write(session);
    final snapshot = jsonDecode(tab.data!) as Map<String, dynamic>;
    snapshot['seedVersion'] = 7;
    final cards = (snapshot['cards'][DemoApi.email] as List)
        .cast<Map<String, dynamic>>();
    final max = cards.singleWhere((c) => c['full_name'] == 'Максим Орлов');
    max['phone'] = '+7 (921) 480-73-12';
    max['notes'] = 'Моя заметка';
    final edited = cards.singleWhere((c) => c['full_name'] == 'Жека');
    edited['phone'] = max['phone'];
    final cleared = cards.singleWhere((c) => c['full_name'] == 'Аня');
    cleared['phone'] = '';
    final imported = {...max, 'id': 'imported'};
    snapshot['cards'][DemoApi.email] = [edited, max, cleared, imported];
    tab.data = jsonEncode(snapshot);

    final restored = DemoApi(storage: tab);
    final result = await restored.listCards((await restored.read())!);
    expect(result.map((card) => card.toJson()), [
      edited,
      {...max, 'phone': '+7 (999) 999-99-99'},
      cleared,
      imported,
    ]);
  });

  test('only original demo numbers are replaced on a v4 reload', () async {
    final tab = _Tab();
    final api = DemoApi(storage: tab);
    final session = await api.login(DemoApi.email, DemoApi.password);
    await api.write(session);
    final seed = await api.listCards(session);
    final snapshot = jsonDecode(tab.data!) as Map<String, dynamic>;
    snapshot['seedVersion'] = 4;
    final previous = seed.map((card) => card.toJson()).toList();
    final dan = previous.singleWhere((c) => c['full_name'] == 'Даниил Ветров');
    dan['phone'] = '+1 202 555 0147';
    dan['notes'] = 'Моя заметка';
    previous.singleWhere((c) => c['full_name'] == 'Максим Орлов')['phone'] =
        '+1 202 555 0173';
    previous.singleWhere((c) => c['full_name'] == 'Лёха')['phone'] =
        '+1 202 555 0137';
    previous.singleWhere((c) => c['full_name'] == 'Аня')['phone'] = '';
    previous.singleWhere((c) => c['full_name'] == 'Жека')['phone'] =
        '+1 202 555 0147';
    previous.add({...dan, 'id': 'imported'});
    (snapshot['cards'] as Map)[DemoApi.email] = previous;
    tab.data = jsonEncode(snapshot);

    final restored = DemoApi(storage: tab);
    final cards = await restored.listCards((await restored.read())!);
    final expected = <String, String>{
      'Даниил Ветров': '+7 (999) 123-45-67',
      'Максим Орлов': '+7 (999) 999-99-99',
      'Лёха': '+7 (999) 111-11-11',
    };
    for (final entry in expected.entries) {
      previous.firstWhere((c) => c['full_name'] == entry.key)['phone'] =
          entry.value;
    }
    expect(cards.map((card) => card.toJson()), previous);
  });

  test('a v2 wallet gets the five phone-only contacts exactly once', () async {
    final tab = _Tab();
    final api = DemoApi(storage: tab);
    final session = await api.login(DemoApi.email, DemoApi.password);
    await api.write(session);
    const names = ['Лёха', 'Дмитрий Ендовини', 'Жека', 'Дмитрий Банк', 'Аня'];
    final cards = await api.listCards(session);
    final friends = cards.where((c) => names.contains(c.fields.fullName));
    expect(friends.map((c) => c.fields.fullName), names);
    expect(friends.map((c) => c.fields.phone).toSet(), hasLength(names.length));
    final positions = friends.map(cards.indexOf).toList();
    for (var i = 1; i < positions.length; i++) {
      expect(positions[i] - positions[i - 1], greaterThan(1));
    }
    for (final card in friends) {
      final fields = card.fields;
      expect(card.photoVersion, isNull);
      expect(fields.design.showContacts, isTrue);
      expect(fields.phone, isNotEmpty);
      expect(
        fields.withDesign(const CardDesign()).toJson(),
        CardFields(fullName: fields.fullName, phone: fields.phone).toJson(),
      );
    }

    // The last example had already been deleted before the upgrade.
    final previous = cards.where((c) => !friends.contains(c)).toList()
      ..removeLast();
    final snapshot = jsonDecode(tab.data!) as Map<String, dynamic>;
    snapshot['seedVersion'] = 2;
    (snapshot['cards'] as Map)[DemoApi.email] = previous;
    tab.data = jsonEncode(snapshot);
    final upgraded = DemoApi(storage: tab);
    final owner = (await upgraded.read())!;
    final updated = await upgraded.listCards(owner);
    expect(
      updated.map((c) => c.id),
      cards.take(cards.length - 1).map((c) => c.id),
    );
    await upgraded.deleteCard(owner, friends.first.id);
    final reopened = DemoApi(storage: tab);
    final saved = await reopened.listCards((await reopened.read())!);
    expect(
      saved
          .where((c) => names.contains(c.fields.fullName))
          .map((c) => c.fields.fullName),
      names.skip(1),
    );
  });

  test(
    'a v3 wallet keeps edits when spreading friends and adding both Dmitrys',
    () async {
      final tab = _Tab();
      final api = DemoApi(storage: tab);
      final session = await api.login(DemoApi.email, DemoApi.password);
      await api.write(session);
      final cards = await api.listCards(session);
      const names = ['Лёха', 'Жека', 'Аня'];
      final group = cards
          .where((c) => names.contains(c.fields.fullName))
          .toList();
      final old =
          cards
              .where(
                (c) =>
                    !group.contains(c) &&
                    !c.fields.fullName.startsWith('Дмитрий '),
              )
              .toList()
            ..insertAll(4, group);
      final snapshot = jsonDecode(tab.data!) as Map<String, dynamic>;
      snapshot['seedVersion'] = 3;
      final previous = old.map((c) => c.toJson()).toList();
      previous[5]['full_name'] = 'Жека из Тулы';
      (snapshot['cards'] as Map)[DemoApi.email] = previous;
      tab.data = jsonEncode(snapshot);
      final upgraded = DemoApi(storage: tab);
      final updated = await upgraded.listCards((await upgraded.read())!);
      expect(updated.map((c) => c.id), cards.map((c) => c.id));
      expect(
        updated.singleWhere((c) => c.id == group[1].id).fields.fullName,
        'Жека из Тулы',
      );

      // A user who moved or removed a friend keeps that choice.
      previous.insert(0, previous.removeAt(6));
      previous.removeAt(5);
      tab.data = jsonEncode(snapshot);
      final reordered = DemoApi(storage: tab);
      final saved = await reordered.listCards((await reordered.read())!);
      expect(saved.first.id, group.last.id);
      expect(saved.map((c) => c.id), isNot(contains(group.first.id)));
      expect(
        saved.where((c) => c.fields.fullName.startsWith('Дмитрий ')),
        hasLength(2),
      );
    },
  );

  test(
    'upgrading a four-card demo preserves accounts, edits and deletions',
    () async {
      final tab = _Tab();
      final api = DemoApi(storage: tab);
      final session = await api.login(DemoApi.email, DemoApi.password);
      final seed = await api.listCards(session);
      const email = 'owner@example.test';
      const password = 'testPassword!';
      final other = await api.register(email, password);
      final private = await api.createCard(
        other,
        const CardFields(fullName: 'Ира'),
      );
      final bytes = Uint8List.fromList([7, 8, 9]);
      await api.setPhoto(other, private, bytes);
      await api.write(session);

      // Reproduce a v1 snapshot with one removed, one edited and one moved.
      final snapshot = jsonDecode(tab.data!) as Map<String, dynamic>;
      snapshot.remove('seedVersion');
      final original = seed
          .take(4)
          .map(
            (card) => ContactCard(
              id: card.id,
              fields: card.fields.withDesign(const CardDesign()),
              createdAt: DateTime.utc(2025, 6),
            ).toJson(),
          )
          .toList();
      original[1]['company'] = 'Новая компания';
      (snapshot['cards'] as Map)[DemoApi.email] = [
        original[1],
        original[0],
        original[2],
      ];
      tab.data = jsonEncode(snapshot);

      final upgraded = DemoApi(storage: tab);
      final demo = (await upgraded.read())!;
      final cards = await upgraded.listCards(demo);
      expect(cards, hasLength(DemoApi.seedCount - 1));
      expect(cards.first.toJson(), original[1]);
      expect(
        cards[1].fields.design.toJson(),
        seed.first.fields.design.toJson(),
      );
      expect(cards[1].createdAt, DateTime.utc(2025, 6));
      expect(cards[1].photoVersion, isNotNull);
      expect(cards.map((card) => card.id), isNot(contains(seed[3].id)));
      final owner = await upgraded.login(email, password);
      expect((await upgraded.listCards(owner)).single.id, private.id);
      expect(await upgraded.getPhoto(owner, private.id), bytes);
      await expectLater(
        upgraded.getPhoto(demo, private.id),
        throwsA(isA<ApiFailure>()),
      );
      final created = await upgraded.createCard(
        demo,
        const CardFields(fullName: 'Инна'),
      );
      expect({
        ...cards.map((card) => card.id),
        private.id,
        created.id,
      }, hasLength(cards.length + 2));
      await upgraded.deleteCard(demo, cards.last.id);
      final reopened = DemoApi(storage: tab);
      final reloaded = await reopened.listCards((await reopened.read())!);
      expect(reloaded.map((card) => card.id), [
        created.id,
        ...cards.take(cards.length - 1).map((card) => card.id),
      ]);
    },
  );

  test(
    'built-in portraits survive reload until removed, without photo keys',
    () async {
      final tab = _Tab();
      final api = DemoApi(storage: tab);
      final session = await api.login(DemoApi.email, DemoApi.password);
      await api.write(session);
      final first = (await api.listCards(session)).first;
      expect(first.photoVersion, isNotNull);
      expect(tab.photos, isEmpty);
      final restored = DemoApi(storage: tab);
      final owner = (await restored.read())!;
      expect(
        (await restored.listCards(owner)).first.photoVersion,
        first.photoVersion,
      );
      await restored.setPhoto(owner, first, null);
      final reopened = DemoApi(storage: tab);
      final demo = (await reopened.read())!;
      expect((await reopened.listCards(demo)).first.photoVersion, isNull);
      await expectLater(
        reopened.getPhoto(demo, first.id),
        throwsA(isA<ApiFailure>()),
      );
      expect(tab.photos, isEmpty);
    },
  );

  test('restoring the initial demo password re-enables quick login', () async {
    final tab = _Tab();
    final api = DemoApi(storage: tab);
    final session = await api.login(DemoApi.email, DemoApi.password);
    const changed = 'testPassword!';
    await api.changePassword(session, DemoApi.password, changed);
    expect(DemoApi(storage: tab).hasCustomPassword, isTrue);
    await api.changePassword(session, changed, DemoApi.password);
    expect(DemoApi(storage: tab).hasCustomPassword, isFalse);

    final code = await api.issueRecoveryCode(session, DemoApi.password);
    await api.changePassword(session, DemoApi.password, changed);
    await api.resetPassword(DemoApi.email, code, DemoApi.password);
    final restored = DemoApi(storage: tab);
    expect(restored.hasCustomPassword, isFalse);
    await restored.login(DemoApi.email, DemoApi.password);
  });

  test('a rejected metadata write rolls back the photo key', () async {
    final tab = _FullTab();
    final api = DemoApi(storage: tab);
    final session = await api.login(DemoApi.email, DemoApi.password);
    final first = (await api.listCards(session)).first;
    await expectLater(
      api.setPhoto(session, first, Uint8List.fromList([1, 2])),
      throwsA(isA<ApiFailure>()),
    );
    expect(tab.photos, isEmpty);
    expect(
      (await api.listCards(session)).first.photoVersion,
      first.photoVersion,
    );
  });

  test(
    'company reload keeps its type while a legacy employer stays personal',
    () async {
      final tab = _Tab();
      final api = DemoApi(storage: tab);
      final owner = await api.login(DemoApi.email, DemoApi.password);
      await api.write(owner);
      final org = await api.createCard(
        owner,
        const CardFields(kind: CardKind.company, company: 'Маяк'),
      );
      final restored = DemoApi(storage: tab);
      final cards = await restored.listCards((await restored.read())!);
      expect(cards.first.id, org.id);
      expect(cards.first.fields.kind, CardKind.company);
      expect(cards.first.fields.displayName, 'Маяк');
      final employee = cards.firstWhere(
        (card) => !card.fields.isCompany && card.fields.company.isNotEmpty,
      );
      final legacy = ContactCard.fromJson(employee.toJson()..remove('kind'));
      expect(legacy.fields.kind, CardKind.person);
      expect(legacy.fields.displayName, employee.fields.fullName);
    },
  );

  test(
    'photos survive reload in their own tab keys and are isolated by account',
    () async {
      final tab = _Tab();
      var api = DemoApi(storage: tab);
      var session = await api.login(DemoApi.email, DemoApi.password);
      await api.write(session);
      final card = (await api.listCards(session)).first;
      final id = card.id;
      final bytes = Uint8List.fromList([1, 2, 3, 4]);
      final saved = await api.setPhoto(session, card, bytes);
      expect(tab.data, isNot(contains(tab.photos[id]!)));
      api = DemoApi(storage: tab);
      session = (await api.read())!;
      expect(await api.getPhoto(session, id), bytes);
      final edited = await api.replaceCard(
        session,
        id,
        const CardFields(fullName: 'Вера'),
      );
      expect(edited.photoVersion, saved.photoVersion);
      final other = await api.register('other@example.test', 'testPassword!');
      await expectLater(api.getPhoto(other, id), throwsA(isA<ApiFailure>()));
      await expectLater(
        api.setPhoto(other, saved, null),
        throwsA(isA<ApiFailure>()),
      );
      final removed = await api.setPhoto(session, saved, null);
      expect(tab.photos, isEmpty);
      await api.setPhoto(session, removed, bytes);
      await api.deleteCard(session, id);
      expect(tab.photos, isEmpty);
    },
  );

  for (final width in [390.0, 1100.0]) {
    testWidgets('restored header is ready on its first frame at $width', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final tab = _Tab();
      final api = DemoApi(storage: tab);
      await api.write(await api.login(DemoApi.email, DemoApi.password));
      final restored = DemoApi(storage: tab);
      await tester.pumpWidget(
        CardholderApp(api: restored, store: restored, demo: true),
      );
      await tester.pump();

      final add = find.ancestor(
        of: find.byIcon(Icons.add_rounded),
        matching: find.bySubtype<ButtonStyleButton>(),
      );
      expect(tester.widget<ButtonStyleButton>(add).enabled, isTrue);
      expect(find.byTooltip('Поиск визиток'), findsOneWidget);
      expect(find.byType(BrandTitle), findsOneWidget);
      expect(find.text('Демо'), findsNothing);
      if (kIsWeb) {
        final logo = find.descendant(
          of: find.byType(BrandMark),
          matching: find.byType(RawImage),
        );
        expect(
          tester.widget<RawImage>(logo).image != null ||
              !tester.binding.sendFramesToEngine,
          isTrue,
          reason: 'The header must not paint before the logo is decoded.',
        );
      }
    });
  }

  testWidgets('a reload restores the holder until explicit sign-out', (
    tester,
  ) async {
    final tab = _Tab();
    Future<void> reload() async {
      final api = DemoApi(storage: tab);
      await tester.pumpWidget(
        CardholderApp(key: UniqueKey(), api: api, store: api, demo: true),
      );
      await tester.pumpAndSettle();
    }

    await reload();
    await tester.tap(find.text('Войти в демо'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Пропустить'));
    await tester.pumpAndSettle();
    await reload();
    expect(find.text('1 из ${DemoApi.seedCount}'), findsOneWidget);
    expect(find.text('Вход'), findsNothing);
    expect(await DemoApi(storage: _Tab()).read(), isNull);

    await tester.tap(find.text('Профиль'));
    await tester.pumpAndSettle();
    expect(find.text('Демо'), findsNothing);
    expect(find.text('Деморежим'), findsOneWidget);
    expect(find.textContaining('пока вы не выйдете'), findsOneWidget);
    await tester.ensureVisible(find.text('Выйти'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Выйти'));
    await tester.pumpAndSettle();
    await reload();
    expect(find.text('Вход'), findsOneWidget);
    expect(tab.activeEmail, isNull);
  });

  test('manual card order survives a reload', () async {
    final tab = _Tab();
    final api = DemoApi(storage: tab);
    final session = await api.login(DemoApi.email, DemoApi.password);
    await api.write(session);
    final cards = await api.listCards(session);
    api.moveCard(session, cards.first.id, cards.last.id);
    final next = DemoApi(storage: tab);
    final restored = await next.listCards((await next.read())!);
    expect(restored.map((card) => card.id), [
      ...cards.skip(1).map((card) => card.id),
      cards.first.id,
    ]);
  });

  test('a failed save leaves the collection unchanged', () async {
    final api = DemoApi(storage: _FullTab());
    final session = await api.login(DemoApi.email, DemoApi.password);
    final cards = await api.listCards(session);
    expect(
      () => api.moveCard(session, cards.last.id, cards.first.id),
      throwsA(isA<ApiFailure>()),
    );
    expect(await api.listCards(session), cards);
    await expectLater(
      api.deleteCard(session, cards.first.id),
      throwsA(isA<ApiFailure>()),
    );
    expect(await api.listCards(session), cards);
    await expectLater(
      api.mergeCards(session, cards.first, cards[1], cards.first.fields),
      throwsA(isA<ApiFailure>().having((e) => e.status, 'storage full', 507)),
    );
    expect(await api.listCards(session), cards);
  });

  test(
    'registered accounts and card changes survive separate reloads',
    () async {
      final tab = _Tab();
      var api = DemoApi(storage: tab);
      const email = 'owner@example.test';
      const password = 'testPassword!';
      final owner = await api.register(email, password);
      await api.write(owner);
      expect(tab.data, isNot(contains(password)));
      final created = await api.createCard(
        owner,
        const CardFields(fullName: 'Илья'),
      );

      api = DemoApi(storage: tab);
      final restored = (await api.read())!;
      expect(restored.email, email);
      expect((await api.listCards(restored)).single.toJson(), created.toJson());
      final updated = await api.replaceCard(
        restored,
        created.id,
        const CardFields(
          fullName: 'Илья Романов',
          notes: 'Строка 1\nСтрока 2',
          design: CardDesign(icon: CardSymbol.star, color: '#1244AA'),
        ),
      );
      api = DemoApi(storage: tab);
      final session = (await api.read())!;
      expect((await api.listCards(session)).single.toJson(), updated.toJson());
      final extra = await api.createCard(
        session,
        const CardFields(fullName: 'Анна'),
      );
      expect(extra.id, isNot(created.id));
      await api.deleteCard(session, extra.id);
      await api.logout(session);

      api = DemoApi(storage: tab);
      expect(await api.read(), isNull);
      await expectLater(
        api.login(email, 'incorrect'),
        throwsA(isA<ApiFailure>()),
      );
      final demo = await api.login(DemoApi.email, DemoApi.password);
      expect(await api.listCards(demo), hasLength(DemoApi.seedCount));
      final again = await api.login(email, password);
      expect((await api.listCards(again)).single.toJson(), updated.toJson());
    },
  );

  test('bad contact is isolated until an explicit reset', () async {
    final tab = _Tab();
    final api = DemoApi(storage: tab);
    final bad = await api.register('bad@example.com', 'testPassword!');
    await api.createCard(bad, const CardFields(fullName: 'Контакт'));
    final good = await api.register('ok@example.com', 'testPassword!');
    await api.write(good);
    final data = jsonDecode(tab.data!);
    data['cards'][bad.email][0]['full_name'] = '';
    tab.data = jsonEncode(data);
    final opened = DemoApi(storage: tab);
    expect(opened.needsReset, isTrue);
    final session = (await opened.read())!;
    await opened.createCard(session, const CardFields(fullName: 'Сохранено'));
    expect(jsonDecode(tab.data!)['cards'][bad.email], data['cards'][bad.email]);
    await expectLater(
      opened.login(bad.email, 'testPassword!'),
      throwsA(isA<ApiFailure>()),
    );
    opened.resetDamagedData();
    final restored = DemoApi(storage: tab);
    expect(restored.needsReset, isFalse);
    expect(
      (await restored.listCards((await restored.read())!))
          .single
          .fields
          .fullName,
      'Сохранено',
    );
  });

  test('invalid stored data is kept until the user resets it', () async {
    for (final data in ['{', '{"cards":{}}']) {
      final tab = _Tab()
        ..data = data
        ..activeEmail = DemoApi.email;
      final api = DemoApi(storage: tab);
      expect(await api.read(), isNull);
      expect(tab.data, data);
      expect(api.needsReset, isTrue);
      api.resetDamagedData();
      expect(tab.data, isNull);
      expect(tab.activeEmail, isNull);
      final session = await api.login(DemoApi.email, DemoApi.password);
      expect(await api.listCards(session), hasLength(DemoApi.seedCount));
    }
  });
}
