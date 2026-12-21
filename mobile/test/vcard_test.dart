import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:kartholder/data/cardholder_api.dart';
import 'package:kartholder/data/vcard.dart';

void main() {
  test('companies round trip separately from people with an employer', () {
    const cards = [
      CardFields(kind: CardKind.company, company: 'Дом, офис'),
      CardFields(
        kind: CardKind.company,
        company: 'Север',
        fullName: 'Ирина Белова',
        position: 'Директор',
        notes: 'Отдел продаж',
      ),
      CardFields(fullName: 'Ирина Белова', company: 'Север'),
    ];
    final bytes = VCard.encodeAll(cards);
    expect(utf8.decode(bytes), contains('FN:Север'));
    expect(
      VCard.decode(bytes).map((c) => c.toJson()),
      cards.map((c) => c.toJson()),
    );
    final imported = VCard.decode(
      utf8.encode(
        'BEGIN:VCARD\nKIND:org\nFN:Студия\nEND:VCARD\n'
        'BEGIN:VCARD\nORG:Маяк\nEND:VCARD\n'
        'BEGIN:VCARD\nFN:Анна\nORG:Маяк\nEND:VCARD\n',
      ),
    );
    expect(imported.map((c) => c.isCompany), [true, true, false]);
    expect(imported.map((c) => c.displayName), ['Студия', 'Маяк', 'Анна']);
  });

  test(
    'one VCF preserves all contacts in order, even with identical names',
    () {
      const contacts = [
        CardFields(fullName: 'Анна', company: 'Бюро; Москва'),
        CardFields(fullName: 'Анна', phone: '+1234567890'),
        CardFields(fullName: 'Даниил Ветров', email: 'd@example.org'),
      ];
      final bytes = VCard.encodeAll(contacts);
      final text = utf8.decode(bytes);
      expect('END:VCARD\r\nBEGIN:VCARD'.allMatches(text), hasLength(2));
      expect(
        VCard.decode(bytes).map((fields) => fields.toJson()),
        contacts.map((fields) => fields.toJson()),
      );
    },
  );

  test(
    'VCF uses UTF-8, CRLF and folded lines and preserves contact fields',
    () {
      final fields = CardFields(
        fullName: 'Алёна Ли',
        company: r'Бюро; Дизайн, A\Б',
        position: '🎨 ${List.filled(6, 'Арт-директор').join(' ')}',
        phone: '+7 (999) 000-00-01',
        email: 'alyona@example.org',
        url: 'https://example.org/a;b?x=a,b',
        address: 'Москва, Садовая; дом 12',
        birthday: '2000-02-29',
        socialProfile: 'https://social.example/alyona',
        messenger: 'Telegram @alyona',
        notes: 'Первая строка\nВторая, с точкой с запятой; и \\n',
      );
      final bytes = VCard.encode(fields);
      final text = utf8.decode(bytes);
      expect(
        text,
        startsWith(
          'BEGIN:VCARD\r\nVERSION:3.0\r\nFN:Алёна Ли\r\nN:Ли;Алёна;;;\r\n',
        ),
      );
      expect(text, contains(r'ORG:Бюро\; Дизайн\, A\\Б'));
      expect(text, contains('\r\n '));
      expect(text, endsWith('END:VCARD\r\n'));
      for (final line in text.split('\r\n')) {
        expect(utf8.encode(line).length, lessThanOrEqualTo(75));
      }
      expect(VCard.decode(bytes).single.toJson(), fields.toJson());
    },
  );

  test('reads grouped, folded and preferred fields and structured names', () {
    final contacts = VCard.decode(
      utf8.encode(
        '\uFEFFBEGIN:VCARD\nVERSION:4.0\n'
        'N:Соколов;Денис;Иванович;;\nORG:Север;Дизайн\n'
        'TITLE:Главный \n редактор\n'
        'TEL:123\nitem1.TEL;VALUE=uri;PREF=1:tel:+74950000000\n'
        'EMAIL:a@example.org\nEMAIL;TYPE=INTERNET,PREF:mailto:b@example.org\n'
        'item3.ADR;TYPE=HOME:;;Садовая 1;Москва;;111111;Россия\n'
        'BDAY:19900131\nIMPP;TYPE=HOME:xmpp:denis@example.org\n'
        'SOCIALPROFILE:@denis\nNOTE:Две\\nстроки\n'
        'END:VCARD\n'
        'begin:vcard\nVERSION:2.1\n'
        'FN;CHARSET=UTF-8;ENCODING=QUOTED-PRINTABLE:=D0=98=D0=B2=\r\n=D0=B0=D0=BD\r\n'
        'end:vcard',
      ),
    );
    expect(contacts, hasLength(2));
    expect(contacts.first.fullName, 'Денис Иванович Соколов');
    expect(contacts.first.company, 'Север');
    expect(contacts.first.position, 'Главный редактор');
    expect(contacts.first.phone, '+74950000000');
    expect(contacts.first.email, 'b@example.org');
    expect(contacts.first.address, 'Садовая 1, Москва, 111111, Россия');
    expect(contacts.first.birthday, '1990-01-31');
    expect(contacts.first.messenger, 'xmpp:denis@example.org');
    expect(contacts.first.socialProfile, '@denis');
    expect(contacts.first.notes, 'Две\nстроки');
    expect(contacts.last.fullName, 'Иван');
    expect(contacts.last.phone, isEmpty);
  });

  test('rejects a partial, nested or empty record even after a valid one', () {
    const valid = 'BEGIN:VCARD\nFN:Вера\nEND:VCARD\n';
    for (final suffix in [
      'BEGIN:VCARD\nFN:Анна\n',
      'BEGIN:VCARD\n$valid',
      'END:VCARD\n',
      'BEGIN:VCARD\nVERSION:3.0\nEND:VCARD\n',
    ]) {
      expect(
        () => VCard.decode(utf8.encode(valid + suffix)),
        throwsFormatException,
      );
    }
  });

  test('malformed and empty contacts cannot replace a draft', () {
    for (final text in [
      'FN:Иван',
      'BEGIN:VCARD\nFN:Иван',
      'BEGIN:VCARD\nVERSION:3.0\nEND:VCARD',
    ]) {
      expect(() => VCard.decode(utf8.encode(text)), throwsFormatException);
    }
  });
}
