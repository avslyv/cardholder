import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:kartholder/data/cardholder_api.dart';
import 'package:kartholder/data/demo_api.dart';
import 'package:kartholder/features/holder/wallet_controller.dart';

/// Hold one write before or after commit while a second session updates state.
class _DelayedApi extends DemoApi {
  final reached = Completer<void>();
  final release = Completer<void>();
  bool delayNext = false;
  bool beforeCommit = false;

  Future<T> _gate<T>(Future<T> Function() send) async {
    if (!delayNext) return send();
    delayNext = false;
    final result = beforeCommit ? null : await send();
    reached.complete();
    await release.future;
    return beforeCommit ? await send() : result as T;
  }

  @override
  Future<ContactCard> createCard(
    Session s,
    CardFields f, {
    bool personal = false,
  }) => _gate(() => super.createCard(s, f, personal: personal));
  @override
  Future<ContactCard> replaceCard(
    Session s,
    String id,
    CardFields f, {
    DateTime? expectedUpdatedAt,
  }) => _gate(
    () => super.replaceCard(s, id, f, expectedUpdatedAt: expectedUpdatedAt),
  );
  @override
  Future<ContactCard> setPhoto(Session s, ContactCard card, Uint8List? bytes) =>
      _gate(() => super.setPhoto(s, card, bytes));
  @override
  Future<ContactCard> mergeCards(
    Session s,
    ContactCard keep,
    ContactCard duplicate,
    CardFields f,
  ) => _gate(() => super.mergeCards(s, keep, duplicate, f));
  @override
  Future<CardStack> createStack(Session s, String name, {String? cardId}) =>
      _gate(() => super.createStack(s, name, cardId: cardId));
}

void main() {
  const a = CardFields(fullName: 'A');
  const b = CardFields(fullName: 'B');
  const c = CardFields(fullName: 'C');
  late _DelayedApi api;
  late WalletController wallet;
  late Session other;
  setUp(() async {
    api = _DelayedApi();
    final owner = await api.register('sync@example.org', 'Apassword!');
    other = await api.login(owner.email, 'Apassword!');
    wallet = WalletController(api, owner, false, () async {});
    addTearDown(wallet.dispose);
    await wallet.load();
  });

  for (final personal in [false, true]) {
    test('late creation after remote deletion, personal=$personal', () async {
      api.delayNext = true;
      final write = wallet.save(a, null, profile: personal);
      await api.reached.future;
      final list = await api.loadCards(other);
      await api.deleteCard(
        other,
        personal ? list.personal!.id : list.cards.single.id,
      );
      await wallet.load();
      api.release.complete();
      await write;
      expect(wallet.contacts.value, isEmpty);
      expect(wallet.personal.value, isNull);
    });
  }
  test('refresh before commit cannot lose a successful creation', () async {
    api.delayNext = api.beforeCommit = true;
    final write = wallet.save(a, null);
    await api.reached.future;
    await wallet.load();
    expect(wallet.contacts.value, isEmpty);
    api.release.complete();
    expect((await write).id, wallet.contacts.value.single.id);
  });
  for (final operation in ['replace', 'photo', 'merge']) {
    test('a late $operation cannot overwrite a newer version', () async {
      final card = await wallet.save(a, null);
      final duplicate = operation == 'merge'
          ? await wallet.save(b, null)
          : null;
      api.delayNext = true;
      final write = switch (operation) {
        'replace' => wallet.save(b, card),
        'photo' => wallet.savePhoto(card, Uint8List.fromList([1, 2, 3])),
        _ => wallet.merge(card, duplicate!, b),
      };
      await api.reached.future;
      final latest = await api.replaceCard(other, card.id, c);
      await wallet.load();
      expect(wallet.contacts.value.single.fields.fullName, 'C');
      api.release.complete();
      await write;
      expect(wallet.contacts.value.single.updatedAt, latest.updatedAt);
      expect(wallet.contacts.value.single.fields.fullName, 'C');
    });
  }
  test('a removed stack does not return with a late confirmation', () async {
    api.delayNext = true;
    final write = wallet.stacks.create('Проект');
    await api.reached.future;
    final stack = (await api.listStacks(other))
        .singleWhere((s) => !s.isFavorites);
    await api.deleteStack(other, stack.id);
    await wallet.load();
    api.release.complete();
    await write;
    expect(wallet.stacks.find(stack.id), isNull);
  });
}
