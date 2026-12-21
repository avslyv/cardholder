import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart' show rootBundle;

import 'cardholder_api.dart';
import 'demo_seed.dart';
import 'session_store.dart';

enum DemoPersistence { memory, cards, cardsAndSession }

abstract interface class DemoStorage {
  String? readPhoto(String id);
  void writePhoto(String id, String? value);
  String? get data;
  set data(String? value);
  String? get activeEmail;
  set activeEmail(String? value);
  Future<String> passwordHash(String password, {String? previous});
}

class DemoApi extends CardholderApi implements SessionStore {
  DemoApi({DemoStorage? storage}) : _storage = storage {
    if (storage == null) return;
    final data = storage.data;
    if (data != null) {
      try {
        _restore(data);
        final address = storage.activeEmail;
        if (address == null) return;
        if (_cards.containsKey(address) && !_damaged.contains(address)) {
          _active = _startSession(address);
          return;
        }
      } on FormatException {
        _unreadable = true;
      } on TypeError {
        _unreadable = true;
      }
    }
    storage.activeEmail = null;
  }

  static const email = 'demo@kartholder.app';
  static const password = 'DemoCard2026!';
  static int get seedCount => DemoSeed.cards.length;

  DemoPersistence get persistence {
    if (_storage == null) return DemoPersistence.memory;
    if (_active != null && _storage.activeEmail == _active!.email) {
      return DemoPersistence.cardsAndSession;
    }
    return DemoPersistence.cards;
  }

  final DemoStorage? _storage;
  // Draft keys live only as long as this in-memory demo instance.
  final _memoryPhotos = <String, Uint8List>{};
  var _credentials = <String, String>{};
  final _recoveryHashes = <String, String>{};
  final _sessions = <String, String>{};
  Session? _active;
  final _cards = {email: DemoSeed.cards};
  var _personalCards = {email: DemoSeed.personalCard};
  static const _defaults = [
    CardStack(id: 'favorites', name: 'Избранное', isFavorites: true),
  ];
  final _stacks = <String, List<CardStack>>{};
  var _nextStack = 1;
  var _nextToken = 1;

  // Keep bad records verbatim across writes made by healthy accounts.
  bool _unreadable = false;
  final _damaged = <String>{};
  Map<String, dynamic> _source = {};
  bool get needsReset => _unreadable || _damaged.isNotEmpty;

  void resetDamagedData() {
    if (_unreadable) {
      _storage?.data = null;
      _unreadable = false;
    } else {
      _save(preserveDamaged: false);
    }
    _damaged.clear();
    _source = {};
  }

  void _checkStorage(String address) {
    if (_unreadable || _damaged.contains(address)) {
      throw const ApiFailure(
        'Не удалось прочитать данные демо. Можно сбросить повреждённые записи на экране входа.',
      );
    }
  }

  void _restore(String data) {
    final json = jsonDecode(data) as Map<String, dynamic>;
    final credentials = json['credentials'] as Map<String, dynamic>;
    final codes = json['recoveryHashes'] as Map<String, dynamic>? ?? {};
    final holders = json['cards'] as Map<String, dynamic>;
    final seedVersion = json['seedVersion'] as int? ?? 1;
    final personal = json['personalCards'] as Map<String, dynamic>?;
    final stacks = json['stacks'] as Map<String, dynamic>? ?? {};
    _nextStack = json['nextStack'] as int? ?? 1;
    for (final address in {email, ...credentials.keys, ...holders.keys}) {
      try {
        final password = credentials[address] as String?;
        if (address != email && password == null) throw const FormatException();
        final code = codes[address] as String?;
        final holder = (holders[address] as List)
            .map((item) => ContactCard.fromJson(item as Map<String, dynamic>))
            .toList();
        if (address == email) DemoSeed.upgrade(holder, seedVersion);
        final value = personal?[address];
        final profile = value == null
            ? null
            : ContactCard.fromJson(value as Map<String, dynamic>);
        final ids = <String>{};
        for (final card in [...holder, ?profile]) {
          if (card.id.isEmpty ||
              !ids.add(card.id) ||
              InputRules.card(card.fields) != null) {
            throw const FormatException('Invalid demo card');
          }
        }
        final saved = stacks[address] as List?;
        final items = saved == null
            ? _defaults
            : [
                for (final item in saved)
                  CardStack.fromJson(item as Map<String, dynamic>),
              ];
        if (items.isEmpty || !items.first.isFavorites) {
          throw const FormatException('Invalid demo stacks');
        }

        // Install this account only after all of its records have parsed.
        if (password != null) _credentials[address] = password;
        if (code != null) _recoveryHashes[address] = code;
        _cards[address] = holder;
        if (saved != null) _stacks[address] = items;
        if (profile != null) {
          _personalCards[address] = address == email
              ? DemoSeed.upgradePersonal(profile, seedVersion)
              : profile;
        } else if (personal != null) {
          _personalCards.remove(address);
        }
      } on FormatException {
        _damaged.add(address);
      } on TypeError {
        _damaged.add(address);
      }
    }
    if (_damaged.isNotEmpty) _source = json;
  }

  void _save({
    bool preserveDamaged = true,
    Map<String, List<ContactCard>>? cards,
    Map<String, ContactCard>? personalCards,
    Map<String, List<CardStack>>? stacks,
    Map<String, String>? credentials,
    Map<String, String>? recoveryHashes,
  }) {
    if (_storage == null) return;
    if (_unreadable) _checkStorage(email);
    final snapshot = <String, dynamic>{
      'seedVersion': DemoSeed.version,
      'credentials': credentials ?? _credentials,
      'recoveryHashes': recoveryHashes ?? _recoveryHashes,
      'cards': cards ?? _cards,
      'personalCards': personalCards ?? _personalCards,
      'stacks': stacks ?? _stacks,
      'nextStack': _nextStack,
    };
    if (preserveDamaged && _damaged.isNotEmpty) {
      for (final field in [
        'credentials',
        'recoveryHashes',
        'cards',
        'personalCards',
        'stacks',
      ]) {
        final previous = _source[field] as Map? ?? {};
        final merged = Map<String, dynamic>.from(snapshot[field] as Map);
        for (final address in _damaged) {
          merged.remove(address);
          if (previous.containsKey(address)) {
            merged[address] = previous[address];
          }
        }
        snapshot[field] = merged;
      }
    }
    _storage.data = jsonEncode(snapshot);
  }

  void _updateCards(
    Session session,
    List<ContactCard> cards, {
    List<CardStack>? stacks,
  }) {
    // Commit in memory only after the browser accepts the change.
    if (_storage != null) {
      _save(
        cards: {..._cards, session.email: cards},
        stacks: stacks == null ? null : {..._stacks, session.email: stacks},
      );
    }
    if (stacks != null) _stacks[session.email] = stacks;
    _cards[session.email] = cards;
  }

  @override
  Future<Session?> read() async => _active;

  @override
  Future<void> write(Session session) async {
    _holder(session);
    _save();
    _storage?.activeEmail = session.email;
    _active = session;
  }

  @override
  Future<void> clear() async {
    _storage?.activeEmail = null;
    _active = null;
  }

  String _normalize(String address) => address.trim().toLowerCase();

  Future<String> _credential(String secret, [String? previous]) async {
    final storage = _storage;
    if (storage == null) return secret;
    return storage.passwordHash(secret, previous: previous);
  }

  void _checkCredentials(String address, String secret) {
    final error = InputRules.email(address) ?? InputRules.password(secret);
    if (error != null) throw ApiFailure(error, status: 400);
  }

  Session _startSession(String address) {
    final token = 'demo-session-${_nextToken++}';
    _sessions[token] = address;
    return Session(token: token, email: address);
  }

  List<ContactCard> _holder(Session session) {
    if (_sessions[session.token] != session.email) {
      throw const ApiFailure(
        'Войдите снова, чтобы открыть визитки.',
        status: 401,
      );
    }
    return _cards[session.email]!;
  }

  CardFields _clean(CardFields fields) {
    final clean = CardFields.fromJson(fields.toJson());
    final error = InputRules.card(clean);
    if (error != null) throw ApiFailure(error, status: 400);
    return clean;
  }

  int _find(List<ContactCard> holder, String id) {
    final index = holder.indexWhere((card) => card.id == id);
    if (index == -1) throw const ApiFailure('Визитка не найдена.', status: 404);
    return index;
  }

  @override
  Future<Session> register(String email, String password) async {
    final address = _normalize(email);
    _checkStorage(address);
    _checkCredentials(address, password);
    if (_cards.containsKey(address)) {
      throw const ApiFailure('Аккаунт с такой почтой уже есть.', status: 409);
    }
    _credentials[address] = await _credential(password);
    _cards[address] = [];
    return _startSession(address);
  }

  Future<bool> _matches(String address, String password) async {
    final previous = _credentials[address];
    if (previous == null) {
      return address == DemoApi.email && password == DemoApi.password;
    }
    return previous == await _credential(password, previous) &&
        previous == _credentials[address];
  }

  @override
  Future<Session> login(String email, String password) async {
    final address = _normalize(email);
    _checkStorage(address);
    _checkCredentials(address, password);
    if (!await _matches(address, password)) {
      throw const ApiFailure('Проверьте почту и пароль.', status: 401);
    }
    return _startSession(address);
  }

  bool get hasCustomPassword => _credentials.containsKey(email);

  Future<Map<String, String>> _updatedCredentials(
    String address,
    String newPassword,
  ) async {
    // The built-in account only needs an override while its password differs.
    if (address == email && newPassword == password) {
      return {..._credentials}..remove(email);
    }
    final credential = await _credential(newPassword);
    return {..._credentials, address: credential};
  }

  @override
  Future<bool> hasRecoveryCode(Session session) async {
    _holder(session);
    return _recoveryHashes.containsKey(session.email);
  }

  String _codeHash(String code) =>
      sha256.convert(utf8.encode(InputRules.cleanCode(code))).toString();

  String _rotateCode(String address, {Map<String, String>? credentials}) {
    const alphabet = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ234567';
    final random = Random.secure();
    final code = List.generate(24, (_) => alphabet[random.nextInt(32)]).join();
    final hash = _codeHash(code);
    _save(
      credentials: credentials,
      recoveryHashes: {..._recoveryHashes, address: hash},
    );
    if (credentials != null) _credentials = credentials;
    _recoveryHashes[address] = hash;
    return code;
  }

  Future<void> _verifyPassword(Session session, String password) async {
    _holder(session);
    _checkCredentials(session.email, password);
    if (!await _matches(session.email, password)) {
      throw const ApiFailure('Проверьте текущий пароль.', status: 403);
    }
    _holder(session);
  }

  @override
  Future<String> issueRecoveryCode(
    Session session,
    String password, {
    bool replace = false,
  }) async {
    await _verifyPassword(session, password);
    if (!replace && _recoveryHashes.containsKey(session.email)) {
      throw const ApiFailure('Резервный код уже создан.', status: 409);
    }
    return _rotateCode(session.email);
  }

  @override
  Future<void> changePassword(
    Session session,
    String password,
    String newPassword,
  ) async {
    _checkCredentials(session.email, newPassword);
    if (password == newPassword) {
      throw const ApiFailure(
        'Новый пароль должен отличаться от текущего.',
        status: 400,
      );
    }
    await _verifyPassword(session, password);
    final credentials = await _updatedCredentials(session.email, newPassword);
    _holder(session);
    _save(credentials: credentials);
    _credentials = credentials;
    _sessions.removeWhere(
      (token, owner) => owner == session.email && token != session.token,
    );
    if (_active?.email == session.email && _active?.token != session.token) {
      await clear();
    }
  }

  @override
  Future<String> resetPassword(
    String email,
    String code,
    String password,
  ) async {
    final address = _normalize(email);
    _checkStorage(address);
    _checkCredentials(address, password);
    final credentials = await _updatedCredentials(address, password);
    if (!_cards.containsKey(address) ||
        _recoveryHashes[address] != _codeHash(code)) {
      throw const ApiFailure('Проверьте почту и резервный код.', status: 403);
    }
    final next = _rotateCode(address, credentials: credentials);
    _sessions.removeWhere((_, owner) => owner == address);
    if (_active?.email == address) await clear();
    return next;
  }

  @override
  Future<void> logout(Session session) async {
    _holder(session);
    _sessions.remove(session.token);
    if (_active?.token == session.token) await clear();
  }

  // The account's cards are already in memory when the session is restored.
  CardCollection? cachedCards(Session session) =>
      session == _active ? _collection(session) : null;

  CardCollection _collection(Session session) => (
    cards: List<ContactCard>.unmodifiable(_holder(session)),
    personal: _personalCards[session.email],
  );

  @override
  Future<CardCollection> loadCards(Session session) async =>
      _collection(session);

  List<CardStack> cachedStacks(Session session) {
    _holder(session);
    return List.unmodifiable(_stacks[session.email] ?? _defaults);
  }

  @override
  Future<List<CardStack>> listStacks(Session session) async =>
      cachedStacks(session);

  void _saveStacks(Session session, List<CardStack> stacks) {
    _save(stacks: {..._stacks, session.email: stacks});
    _stacks[session.email] = stacks;
  }

  String _stackName(List<CardStack> stacks, String name, {String? except}) {
    name = name.trim();
    final error = InputRules.stackName(name);
    if (error != null) throw ApiFailure(error, status: 400);
    if (stacks.any(
      (s) => s.id != except && s.name.toLowerCase() == name.toLowerCase(),
    )) {
      throw const ApiFailure('Стопка с таким названием уже есть.', status: 409);
    }
    return name;
  }

  CardStack _stack(List<CardStack> stacks, String id, {bool editing = false}) {
    final item = stacks.where((s) => s.id == id).firstOrNull;
    if (item == null) throw const ApiFailure('Стопка не найдена.', status: 404);
    if (editing && item.isFavorites) {
      throw const ApiFailure(
        'Избранное нельзя переименовать или удалить.',
        status: 403,
      );
    }
    return item;
  }

  @override
  Future<CardStack> createStack(
    Session session,
    String name, {
    String? cardId,
  }) async {
    final stacks = cachedStacks(session);
    if (cardId != null) _find(_holder(session), cardId);
    final stack = CardStack(
      id: 'stack-${_nextStack++}',
      name: _stackName(stacks, name),
      cardIds: Set.unmodifiable({?cardId}),
    );
    _saveStacks(session, [...stacks, stack]);
    return stack;
  }

  @override
  Future<void> renameStack(Session session, String id, String name) async {
    final stacks = cachedStacks(session);
    final stack = _stack(stacks, id, editing: true);
    final updated = stack.renamed(_stackName(stacks, name, except: id));
    _saveStacks(session, [
      for (final item in stacks) item.id == id ? updated : item,
    ]);
  }

  @override
  Future<void> deleteStack(Session session, String id) async {
    final stacks = cachedStacks(session);
    _stack(stacks, id, editing: true);
    _saveStacks(session, stacks.where((item) => item.id != id).toList());
  }

  @override
  Future<void> setMembership(
    Session session,
    String stackId,
    String cardId, {
    required bool present,
  }) async {
    final stacks = cachedStacks(session);
    _stack(stacks, stackId);
    _find(_holder(session), cardId);
    _saveStacks(session, [
      for (final item in stacks)
        item.id == stackId ? item.withCard(cardId, present) : item,
    ]);
  }

  void moveCard(Session session, String id, String destinationId) {
    final holder = _holder(session);
    final from = _find(holder, id);
    final to = _find(holder, destinationId);
    final cards = holder.toList();
    cards.insert(to, cards.removeAt(from));
    _updateCards(session, cards);
  }

  void _savePersonal(Session session, ContactCard? card) {
    final next = {..._personalCards}..remove(session.email);
    if (card != null) next[session.email] = card;
    _save(personalCards: next);
    _personalCards = next;
  }

  ContactCard _card(Session session, String id) {
    final holder = _holder(session);
    final personal = _personalCards[session.email];
    if (personal != null && id == personal.id) return personal;
    return holder[_find(holder, id)];
  }

  void _replace(Session session, ContactCard card) {
    if (card.id == _personalCards[session.email]?.id) {
      _savePersonal(session, card);
    } else {
      final holder = _holder(session);
      _updateCards(session, holder.toList()..[_find(holder, card.id)] = card);
    }
  }

  @override
  Future<ContactCard> createCard(
    Session session,
    CardFields fields, {
    bool personal = false,
  }) async {
    final holder = _holder(session);
    final clean = _clean(fields);
    final id = (fields.draftId ?? newCardId()).toLowerCase();
    if (!InputRules.cardId.hasMatch(id)) {
      throw const ApiFailure('Укажите UUID версии 4 в поле id', status: 400);
    }
    // Like the global cards primary key, include profiles and other owners.
    // Read the saved cards so retries work across demo reloads.
    for (final entry in _cards.entries) {
      final profile = _personalCards[entry.key];
      final ownProfile = profile?.id == id;
      final existing = ownProfile
          ? profile
          : entry.value.where((card) => card.id == id).firstOrNull;
      if (existing == null) continue;
      if (entry.key == session.email &&
          ownProfile == personal &&
          jsonEncode(existing.fields.toJson()) == jsonEncode(clean.toJson())) {
        return existing;
      }
      throw const ApiFailure(
        'Идентификатор визитки занят. Обновите список.',
        status: 409,
      );
    }
    if (personal && _personalCards.containsKey(session.email)) {
      throw const ApiFailure(
        'Личная визитка уже создана. Обновите список визиток.',
        status: 409,
      );
    }
    final now = DateTime.now();
    final card = ContactCard(
      id: id,
      fields: clean,
      createdAt: now,
      updatedAt: now,
    );
    if (personal) {
      _savePersonal(session, card);
    } else {
      _updateCards(session, [card, ...holder]);
    }
    return card;
  }

  @override
  Future<ContactCard> replaceCard(
    Session session,
    String id,
    CardFields fields, {
    DateTime? expectedUpdatedAt,
  }) async {
    final previous = _card(session, id);
    if (expectedUpdatedAt != null &&
        previous.updatedAt?.isAtSameMomentAs(expectedUpdatedAt) != true) {
      throw const ApiFailure(
        'Визитка изменилась. Обновите список и откройте её заново.',
        status: 409,
      );
    }
    final clean = _clean(fields);
    final card = ContactCard(
      id: id,
      fields: clean,
      photoVersion: previous.photoVersion,
      createdAt: previous.createdAt,
      updatedAt: DateTime.now(),
    );
    _replace(session, card);
    return card;
  }

  @override
  Future<ContactCard> mergeCards(
    Session session,
    ContactCard keep,
    ContactCard duplicate,
    CardFields fields,
  ) async {
    final holder = _holder(session);
    final first = holder[_find(holder, keep.id)];
    final second = holder[_find(holder, duplicate.id)];
    if (first.id == second.id ||
        first.fields.kind != fields.kind ||
        second.fields.kind != fields.kind) {
      throw const ApiFailure(
        'Выберите две разные визитки одного типа.',
        status: 400,
      );
    }
    if (first != keep || second != duplicate) {
      throw const ApiFailure(
        'Визитки изменились. Сравните их заново.',
        status: 409,
      );
    }
    final result = ContactCard(
      id: first.id,
      fields: _clean(fields),
      createdAt: first.createdAt,
      updatedAt: DateTime.now(),
      photoVersion: first.photoVersion,
    );
    _updateCards(
      session,
      [
        for (final card in holder)
          if (card.id != second.id) card.id == first.id ? result : card,
      ],
      stacks: [
        for (final stack in cachedStacks(session))
          stack.afterMerge(first.id, second.id),
      ],
    );
    _writePhoto(second.id, null);
    return result;
  }

  @override
  Future<void> deleteCard(Session session, String id) async {
    final holder = _holder(session);
    if (id == _personalCards[session.email]?.id) {
      _savePersonal(session, null);
      _writePhoto(id, null);
      return;
    }
    final index = _find(holder, id);
    _updateCards(
      session,
      holder.toList()..removeAt(index),
      stacks: [
        for (final item in cachedStacks(session)) item.withCard(id, false),
      ],
    );
    _writePhoto(id, null);
  }

  // Keep images outside the collection snapshot. Editing text never has to
  // serialize the entire photo library.
  void _writePhoto(String id, Uint8List? data) {
    if (_storage != null) {
      _storage.writePhoto(id, data == null ? null : base64Encode(data));
    } else if (data == null) {
      _memoryPhotos.remove(id);
    } else {
      _memoryPhotos[id] = data;
    }
  }

  @override
  Future<Uint8List> getPhoto(Session session, String id) async {
    final version = _card(session, id).photoVersion;
    if (version != null) {
      final saved = _storage?.readPhoto(id);
      var data = saved == null ? _memoryPhotos[id] : base64Decode(saved);
      final asset = DemoSeed.photoAssets[version];
      if (data == null && asset != null) {
        data = Uint8List.sublistView(await rootBundle.load(asset));
      }
      if (data != null && sha256.convert(data).toString() == version) {
        return data;
      }
    }
    throw const ApiFailure('Фото не найдено.', status: 404);
  }

  @override
  Future<ContactCard> setPhoto(
    Session session,
    ContactCard original,
    Uint8List? jpeg,
  ) async {
    final id = original.id;
    final previous = _card(session, id);
    if (jpeg != null && (jpeg.isEmpty || jpeg.length > 65536)) {
      throw const ApiFailure('Проверьте размер фото.', status: 413);
    }
    final version = jpeg == null ? null : sha256.convert(jpeg).toString();
    if (previous.photoVersion == version) return previous;
    if (previous.photoVersion != original.photoVersion) {
      throw ApiFailure.photoChanged;
    }
    final card = ContactCard(
      id: id,
      fields: previous.fields,
      createdAt: previous.createdAt,
      updatedAt: DateTime.now(),
      photoVersion: version,
    );
    final backup = _storage?.readPhoto(id);
    _writePhoto(id, jpeg);
    try {
      _replace(session, card);
    } catch (_) {
      _storage?.writePhoto(id, backup);
      rethrow;
    }
    return card;
  }
}
