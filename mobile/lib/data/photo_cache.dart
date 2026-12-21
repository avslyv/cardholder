import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import 'cardholder_api.dart';

abstract interface class PhotoDisk {
  Future<Uint8List?> read(String key);
  Future<void> put(String key, Uint8List data);
  Future<void> retain(Set<String> keys);
}

/// One instance per authenticated session. Sharing futures also coalesces
/// requests from the deck, the list and the detail screen.
class PhotoCache {
  PhotoCache(
    this._api,
    this._session, {
    this.disk,
    this.onExpired,
    this.onEvict,
  });

  final CardholderApi _api;
  final Session _session;
  final PhotoDisk? disk;
  final Future<void> Function()? onExpired;
  final void Function(Uint8List)? onEvict;
  final _pending = <String, Future<Uint8List>>{};
  final _entries = <String, Future<Uint8List>>{};
  bool _closed = false;
  Set<String>? _active;

  String _key(ContactCard card) =>
      sha256.convert(utf8.encode('${card.id}:${card.photoVersion}')).toString();

  void _evict(String key) {
    final entry = _entries.remove(key);
    final release = onEvict;
    if (entry != null && release != null) {
      // The widget handles download errors. Only evict successful decodes.
      entry.then<void>(release, onError: (Object _) {});
    }
  }

  Future<Uint8List> load(ContactCard card) {
    final key = _key(card);
    final ready = _entries.remove(key);
    if (ready != null) {
      _entries[key] = ready;
      return ready;
    }
    final active = _pending[key];
    if (active != null) return active;
    late final Future<Uint8List> future;
    future = _fetch(card, key)
        .then((bytes) {
          if (!_closed &&
              identical(_pending[key], future) &&
              (_active?.contains(key) ?? true)) {
            _entries[key] = future;
            if (_entries.length > 48) _evict(_entries.keys.first);
          }
          return bytes;
        })
        .whenComplete(() {
          if (identical(_pending[key], future)) _pending.remove(key);
        });
    return _pending[key] = future;
  }

  Future<Uint8List> _fetch(ContactCard card, String key) async {
    try {
      final saved = await disk?.read(key);
      if (saved != null &&
          sha256.convert(saved).toString() == card.photoVersion) {
        return saved;
      }
      if (_closed) throw const ApiFailure('Сеанс завершён.');
      final bytes = await _api.getPhoto(_session, card.id);
      if (bytes.length > 65536 ||
          sha256.convert(bytes).toString() != card.photoVersion) {
        throw const ApiFailure('Фото изменилось. Обновите визитки.');
      }
      if (!_closed && (_active?.contains(key) ?? true)) {
        await disk?.put(key, bytes);
      }
      return bytes;
    } catch (error) {
      if (!_closed && error is ApiFailure && error.sessionExpired) {
        await onExpired?.call();
      }
      rethrow;
    }
  }

  Future<void> retain(List<ContactCard> cards) async {
    if (_closed) return;
    final keys = {
      for (final card in cards)
        if (card.photoVersion != null) _key(card),
    };
    _active = keys;
    _entries.keys.where((key) => !keys.contains(key)).toList().forEach(_evict);
    await disk?.retain(keys);
  }

  Future<void> clear() async {
    _closed = true;
    _pending.clear();
    _entries.keys.toList().forEach(_evict);
    await disk?.retain({});
  }
}
