import 'package:flutter_test/flutter_test.dart';
import 'package:kartholder/data/cardholder_api.dart';
import 'package:kartholder/data/demo_api.dart';
import 'package:kartholder/features/holder/card_symbol.dart';

void main() {
  test(
    'demo mixes people, companies, different designs and portraits',
    () async {
      final api = DemoApi();
      final session = await api.login(DemoApi.email, DemoApi.password);
      final cards = await api.listCards(session);
      final fields = cards.map((card) => card.fields);
      final people = cards.where((card) => !card.fields.isCompany);
      expect(cards.length, greaterThanOrEqualTo(30));
      expect(cards.map((card) => card.id).toSet(), hasLength(cards.length));
      expect(fields.map((f) => f.displayName).toSet(), hasLength(cards.length));
      expect(fields.map(InputRules.card), everyElement(isNull));
      final phones = fields.map((f) => f.phone).where((p) => p.isNotEmpty);
      expect(phones, hasLength(23));
      expect(phones.toSet(), hasLength(phones.length));
      expect(
        phones,
        everyElement(matches(r'^\+7 \(999\) \d{3}-\d{2}-\d{2}$')),
      );
      expect(fields.where((f) => f.isCompany).length, greaterThanOrEqualTo(5));
      final opening = fields.take(CardFinish.values.length);
      expect(
        opening.map((f) => f.design.finish).toSet(),
        CardFinish.values.toSet(),
      );
      expect(opening.map((f) => f.design.icon.isEmoji).toSet(), {true, false});
      expect(
        fields.map((f) => f.design.pattern).toSet(),
        CardPattern.values.toSet(),
      );
      expect(
        fields.map((f) => f.design.color).toSet().length,
        greaterThanOrEqualTo(20),
      );
      expect(
        fields.map((f) => f.design.icon).toSet().length,
        greaterThanOrEqualTo(20),
      );
      expect(fields.map((f) => f.design.showContacts).toSet(), {true, false});
      expect(people.any((card) => card.photoVersion == null), isTrue);
      final portraits = people.where((card) => card.photoVersion != null);
      expect(portraits.length, greaterThanOrEqualTo(10));
      expect(
        portraits.map((card) => card.photoVersion).toSet(),
        hasLength(portraits.length),
      );
    },
  );

  test('optional contact rules also apply to imported and demo cards', () {
    expect(InputRules.url('https://пример.рф/путь'), isNull);
    for (final url in ['https://', 'ftp://host', 'https://h/a b', 'abc']) {
      expect(InputRules.url(url), isNotNull);
    }
    for (final date in ['0000-01-01', '2001-02-29', '2999-01-01', '01/02']) {
      expect(InputRules.birthday(date), isNotNull);
    }
    expect(InputRules.notes('🌿' * 2000), isNull);
    expect(InputRules.notes('🌿' * 2001), isNotNull);
    expect(InputRules.notes('a\u0000b'), isNotNull);
    expect(CardFields.normalizeNotes(' а\r\nб\rв '), 'а\nб\nв');
    final long = 'я' * 513;
    for (final fields in [
      CardFields(fullName: 'Ира', address: long),
      CardFields(fullName: 'Ира', socialProfile: long),
      CardFields(fullName: 'Ира', messenger: long),
    ]) {
      expect(InputRules.card(fields), isNotNull);
    }
  });

  test(
    'the demo account opens a seeded holder and can change its own cards',
    () async {
      final api = DemoApi();
      final demo = await api.login(DemoApi.email, DemoApi.password);
      final seed = await api.listCards(demo);
      expect(seed.first.fields.fullName, 'Алиса Морозова');

      final card = await api.createCard(
        demo,
        const CardFields(fullName: 'Илья Романов'),
      );
      expect((await api.listCards(demo)).first.id, card.id);

      await api.replaceCard(
        demo,
        card.id,
        const CardFields(fullName: 'Илья Романов', company: 'Бюро'),
      );
      expect((await api.listCards(demo)).first.fields.company, 'Бюро');

      await api.deleteCard(demo, card.id);
      expect(await api.listCards(demo), seed);
    },
  );
}
