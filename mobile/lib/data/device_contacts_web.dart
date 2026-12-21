import 'dart:js_interop';

import 'package:web/web.dart' as web;

import 'cardholder_api.dart';

// The experimental Contact Picker API is not yet exposed by package:web.
extension on web.Navigator {
  external _ContactsManager? get contacts;
}

extension type _ContactsManager(JSObject _) implements JSObject {
  @JS('select')
  external JSAny? get selectMethod;
  @JS('getProperties')
  external JSAny? get propertiesMethod;
  external JSPromise<JSArray<JSString>> getProperties();
  external JSPromise<JSArray<_Contact>> select(
    JSArray<JSString> fields,
    _Options options,
  );
}

extension type _Options._(JSObject _) implements JSObject {
  external factory _Options({required bool multiple});
}

extension type _Contact(JSObject _) implements JSObject {
  external JSArray<JSString>? get name;
  external JSArray<JSString>? get tel;
  external JSArray<JSString>? get email;
  external JSArray<_Address>? get address;

  CardFields? get fields {
    final fullName = _first(name);
    final phone = _first(tel);
    final mail = _first(email);
    final postalAddress =
        address?.toDart
            .map((a) => a.text)
            .where((text) => text.isNotEmpty)
            .firstOrNull ??
        '';
    if (fullName.isEmpty &&
        phone.isEmpty &&
        mail.isEmpty &&
        postalAddress.isEmpty) {
      return null;
    }
    return CardFields(
      fullName: fullName,
      phone: phone,
      email: mail,
      address: postalAddress,
    );
  }
}

extension type _Address(JSObject _) implements JSObject {
  external JSArray<JSString>? get addressLine;
  external String? get city;
  external String? get region;
  external String? get postalCode;
  external String? get country;

  String get text => [
    ...?addressLine?.toDart.map((value) => value.toDart),
    ?city,
    ?region,
    ?postalCode,
    ?country,
  ].map(_clean).where((part) => part.isNotEmpty).join(', ');
}

String _clean(String value) =>
    value.replaceAll(RegExp(r'[\r\n\t]+'), ' ').trim();

String _first(JSArray<JSString>? values) =>
    values?.toDart
        .map((v) => _clean(v.toDart))
        .where((v) => v.isNotEmpty)
        .firstOrNull ??
    '';

/// Only capability detection runs before the user presses the button.
Future<List<CardFields>?> Function()? deviceContactPicker({
  web.Window? window,
}) {
  final host = window ?? web.window;
  if (!host.isSecureContext || host.top != host) return null;
  final manager = host.navigator.contacts;
  if (manager == null || !manager.selectMethod.isA<JSFunction>()) return null;
  return () async {
    try {
      final supported = manager.propertiesMethod.isA<JSFunction>()
          ? (await manager.getProperties().toDart).toDart.map((v) => v.toDart)
          : const ['name', 'tel', 'email'];
      final fields = [
        for (final field in ['name', 'tel', 'email', 'address'])
          if (supported.contains(field)) field.toJS,
      ];
      if (fields.isEmpty) throw UnsupportedError('No supported contact fields');
      final selection = await manager
          .select(fields.toJS, _Options(multiple: true))
          .toDart;
      final entries = selection.toDart;
      if (entries.isEmpty) return null;
      return [for (final entry in entries) ?entry.fields];
    } catch (error) {
      if (error.isA<web.DOMException>() &&
          (error as web.DOMException).name == 'AbortError') {
        return null;
      }
      rethrow;
    }
  };
}
