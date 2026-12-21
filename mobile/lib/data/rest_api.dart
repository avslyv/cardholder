import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import 'cardholder_api.dart';

class RestApi extends CardholderApi {
  RestApi(this._baseUrl, this._client);

  final Uri _baseUrl;
  final http.Client _client;
  static const _timeout = Duration(seconds: 12);

  @override
  Future<Session> register(String email, String password) =>
      _authorize('users', 201, email, password);

  @override
  Future<Session> login(String email, String password) =>
      _authorize('sessions', 200, email, password);

  @override
  Future<bool> hasRecoveryCode(Session session) => _json(
    _request('GET', 'recovery-codes', 200, session: session),
    (json) => json['has_code'] as bool,
  );

  @override
  Future<String> issueRecoveryCode(
    Session session,
    String password, {
    bool replace = false,
  }) => _json(
    _request(
      'POST',
      'recovery-codes',
      201,
      session: session,
      payload: {
        'email': session.email,
        'password': password,
        if (replace) 'replace': true,
      },
    ),
    (json) => json['code'] as String,
  );

  @override
  Future<void> changePassword(
    Session session,
    String password,
    String newPassword,
  ) async {
    await _request(
      'PUT',
      'password',
      204,
      session: session,
      payload: {
        'email': session.email,
        'password': password,
        'new_password': newPassword,
      },
    );
  }

  @override
  Future<String> resetPassword(String email, String code, String password) =>
      _json(
        _request(
          'POST',
          'password-resets',
          200,
          payload: {
            'email': email.trim(),
            'code': InputRules.cleanCode(code),
            'password': password,
          },
        ),
        (json) => json['code'] as String,
      );

  Future<Session> _authorize(
    String path,
    int status,
    String email,
    String password,
  ) => _json(
    _request(
      'POST',
      path,
      status,
      payload: {'email': email.trim(), 'password': password},
    ),
    Session.fromJson,
  );

  @override
  Future<void> logout(Session session) async {
    await _request('DELETE', 'sessions/current', 204, session: session);
  }

  @override
  Future<List<CardStack>> listStacks(Session session) => _json(
    _request('GET', 'stacks', 200, session: session),
    (json) => [
      for (final value in json['stacks'] as List)
        CardStack.fromJson(value as Map<String, dynamic>),
    ],
  );

  @override
  Future<CardStack> createStack(
    Session session,
    String name, {
    String? cardId,
  }) => _json(
    _request(
      'POST',
      'stacks',
      201,
      session: session,
      payload: {'name': name.trim(), 'card_id': ?cardId},
    ),
    CardStack.fromJson,
  );

  @override
  Future<void> renameStack(Session session, String id, String name) async {
    await _request(
      'PUT',
      'stacks/${Uri.encodeComponent(id)}',
      204,
      session: session,
      payload: {'name': name.trim()},
    );
  }

  @override
  Future<void> deleteStack(Session session, String id) async {
    await _request(
      'DELETE',
      'stacks/${Uri.encodeComponent(id)}',
      204,
      session: session,
    );
  }

  @override
  Future<void> setMembership(
    Session session,
    String stackId,
    String cardId, {
    required bool present,
  }) async {
    await _request(
      present ? 'PUT' : 'DELETE',
      'stacks/${Uri.encodeComponent(stackId)}/cards/${Uri.encodeComponent(cardId)}',
      204,
      session: session,
    );
  }

  @override
  Future<CardCollection> loadCards(Session session) => _json(
    _request('GET', 'cards', 200, session: session),
    (json) => (
      personal: json['personal_card'] == null
          ? null
          : ContactCard.fromJson(json['personal_card'] as Map<String, dynamic>),
      cards: [
        for (final value in json['cards'] as List<dynamic>)
          ContactCard.fromJson(value as Map<String, dynamic>),
      ],
    ),
  );

  @override
  Future<ContactCard> createCard(
    Session session,
    CardFields fields, {
    bool personal = false,
  }) {
    final id = fields.draftId ?? newCardId();
    return _json(
      _request(
        'POST',
        'cards',
        201,
        session: session,
        payload: {
          'id': id,
          ...fields.toJson(),
          if (personal) 'is_personal': true,
        },
      ),
      (json) {
        final saved = ContactCard.fromJson(json);
        if (saved.id != id.toLowerCase()) {
          throw const FormatException('Unexpected card ID');
        }
        return saved;
      },
    );
  }

  @override
  Future<ContactCard> replaceCard(
    Session session,
    String id,
    CardFields fields, {
    DateTime? expectedUpdatedAt,
  }) => _json(
    _request(
      'PUT',
      'cards/${Uri.encodeComponent(id)}',
      200,
      session: session,
      payload: {
        ...fields.toJson(),
        'expected_updated_at': ?expectedUpdatedAt?.toUtc().toIso8601String(),
      },
    ),
    ContactCard.fromJson,
  );

  @override
  Future<ContactCard> mergeCards(
    Session session,
    ContactCard keep,
    ContactCard duplicate,
    CardFields fields,
  ) => _json(
    _request(
      'POST',
      'cards/${Uri.encodeComponent(keep.id)}/merges',
      200,
      session: session,
      payload: {
        ...fields.toJson(),
        'duplicate_id': duplicate.id,
        'updated_at': ?keep.updatedAt?.toUtc().toIso8601String(),
        'duplicate_updated_at': ?duplicate.updatedAt?.toUtc().toIso8601String(),
      },
    ),
    ContactCard.fromJson,
  );

  @override
  Future<void> deleteCard(Session session, String id) async {
    await _request(
      'DELETE',
      'cards/${Uri.encodeComponent(id)}',
      204,
      session: session,
    );
  }

  @override
  Future<Uint8List> getPhoto(Session session, String id) async {
    final response = await _request(
      'GET',
      'cards/${Uri.encodeComponent(id)}/photo',
      200,
      session: session,
      accept: 'image/jpeg',
    );
    return response.bodyBytes;
  }

  @override
  Future<ContactCard> setPhoto(
    Session session,
    ContactCard original,
    Uint8List? jpeg,
  ) => _json(
    _request(
      jpeg == null ? 'DELETE' : 'PUT',
      'cards/${Uri.encodeComponent(original.id)}/photo',
      200,
      session: session,
      jpeg: jpeg,
      expectedPhotoVersion: original.photoVersion,
    ),
    ContactCard.fromJson,
  );

  Future<T> _json<T>(
    Future<http.Response> pending,
    T Function(Map<String, dynamic>) decode,
  ) async {
    final response = await pending;
    try {
      return decode(
        jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>,
      );
    } on FormatException {
      throw const ApiFailure('Не удалось прочитать ответ сервера.');
    } on TypeError {
      throw const ApiFailure('Не удалось прочитать ответ сервера.');
    }
  }

  Future<http.Response> _request(
    String method,
    String path,
    int expectedStatus, {
    Session? session,
    Map<String, Object>? payload,
    String accept = 'application/json',
    Uint8List? jpeg,
    String? expectedPhotoVersion,
  }) async {
    final request = http.Request(method, _baseUrl.resolve('/api/v1/$path'))
      ..followRedirects = false
      ..headers['Accept'] = accept;
    if (session != null) {
      request.headers['Authorization'] = 'Bearer ${session.token}';
    }
    if (expectedPhotoVersion != null) {
      request.headers['X-Expected-Photo-Version'] = expectedPhotoVersion;
    }
    if (jpeg != null) {
      request.headers['Content-Type'] = 'image/jpeg';
      request.bodyBytes = jpeg;
    }
    if (payload != null) {
      request.headers['Content-Type'] = 'application/json; charset=utf-8';
      request.body = jsonEncode(payload);
    }

    final http.Response response;
    try {
      response = await _client
          .send(request)
          .then(http.Response.fromStream)
          .timeout(_timeout);
    } on TimeoutException {
      throw const ApiFailure('Сервер не ответил вовремя. Попробуйте ещё раз.');
    } on http.ClientException {
      throw const ApiFailure(
        'Не удалось связаться с сервером. Проверьте соединение.',
      );
    }
    if (response.statusCode == expectedStatus) return response;
    if (response.statusCode == 409 && path.endsWith('/photo')) {
      throw ApiFailure.photoChanged;
    }

    String? code;
    try {
      final data = jsonDecode(utf8.decode(response.bodyBytes));
      if (data case {'error': {'code': String value}}) code = value;
    } on FormatException {
      // A proxy can also return plain text.
    }
    final message = switch (response.statusCode) {
      400 => 'Проверьте введённые данные.',
      401 =>
        session == null ? 'Проверьте почту и пароль.' : 'Срок сеанса истёк.',
      403 when path == 'recovery-codes' || path == 'password' =>
        'Проверьте текущий пароль.',
      403 when path == 'password-resets' => 'Проверьте почту и резервный код.',
      403 when path.startsWith('stacks/') =>
        'Избранное нельзя переименовать или удалить.',
      404 when path.startsWith('stacks') =>
        'Стопка или визитка удалена. Обновите список.',
      409 when path.startsWith('stacks') =>
        'Стопка с таким названием уже есть.',
      404 when code == 'photo_not_found' => 'Фото не найдено.',
      409 when code == 'card_id_conflict' =>
        'Идентификатор визитки занят. Обновите список.',
      409 when method == 'PUT' && path.startsWith('cards/') =>
        'Визитка изменилась. Обновите список и откройте её заново.',
      404 when path.startsWith('cards/') => 'Визитка не найдена.',
      409 when path == 'cards' =>
        'Личная визитка уже создана. Обновите список визиток.',
      409 when path.endsWith('/merges') =>
        'Визитки изменились. Обновите список и сравните их заново.',
      409 when path == 'recovery-codes' => 'Резервный код уже создан.',
      409 => 'Аккаунт с такой почтой уже есть.',
      413 when jpeg != null => 'Фото должно занимать не больше 64 КиБ.',
      415 when jpeg != null => 'Выберите фотографию в формате JPEG.',
      429 => 'Слишком много попыток. Повторите позже.',
      _ => 'Сервер не смог выполнить запрос. Попробуйте позже.',
    };
    throw ApiFailure(message, status: response.statusCode);
  }
}
