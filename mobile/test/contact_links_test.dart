import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:kartholder/data/cardholder_api.dart';
import 'package:kartholder/data/contact_links.dart';
import 'package:kartholder/data/contact_qr.dart';
import 'package:kartholder/data/demo_seed.dart';
import 'package:kartholder/data/vcard.dart';
import 'package:kartholder/features/holder/duplicate_match.dart';

void main() {
  const links = {
    ContactService.instagram: '@artist',
    ContactService.x: 'https://x.com/artist',
    ContactService.linkedin: 'https://linkedin.com/in/artist',
    ContactService.facebook: 'https://facebook.com/artist',
    ContactService.vk: 'https://vk.com/artist',
    ContactService.telegram: 'https://t.me/artist',
    ContactService.whatsapp: 'https://wa.me/79991234567',
    ContactService.signal: '+7 999 123-45-67',
    ContactService.wechat: 'artist_1',
  };
  final fields = CardFields(
    fullName: 'Ира',
    socialProfile: ContactGroup.social.encode(links),
    messenger: ContactGroup.messenger.encode(links),
  );

  test('stable IDs are local to the two optional strings', () {
    expect(
      fields.socialProfile,
      '1:@artist,2:https://x.com/artist,3:https://linkedin.com/in/artist,4:https://facebook.com/artist,5:https://vk.com/artist',
    );
    expect(
      fields.messenger,
      '1:https://t.me/artist,2:https://wa.me/79991234567,3:+7 999 123-45-67,4:artist_1',
    );
    expect(CardFields.fromJson(fields.toJson()).contactLinks, links);
    expect(
      ContactGroup.social.encode({
        ContactService.x: '   ',
        ContactService.telegram: '@me',
      }),
      isEmpty,
    );
    expect(ContactGroup.messenger.encode({}), isEmpty);
    expect(const CardFields().contactLinks, isEmpty);
    expect(ContactService.values.where((s) => s.meta), [
      ContactService.instagram,
      ContactService.facebook,
      ContactService.whatsapp,
    ]);
  });

  test(
    'escaping preserves URLs, commas, raw values and unrecognized records',
    () {
      const group = ContactGroup.social;
      const mixed = {
        ContactService.socialProfile: r'work, home\office',
        ContactService.vk: r'https://vk.com/a?test=1,2:3%20#fragment',
        ContactService.instagram: r'ñ\,5:профиль',
      };
      expect(group.decode(group.encode(mixed)), mixed);
      for (final raw in [
        '@studio',
        'http://example.test:8080',
        '98:one,1:two',
        '1:x,1:y',
        '1:x,',
        '1:',
      ]) {
        expect(group.decode(raw), {ContactService.socialProfile: raw});
        expect(group.encode(group.decode(raw)), raw);
      }
      const numeric = {ContactService.socialProfile: '1:custom'};
      expect(group.decode(group.encode(numeric)), numeric);
      expect(group.decode('1:@first, 5:@second'), {
        ContactService.instagram: '@first',
        ContactService.vk: '@second',
      });
    },
  );

  test('limit covers IDs and escapes and counts Unicode scalars', () {
    const group = ContactGroup.messenger;
    final value = group.encode({ContactService.telegram: '🍎' * 510});
    expect(group.validate(value), isNull);
    expect(group.validate('${value}x'), contains('512'));
    expect(
      group.validate(group.encode({ContactService.telegram: ',' * 256})),
      isNotNull,
    );
  });

  test(
    'VCF uses one named property per service, QR shares only selected ones',
    () {
      final bytes = VCard.encode(fields);
      final raw = utf8.decode(bytes);
      expect(raw, contains('X-SOCIALPROFILE;TYPE=instagram:@artist'));
      expect(raw, contains('IMPP;X-SERVICE-TYPE=Telegram:https://t.me/artist'));
      expect(raw, isNot(contains('1:@artist')));
      expect(VCard.decode(bytes).single.contactLinks, links);
      expect(qrContact(fields, QrField.values.toSet()).contactLinks, links);
      final qr = qrContact(fields, {QrField.x, QrField.signal});
      expect(VCard.decode(VCard.encode(qr)).single.contactLinks, {
        ContactService.x: links[ContactService.x],
        ContactService.signal: links[ContactService.signal],
      });
      expect(qrContact(fields, {}).contactLinks, isEmpty);
    },
  );

  test(
    'merge preserves distinct services and resolves each conflict separately',
    () {
      final first = ContactCard(
        id: 'a',
        fields: const CardFields(
          fullName: 'Ира',
          socialProfile: '@old',
          messenger: '1:@first,2:+123',
        ),
      );
      final second = ContactCard(
        id: 'b',
        fields: const CardFields(
          fullName: 'Ира',
          socialProfile: '5:@vk',
          messenger: '1:@second,4:wechat',
        ),
      );
      final merge = MergeSelection(DuplicatePair(first, second, []));
      expect(merge.choices['telegram'], ['@first', '@second']);
      merge.selected['telegram'] = '@second';
      expect(merge.result.messenger, '1:@second,2:+123,4:wechat');
      expect(merge.result.socialProfile, '5:@vk,0:@old');
      final file = VCard.encodeAll([merge.result, first.fields]);
      expect(VCard.decode(file).map((f) => f.contactLinks), [
        merge.result.contactLinks,
        first.fields.contactLinks,
      ]);
    },
  );

  test('saved examples gain labels without overwriting user edits', () {
    final vera = DemoSeed.cards.firstWhere(
      (c) => c.fields.fullName == 'Вера Ким',
    );
    final holder = [
      ContactCard.fromJson({
        ...vera.toJson(),
        'social_profile': '@custom',
        'messenger': 'Telegram @vera_kim',
      }),
    ];
    DemoSeed.upgrade(holder, 8);
    expect(holder.single.fields.socialProfile, '@custom');
    expect(
      holder.single.fields.contactLinks[ContactService.telegram],
      '@vera_kim',
    );
  });
}
