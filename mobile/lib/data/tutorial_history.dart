import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Each flag is independent so late reads and concurrent writes can only
/// add progress. Signing out clears the session, not the user's tutorials.
class TutorialHistory {
  static const _storage = FlutterSecureStorage();
  final _seen = <String>{};

  static String accountKey(String email, {required bool demo}) =>
      'kartholder.wallet.v1.${demo ? 'demo' : 'app'}.'
      '${sha256.convert(utf8.encode(email.trim().toLowerCase()))}';

  bool knows(String key) => _seen.contains(key);

  Future<bool> restore(String key) async {
    try {
      if (!knows(key) && await _storage.containsKey(key: key)) {
        _seen.add(key);
      }
    } catch (_) {
      // Storage can be unavailable or blocked in a browser.
    }
    return knows(key);
  }

  void markSeen(String key) {
    if (_seen.add(key)) unawaited(_save(key));
  }

  Future<void> _save(String key) async {
    try {
      await _storage.write(key: key, value: '1');
    } catch (_) {
      // Keep the in-memory progress while the app is running.
    }
  }
}
