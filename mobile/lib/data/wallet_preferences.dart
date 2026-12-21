import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'tutorial_history.dart';

enum WalletTexture { smooth, grid, perforated, woven, leather, glass, ribbed }

enum ContactDisplay {
  individual('По настройкам визиток'),
  all('Показывать на всех'),
  hidden('Скрывать на всех');

  const ContactDisplay(this.label);
  final String label;

  bool? get showContacts => switch (this) {
    individual => null,
    all => true,
    hidden => false,
  };
}

/// Device-local state. The saved design of each contact is never modified.
class WalletPreferences {
  WalletPreferences(String email, {required bool demo})
    : _key = '${TutorialHistory.accountKey(email, demo: demo)}.preferences';

  static const _storage = FlutterSecureStorage();
  static const limit = 20;
  final String _key;
  Future<void> _pending = Future.value();
  ContactDisplay display = ContactDisplay.individual;
  ContactDisplay previous = ContactDisplay.individual;
  WalletTexture? _texture;
  WalletTexture get texture => _texture ?? WalletTexture.smooth;
  bool? _turnSound;
  bool get turnSound => _turnSound ?? true;
  List<String> recent = const [];
  List<String> order = const [];

  void reorder(Iterable<String> ids) {
    final next = ids.toList();
    if (listEquals(next, order)) return;
    order = next;
    _save();
  }

  bool _displayChanged = false;

  Future<void> restore() => _pending = _restore();

  Future<void> _restore() async {
    try {
      final raw = await _storage.read(key: _key);
      if (raw == null) return;
      final data = jsonDecode(raw) as Map<String, dynamic>;
      _texture ??= WalletTexture.values.asNameMap()[data['texture']];
      _turnSound ??= data['turnSound'] != false;
      final modes = ContactDisplay.values.asNameMap();
      // A late read must not undo a tap made during startup.
      if (!_displayChanged) {
        display = modes[data['display']] ?? ContactDisplay.individual;
        previous = modes[data['previous']] == ContactDisplay.all
            ? ContactDisplay.all
            : ContactDisplay.individual;
      }
      if (order.isEmpty && data['order'] is List) {
        order = (data['order'] as List).whereType<String>().toSet().toList();
      }
      recent = {
        ...recent,
        ...(data['recent'] as List).whereType<String>(),
      }.take(limit).toList();
    } catch (_) {
      // A blocked keychain should not prevent opening the wallet.
    }
  }

  void select(ContactDisplay mode) {
    if (mode == display) return;
    _displayChanged = true;
    if (display != ContactDisplay.hidden) previous = display;
    display = mode;
    _save();
  }

  void selectTexture(WalletTexture value) {
    if (_texture == value) return;
    _texture = value;
    _save();
  }

  void setTurnSound(bool enabled) {
    if (_turnSound == enabled) return;
    _turnSound = enabled;
    _save();
  }

  void opened(String id) {
    if (recent.firstOrNull == id) return;
    recent = {id, ...recent}.take(limit).toList();
    _save();
  }

  void retain(
    Iterable<String> ids, {
    Map<String, String> replacements = const {},
  }) {
    if (order.isNotEmpty) reorder(ids);
    if (recent.isEmpty) return;
    final available = ids.toSet();
    final next = recent
        .map((id) => replacements[id] ?? id)
        .where(available.contains)
        .toSet()
        .toList();
    if (next.length == recent.length && replacements.isEmpty) return;
    recent = next;
    _save();
  }

  void _save() {
    // Rapidly opening colleagues must not let an older write win.
    _pending = _pending.then((_) async {
      try {
        await _storage.write(
          key: _key,
          value: jsonEncode({
            'display': display.name,
            'previous': previous.name,
            'texture': texture.name,
            'turnSound': turnSound,
            'recent': recent,
            'order': order,
          }),
        );
      } catch (_) {
        // Keep changes in memory if persistence is unavailable.
      }
    });
  }
}
