import 'dart:convert';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import 'cardholder_api.dart';
import 'demo_api.dart';

DemoStorage? openDemoStorage() {
  try {
    // Web Crypto is available on HTTPS and loopback origins.
    if (!web.window.isSecureContext) return null;
    return _BrowserStorage(web.window.localStorage);
  } catch (_) {
    // Browsers can deny storage access. Keep the demo usable in memory.
    return null;
  }
}

class _BrowserStorage implements DemoStorage {
  _BrowserStorage(this._storage) {
    _snapshot = _storage.getItem(_dataKey);
    _restoreLogin();
    if (_snapshot == null) _importTab();
  }

  static const _dataKey = 'kartholder.demo.v1';
  static const _loginKey = '$_dataKey.login';
  static const _legacyEmailKey = '$_dataKey.active';
  // Unlike localStorage, cookies are shared across ports on the same host.
  static final _cookieName = '$_dataKey.session.${Uri.base.port}';
  final web.Storage _storage;
  String? _snapshot;
  String? _login;

  void _restoreLogin() {
    _login = _storage.getItem(_loginKey);
    // The old entry only represented a valid login while its cookie matched.
    final old = _storage.getItem(_legacyEmailKey);
    if (old != null && _login == null && _snapshot != null) {
      final id = _readCookie();
      if (id != null && id.isNotEmpty && old.startsWith('$id:')) {
        _set(_loginKey, old);
        _login = old;
      }
    }
    if (old != null) _storage.removeItem(_legacyEmailKey);
    // Only the opaque ID goes in the browser-session cookie. The login itself
    // survives browser restarts in localStorage until explicit sign-out.
    final match = RegExp(r'^([0-9a-f-]{36}):.+$').firstMatch(_login ?? '');
    if (match == null && _login != null) {
      _storage.removeItem(_loginKey);
      _login = null;
    }
    _writeCookie(match?.group(1));
  }

  void _importTab() {
    // Copy photos first so an interrupted upgrade can retry from the old tab.
    final web.Storage tab;
    try {
      tab = web.window.sessionStorage;
    } catch (_) {
      return;
    }
    final previous = tab.getItem(_dataKey);
    if (previous == null) return;
    final photos = [
      for (var i = 0; i < tab.length; i++)
        if (tab.key(i) case final key? when key.startsWith('$_dataKey.photo.'))
          key,
    ];
    for (final key in photos) {
      _set(key, tab.getItem(key));
    }
    data = previous;
    activeEmail = tab.getItem(_legacyEmailKey);
    for (final key in [_dataKey, _legacyEmailKey, ...photos]) {
      tab.removeItem(key);
    }
  }

  void _checkSnapshot() {
    if (_storage.getItem(_dataKey) != _snapshot) {
      throw const ApiFailure(
        'Данные изменились в другой вкладке. Обновите страницу и повторите попытку.',
        status: 409,
      );
    }
  }

  @override
  String? readPhoto(String id) => _storage.getItem('$_dataKey.photo.$id');

  @override
  void writePhoto(String id, String? value) {
    _checkSnapshot();
    _set('$_dataKey.photo.$id', value);
  }

  @override
  String? get data => _snapshot;

  @override
  set data(String? value) {
    _checkSnapshot();
    _set(_dataKey, value);
    _snapshot = value;
  }

  String? _readCookie() {
    try {
      final prefix = '$_cookieName=';
      for (final part in web.document.cookie.split(';')) {
        final cookie = part.trim();
        if (cookie.startsWith(prefix)) return cookie.substring(prefix.length);
      }
    } catch (_) {
      // Some browsers allow local storage but block cookies.
    }
    return null;
  }

  @override
  String? get activeEmail {
    final login = _login;
    if (login == null || login != _storage.getItem(_loginKey)) return null;
    final separator = login.indexOf(':');
    return separator > 0 ? login.substring(separator + 1) : null;
  }

  @override
  set activeEmail(String? value) {
    // An older tab must not sign out a more recent login.
    if (value == null && _login != _storage.getItem(_loginKey)) return;
    final id = value == null ? null : web.window.crypto.randomUUID();
    final login = id == null ? null : '$id:$value';
    _set(_loginKey, login);
    _login = login;
    _writeCookie(id);
  }

  void _writeCookie(String? id) {
    final secure = Uri.base.scheme == 'https' ? '; Secure' : '';
    final value = id ?? '; Max-Age=0';
    try {
      web.document.cookie = '$_cookieName=$value; Path=/; SameSite=Lax$secure';
    } catch (_) {
      // Local demo sessions also work when cookies are disabled.
    }
  }

  void _set(String key, String? value) {
    if (value == null) {
      _storage.removeItem(key);
      return;
    }
    try {
      _storage.setItem(key, value);
    } catch (_) {
      throw const ApiFailure(
        'Не удалось сохранить данные демо. Проверьте, есть ли место в хранилище браузера.',
        status: 507,
      );
    }
  }

  @override
  Future<String> passwordHash(String password, {String? previous}) async {
    final crypto = web.window.crypto;
    final Uint8List salt;
    try {
      salt = previous == null
          ? (crypto.getRandomValues(Uint8List(16).toJS) as JSUint8Array).toDart
          : base64Decode(previous.split('.').first);
    } on FormatException {
      throw const ApiFailure('Проверьте почту и пароль.', status: 401);
    }
    final key = await crypto.subtle
        .importKey(
          'raw',
          utf8.encode(password).toJS,
          'PBKDF2'.toJS,
          false,
          ['deriveBits'].toJS,
        )
        .toDart;
    final bits = await crypto.subtle
        .deriveBits(
          {
            'name': 'PBKDF2',
            'salt': salt,
            'iterations': 600000,
            'hash': 'SHA-256',
          }.jsify()!,
          key,
          256,
        )
        .toDart;
    return '${base64Encode(salt)}.${base64Encode(bits.toDart.asUint8List())}';
  }
}
