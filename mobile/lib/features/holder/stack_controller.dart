import 'package:flutter/foundation.dart';

import '../../data/cardholder_api.dart';

/// The holder, details route and open picker share one membership snapshot.
class StackController extends ValueNotifier<List<CardStack>> {
  StackController(this.api, this.session, this._write) : super(const []);

  final CardholderApi api;
  final Session session;
  final Future<T> Function<T>(Future<T> Function() send, void Function(T) apply)
  _write;

  CardStack? get favorites => value.where((s) => s.isFavorites).firstOrNull;
  CardStack? find(String? id) => value.where((s) => s.id == id).firstOrNull;

  Future<String> create(String name, {String? cardId}) async {
    final stack = await _write(
      () => api.createStack(session, name, cardId: cardId),
      (created) => value = [...value, created],
    );
    return stack.id;
  }

  Future<void> rename(String id, String name) => _write(
    () => api.renameStack(session, id, name),
    (_) => value = [for (final s in value) s.id == id ? s.renamed(name) : s],
  );

  Future<void> delete(String id) => _write(
    () => api.deleteStack(session, id),
    (_) => value = [
      for (final s in value)
        if (s.id != id) s,
    ],
  );

  Future<void> toggle(CardStack stack, String cardId) {
    final present = !stack.cardIds.contains(cardId);
    return _write(
      () => api.setMembership(session, stack.id, cardId, present: present),
      (_) => value = [
        for (final s in value)
          s.id == stack.id ? s.withCard(cardId, present) : s,
      ],
    );
  }

  void forgetCard(String id) {
    value = [for (final s in value) s.withCard(id, false)];
  }
}
