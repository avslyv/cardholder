@TestOn('browser')
library;

import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:flutter_test/flutter_test.dart';
import 'package:kartholder/data/device_contacts_web.dart';
import 'package:web/web.dart' as web;

web.Window _window({
  JSObject? contacts,
  bool secure = true,
  bool embedded = false,
}) {
  final host = JSObject();
  host['top'] = embedded ? JSObject() : host;
  host['isSecureContext'] = secure.toJS;
  host['navigator'] = JSObject()..['contacts'] = contacts;
  return host as web.Window;
}

void main() {
  test('only exposes a picker in a secure top-level window with select', () {
    final contacts = JSObject()..['select'] = (() {}).toJS;
    expect(deviceContactPicker(window: _window()), isNull);
    expect(deviceContactPicker(window: _window(contacts: JSObject())), isNull);
    expect(
      deviceContactPicker(window: _window(contacts: contacts, secure: false)),
      isNull,
    );
    expect(
      deviceContactPicker(window: _window(contacts: contacts, embedded: true)),
      isNull,
    );
    expect(deviceContactPicker(window: _window(contacts: contacts)), isNotNull);
  });

  test('requests supported fields on tap and maps only shared data', () async {
    var calls = 0;
    final contacts = JSObject()
      ..['getProperties'] = (() => Future.value(
        ['name', 'tel', 'email', 'address', 'icon', 'other'].jsify()!,
      ).toJS).toJS
      ..['select'] = ((JSArray<JSString> fields, JSObject options) {
        calls++;
        expect(fields.dartify(), ['name', 'tel', 'email', 'address']);
        expect(options['multiple'].dartify(), isTrue);
        return Future.value(
          [
            {
              'name': ['  ', 'Анна\nЛи  '],
              'tel': [' ', '+7 000', '+7 111'],
              'email': ['a@example.test ', 'b@example.test'],
              'address': [
                {},
                {
                  'addressLine': ['Мира, 1', ''],
                  'city': 'Тула',
                  'region': '',
                  'postalCode': '300000',
                  'country': 'RU',
                },
              ],
            },
            {
              'name': [],
              'tel': ['123'],
            },
            {
              'name': ['  '],
              'tel': [],
              'email': [],
            },
          ].jsify()!,
        ).toJS;
      }).toJS;
    final pick = deviceContactPicker(window: _window(contacts: contacts))!;
    expect(calls, 0);
    final result = (await pick())!;
    expect(calls, 1);
    expect(result, hasLength(2));
    expect(result.first.fullName, 'Анна Ли');
    expect(result.first.phone, '+7 000');
    expect(result.first.email, 'a@example.test');
    expect(result.first.address, 'Мира, 1, Тула, 300000, RU');
    expect(result.last.phone, '123');
    expect(result.last.fullName, isEmpty);
  });

  test(
    'respects a limited picker and treats an empty result as cancellation',
    () async {
      final contacts = JSObject()
        ..['getProperties'] = (() => Future.value(
          ['tel', 'icon'].jsify()!,
        ).toJS).toJS
        ..['select'] = ((JSArray<JSString> fields, JSObject options) {
          expect(fields.dartify(), ['tel']);
          return Future.value([].jsify()!).toJS;
        }).toJS;
      expect(
        await deviceContactPicker(window: _window(contacts: contacts))!(),
        isNull,
      );
    },
  );

  test('a picker abort is silent, other failures reach the fallback', () async {
    for (final name in ['AbortError', 'NotAllowedError']) {
      final contacts = JSObject()
        ..['select'] = ((JSArray<JSString> fields, JSObject options) {
          expect(fields.dartify(), ['name', 'tel', 'email']);
          return Future<JSAny>.error(web.DOMException('Cancelled', name)).toJS;
        }).toJS;
      final pick = deviceContactPicker(window: _window(contacts: contacts))!;
      if (name == 'AbortError') {
        expect(await pick(), isNull);
      } else {
        await expectLater(pick(), throwsA(anything));
      }
    }
  });
}
