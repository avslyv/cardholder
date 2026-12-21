import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';

import '../../data/cardholder_api.dart';
import '../../data/demo_api.dart';
import '../../data/photo_cache.dart';
import '../../data/wallet_preferences.dart';
import 'stack_controller.dart';

/// Owns the authenticated collection. Routes observe it and never write back
/// snapshots when they close. A confirmed mutation invalidates older reads.
class WalletController extends ChangeNotifier {
  WalletController(this.api, this.session, this.demo, this._onExpired);
  final CardholderApi api;
  final Session session;
  final bool demo;
  final Future<void> Function() _onExpired;
  final contacts = ValueNotifier<List<ContactCard>>(const []);
  final personal = ValueNotifier<ContactCard?>(null);
  late final stacks = StackController(api, session, _write);
  late final preferences = WalletPreferences(session.email, demo: demo);
  PhotoCache? photos;
  bool ready = false;
  bool loading = true;
  String? error;
  int _revision = 0;
  bool _reconciling = false;
  bool _disposed = false;
  Future<void>? _expiring;
  DateTime? _lastLoad;

  Future<T> signedIn<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on ApiFailure catch (failure) {
      if (!_disposed && failure.sessionExpired) {
        await (_expiring ??= _onExpired());
      }
      rethrow;
    }
  }

  Future<void> restore() async {
    await preferences.restore();
    if (_disposed) return;
    ready = true;
    if (!loading && error == null) _setContacts(contacts.value);
    notifyListeners();
  }

  void resume() {
    final last = _lastLoad;
    if (loading || last == null) return;
    final elapsed = clock.now().difference(last);
    if (elapsed.isNegative || elapsed >= const Duration(seconds: 30)) {
      unawaited(load());
    }
  }

  Future<void> load() async {
    _lastLoad = clock.now();
    final revision = ++_revision;
    loading = true;
    error = null;
    notifyListeners();
    try {
      final local = api;
      final cached = revision == 1 && demo && local is DemoApi
          ? local.cachedCards(session)
          : null;
      final CardCollection collection;
      final List<CardStack> groups;
      if (cached != null && local is DemoApi) {
        collection = cached;
        groups = local.cachedStacks(session);
      } else {
        // Future.wait propagates only one error. Check each response for 401.
        final result = await Future.wait<Object>([
          signedIn(() => api.loadCards(session)),
          signedIn(() => api.listStacks(session)),
        ]);
        collection = result.first as CardCollection;
        groups = result.last as List<CardStack>;
      }
      if (_disposed || revision != _revision || _expiring != null) return;
      // A write might have started *during* this read.
      _revision++;
      _reconciling = false;
      personal.value = collection.personal;
      stacks.value = groups;
      _setContacts(collection.cards);
      _retainPhotos();
    } on ApiFailure catch (failure) {
      if (_disposed || revision != _revision || _expiring != null) return;
      if (failure.sessionExpired) {
        await (_expiring ??= _onExpired());
        return;
      }
      error = failure.message;
    }
    loading = false;
    notifyListeners();
  }

  void _setContacts(List<ContactCard> cards) {
    final order = preferences.order;
    if (order.isNotEmpty) {
      // Unseen IDs go first, in server order. Keep only fresh objects.
      final byId = {for (final card in cards) card.id: card};
      final ordered = [for (final id in order) ?byId.remove(id)];
      cards = [...byId.values, ...ordered];
    }
    contacts.value = cards;
    if (ready) preferences.retain(cards.map((c) => c.id));
  }

  void _retainPhotos() =>
      unawaited(photos?.retain([...contacts.value, ?personal.value]));

  /// A completed write supersedes a read that was already pending at
  /// dispatch. If the collection has moved on since dispatch, neither the
  /// response nor the intervening read is necessarily current. Fetch a
  /// snapshot that starts *after* the commit, including stack memberships.
  Future<T> _write<T>(Future<T> Function() send, void Function(T) apply) async {
    final revision = _revision;
    final result = await signedIn(send);
    if (_disposed || _expiring != null) return result;
    if (revision != _revision || _reconciling) {
      _reconciling = true;
      await load();
      return result;
    }
    apply(result);
    _commit();
    return result;
  }

  void _commit() {
    _revision++;
    loading = false;
    error = null;
    notifyListeners();
  }

  void _apply(ContactCard card, {required bool profile, required bool create}) {
    if (_disposed) return;
    if (profile) {
      personal.value = card;
    } else {
      final items = contacts.value;
      final found = items.any((item) => item.id == card.id);
      if (!found && !create) return;
      _setContacts([
        if (!found) card,
        for (final item in items) item.id == card.id ? card : item,
      ]);
    }
    _retainPhotos();
  }

  Future<ContactCard> save(
    CardFields fields,
    ContactCard? original, {
    bool profile = false,
  }) => _write(
    () => original == null
        ? api.createCard(session, fields, personal: profile)
        : api.replaceCard(
            session,
            original.id,
            fields,
            expectedUpdatedAt: original.updatedAt,
          ),
    (card) => _apply(card, profile: profile, create: original == null),
  );

  Future<ContactCard> savePhoto(
    ContactCard original,
    Uint8List? bytes, {
    bool profile = false,
  }) => _write(
    () => api.setPhoto(session, original, bytes),
    (card) => _apply(card, profile: profile, create: false),
  );

  Future<void> delete(String id, {bool profile = false}) =>
      _write(() => api.deleteCard(session, id), (_) {
        if (profile) {
          if (personal.value?.id == id) personal.value = null;
        } else {
          stacks.forgetCard(id);
          _setContacts(contacts.value.where((item) => item.id != id).toList());
        }
        _retainPhotos();
      });

  Future<void> merge(
    ContactCard keep,
    ContactCard duplicate,
    CardFields fields,
  ) async {
    await _write(() => api.mergeCards(session, keep, duplicate, fields), (
      updated,
    ) {
      stacks.value = [
        for (final stack in stacks.value)
          stack.afterMerge(keep.id, duplicate.id),
      ];
      final next = [
        for (final item in contacts.value)
          if (item.id != duplicate.id) item.id == keep.id ? updated : item,
      ];
      preferences.retain(
        next.map((c) => c.id),
        replacements: {duplicate.id: keep.id},
      );
      _setContacts(next);
      _retainPhotos();
    });
  }

  String move(int from, int to) {
    final cards = contacts.value.toList();
    final local = api;
    if (demo && local is DemoApi) {
      local.moveCard(session, cards[from].id, cards[to].id);
    }
    cards.insert(to, cards.removeAt(from));
    if (!demo) preferences.reorder(cards.map((item) => item.id));
    contacts.value = cards;
    notifyListeners();
    return cards[to].id;
  }

  @override
  void dispose() {
    _disposed = true;
    stacks.dispose();
    contacts.dispose();
    personal.dispose();
    super.dispose();
  }
}
