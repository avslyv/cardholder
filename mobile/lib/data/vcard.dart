import 'dart:convert';
import 'dart:typed_data';

import 'cardholder_api.dart';
import 'contact_links.dart';

/// IDs, creation/update timestamps and design stay local.
abstract final class VCard {
  static Uint8List encodeAll(Iterable<CardFields> contacts) {
    final bytes = BytesBuilder(copy: false);
    for (final fields in contacts) {
      bytes.add(encode(fields));
    }
    return bytes.takeBytes();
  }

  static Uint8List encode(CardFields fields) {
    final name = fields.fullName.trim();
    final parts = name.split(RegExp(r'\s+'));
    final family = parts.length > 1 ? parts.last : '';
    final given = parts.length > 1
        ? parts.take(parts.length - 1).join(' ')
        : name;
    final lines = [
      'BEGIN:VCARD',
      'VERSION:3.0',
      'FN:${_escape(fields.displayName.trim())}',
      if (fields.isCompany) 'X-ABShowAs:COMPANY',
      'N:${_escape(family)};${_escape(given)};;;',
      if (fields.company.isNotEmpty) 'ORG:${_escape(fields.company)}',
      if (fields.position.isNotEmpty) 'TITLE:${_escape(fields.position)}',
      if (fields.phone.isNotEmpty) 'TEL:${_escape(fields.phone)}',
      if (fields.email.isNotEmpty) 'EMAIL:${_escape(fields.email)}',
      if (fields.url.isNotEmpty) 'URL:${_escape(fields.url)}',
      if (fields.address.isNotEmpty) 'ADR:;;${_escape(fields.address)};;;;',
      if (fields.birthday.isNotEmpty) 'BDAY:${_escape(fields.birthday)}',
      for (final link in fields.contactLinks.entries)
        _contactLine(link.key, link.value),
      if (fields.notes.isNotEmpty) 'NOTE:${_escape(fields.notes)}',
      'END:VCARD',
    ];

    final bytes = BytesBuilder();
    for (final line in lines) {
      // Fold at 75 octets, keeping each UTF-8 character intact.
      var width = 0;
      for (final rune in line.runes) {
        final encoded = utf8.encode(String.fromCharCode(rune));
        if (width + encoded.length > 75) {
          bytes.add(const [13, 10, 32]);
          width = 1;
        }
        bytes.add(encoded);
        width += encoded.length;
      }
      bytes.add(const [13, 10]);
    }
    return bytes.takeBytes();
  }

  static String _contactLine(ContactService service, String value) {
    final social = service.group == ContactGroup.social;
    final key = social
        ? 'X-SOCIALPROFILE'
        : Uri.tryParse(value)?.hasScheme == true
        ? 'IMPP'
        : 'X-MESSENGER';
    final type = service.id == 0
        ? ''
        : social
        ? ';TYPE=${service.name}'
        : ';X-SERVICE-TYPE=${service.title}';
    return '$key$type:${_escape(value)}';
  }

  static ContactService? _service(String key, String header) {
    final group = switch (key) {
      'X-SOCIALPROFILE' || 'SOCIALPROFILE' => ContactGroup.social,
      'IMPP' || 'X-MESSENGER' => ContactGroup.messenger,
      _ => null,
    };
    if (group == null) return null;
    for (final parameter in header.split(';').skip(1)) {
      if (!parameter.startsWith('TYPE=') &&
          !parameter.startsWith('X-SERVICE-TYPE=')) {
        continue;
      }
      final types = parameter.split('=').last.replaceAll('"', '').split(',');
      for (final service in group.services) {
        if (service.id != 0 && types.contains(service.name.toUpperCase())) {
          return service;
        }
      }
    }
    return null;
  }

  static String _escape(String value) => value
      .replaceAll(r'\', r'\\')
      .replaceAll(RegExp(r'\r\n?|\n'), r'\n')
      .replaceAll(';', r'\;')
      .replaceAll(',', r'\,');

  static List<CardFields> decode(Uint8List bytes) {
    final contacts = <CardFields>[];
    Map<String, String>? values;
    final links = <ContactService, String>{};
    for (final line in _unfold(utf8.decode(bytes))) {
      final colon = line.indexOf(':');
      if (colon < 1) continue;
      final header = line.substring(0, colon).toUpperCase();
      final key = header.split(';').first.split('.').last;
      final raw = line.substring(colon + 1).trim();
      if (key == 'BEGIN' && raw.toUpperCase() == 'VCARD') {
        if (values != null) throw const FormatException('Nested vCard');
        values = {};
        links.clear();
      } else if (key == 'END' && raw.toUpperCase() == 'VCARD') {
        if (values == null) throw const FormatException('Unexpected END:VCARD');
        final kind = values.remove('KIND')?.toLowerCase();
        final showAs = values.remove('X-ABSHOWAS')?.toLowerCase();
        if (values.isEmpty && links.isEmpty) {
          throw const FormatException('Empty vCard');
        }
        links[ContactService.socialProfile] =
            values['X-SOCIALPROFILE'] ?? values['SOCIALPROFILE'] ?? '';
        links[ContactService.messenger] =
            values['IMPP'] ?? values['X-MESSENGER'] ?? '';
        final fn = values['FN'] ?? '';
        final org = values['ORG'] ?? '';
        final isCompany =
            kind == 'org' ||
            (kind == null &&
                (showAs == 'company' ||
                    (org.isNotEmpty &&
                        !values.containsKey('N') &&
                        (fn.isEmpty || fn == org))));
        final representative =
            values['N'] ?? (org.isNotEmpty && fn != org ? fn : '');
        contacts.add(
          CardFields(
            kind: isCompany ? CardKind.company : CardKind.person,
            fullName: isCompany
                ? representative
                : (values['FN'] ?? values['N'] ?? ''),
            company: isCompany && org.isEmpty ? fn : org,
            position: values['TITLE'] ?? values['ROLE'] ?? '',
            phone: values['TEL'] ?? '',
            email: values['EMAIL'] ?? '',
            url: values['URL'] ?? '',
            address: values['ADR'] ?? '',
            birthday: values['BDAY'] ?? '',
            socialProfile: ContactGroup.social.encode(links),
            messenger: ContactGroup.messenger.encode(links),
            notes: values['NOTE'] ?? '',
          ),
        );
        values = null;
      } else if (values != null && _keys.contains(key)) {
        final value = _readValue(key, header, raw);
        if (value.isEmpty) continue;
        final preferred = _preferred.hasMatch(header);
        if (_service(key, header) case final service?) {
          if (preferred || !links.containsKey(service)) links[service] = value;
        } else if (preferred || !values.containsKey(key)) {
          values[key] = value;
        }
      }
    }
    if (values != null) throw const FormatException('Missing END:VCARD');
    if (contacts.isEmpty) throw const FormatException('No contacts');
    return contacts;
  }

  static const _keys = {
    'KIND',
    'X-ABSHOWAS',
    'FN',
    'N',
    'ORG',
    'TITLE',
    'ROLE',
    'TEL',
    'EMAIL',
    'URL',
    'ADR',
    'BDAY',
    'X-SOCIALPROFILE',
    'SOCIALPROFILE',
    'IMPP',
    'X-MESSENGER',
    'NOTE',
  };
  static final _preferred = RegExp(r'[;,=]PREF(?:=1)?(?:[;,]|$)');

  static Iterable<String> _unfold(String text) sync* {
    final line = StringBuffer();
    var quotedPrintable = false;
    var continued = false;
    for (var part in LineSplitter.split(text)) {
      if (part.startsWith(' ') || part.startsWith('\t')) {
        part = part.substring(1);
      } else if (!continued) {
        if (line.isNotEmpty) yield line.toString();
        line.clear();
        final colon = part.indexOf(':');
        quotedPrintable =
            colon > 0 &&
            part
                .substring(0, colon)
                .toUpperCase()
                .contains('ENCODING=QUOTED-PRINTABLE');
      }
      continued = quotedPrintable && part.endsWith('=');
      line.write(continued ? part.substring(0, part.length - 1) : part);
    }
    if (line.isNotEmpty) yield line.toString();
  }

  static String _readValue(String key, String header, String value) {
    if (header.contains('ENCODING=QUOTED-PRINTABLE')) {
      final decoded = value.replaceAllMapped(
        RegExp(r'=([0-9A-Fa-f]{2})'),
        (match) => String.fromCharCode(int.parse(match[1]!, radix: 16)),
      );
      value = utf8.decode(latin1.encode(decoded));
    }
    // Keep an escaped semicolon in a company or name component.
    final parts = <String>[];
    final part = StringBuffer();
    for (var i = 0; i < value.length; i++) {
      final char = value[i];
      if (char == r'\' && i + 1 < value.length) {
        final next = value[++i];
        part.write(
          next == 'n' || next == 'N' ? (key == 'NOTE' ? '\n' : ' ') : next,
        );
      } else if (char == ';' && key == 'ORG') {
        break;
      } else if (char == ';' && (key == 'N' || key == 'ADR')) {
        parts.add(part.toString().trim());
        part.clear();
      } else {
        part.write(char);
      }
    }
    parts.add(part.toString().trim());
    if (key == 'N') {
      // Prefix, given name, additional names, family name, suffix.
      return [
        for (final i in [3, 1, 2, 0, 4])
          if (i < parts.length && parts[i].isNotEmpty) parts[i],
      ].join(' ');
    }
    if (key == 'NOTE') return CardFields.normalizeNotes(parts.first);
    final text = key == 'ADR'
        ? parts.where((part) => part.isNotEmpty).join(', ')
        : parts.first;
    final result = text.replaceAll(RegExp(r'[\r\n\t]+'), ' ');
    return switch (key) {
      'BDAY' when RegExp(r'^\d{8}$').hasMatch(result) =>
        '${result.substring(0, 4)}-${result.substring(4, 6)}-${result.substring(6)}',
      'TEL' => result.replaceFirst(RegExp('^tel:', caseSensitive: false), ''),
      'EMAIL' => result.replaceFirst(
        RegExp('^mailto:', caseSensitive: false),
        '',
      ),
      _ => result,
    };
  }
}
