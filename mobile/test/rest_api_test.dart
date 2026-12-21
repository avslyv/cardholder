import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kartholder/data/cardholder_api.dart';
import 'package:kartholder/data/rest_api.dart';

void main() {
  test('a mobile client sends the card to the REST API with the signed-in token', () async {
    final id = newCardId();
    expect(InputRules.cardId.hasMatch(id), isTrue);
    final backend = MockClient((request) async {
      expect(request.method, 'POST');
      expect(request.url, Uri.parse('https://example.com/api/v1/cards'));
      expect(request.headers['authorization'], 'Bearer session-token');
      expect(request.headers.containsKey('Idempotency-Key'), isFalse);
      expect(jsonDecode(request.body), {
        'id': id,
        'kind': 'person',
        'full_name': 'Илья Романов',
        'company': 'Бюро',
        'position': '',
        'phone': '',
        'email': '',
      });
      return http.Response(
        '{"id":"$id","full_name":"Илья Романов","company":"Бюро","position":"","phone":"","email":""}',
        201,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    });
    final api = RestApi(Uri.parse('https://example.com/'), backend);

    final result = await api.createCard(
      const Session(token: 'session-token', email: 'owner@example.com'),
      CardFields(draftId: id, fullName: '  Илья Романов ', company: 'Бюро'),
    );
    expect(result.id, id);
    expect(result.fields.kind, CardKind.person);
    expect(result.fields.fullName, 'Илья Романов');
  });

  test(
    'an expired card request exposes a recoverable session failure',
    () async {
      final backend = MockClient(
        (_) async => http.Response(
          '{"error":{"code":"unauthorized","message":"expired"}}',
          401,
        ),
      );
      final api = RestApi(Uri.parse('https://example.com'), backend);
      await expectLater(
        api.listCards(
          const Session(token: 'expired', email: 'owner@example.com'),
        ),
        throwsA(
          isA<ApiFailure>().having(
            (error) => error.sessionExpired,
            'session expired',
            true,
          ),
        ),
      );
    },
  );
}
