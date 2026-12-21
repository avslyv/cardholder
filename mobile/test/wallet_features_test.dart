import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kartholder/app.dart';
import 'package:kartholder/data/cardholder_api.dart';
import 'package:kartholder/data/demo_api.dart';
import 'package:kartholder/data/rest_api.dart';
import 'package:kartholder/data/session_store.dart';
import 'package:kartholder/data/wallet_preferences.dart';
import 'package:kartholder/features/holder/card_face.dart';
import 'package:kartholder/features/holder/card_list.dart';
import 'package:kartholder/features/holder/card_list_options.dart';
import 'package:kartholder/features/holder/duplicate_match.dart';
import 'package:kartholder/features/holder/smart_stacks.dart';
import 'package:kartholder/features/holder/wallet_deck.dart';
import 'package:kartholder/features/holder/wallet_controller.dart';
import 'package:material_ui/material_ui.dart';

const _anna = CardFields(
  fullName: 'Анна Ли',
  company: 'Бюро Слой',
  phone: '8 (999) 555-12-34',
  email: 'ann@example.org',
  birthday: '1990-12-31',
  notes: 'Проект',
  design: CardDesign(showContacts: true, color: '#2655CC'),
);
const _ivan = CardFields(
  fullName: 'Иван',
  company: 'бюро   слой',
  phone: '12345',
  birthday: '1985-01-01',
  design: CardDesign(color: '#ABCDEF'),
);
const _copy = CardFields(
  fullName: 'Ли Анна',
  phone: '+79995551234',
  email: 'work@example.org',
  notes: 'Встреча',
  address: 'Москва',
);

Future<void> _tap(WidgetTester tester, Finder target) async {
  if (target.hitTestable().evaluate().isEmpty) {
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
  }
  await tester.tap(target);
  await tester.pumpAndSettle();
}

void main() {
  test('every contact value survives a merge from either side', () {
    const all = CardFields(
      fullName: 'Иван',
      company: 'Компания',
      position: 'Автор',
      phone: '1234',
      email: 'a@example.org',
      url: 'https://example.org',
      address: 'Москва',
      birthday: '2001-02-03',
      socialProfile: 'profile',
      messenger: 'message',
      notes: 'заметка',
      design: CardDesign(
        icon: CardSymbol.heart,
        color: '#FFFFFF',
        pattern: CardPattern.paws,
        finish: CardFinish.embossed,
        showContacts: true,
      ),
    );
    final data = all.toJson();
    expect(
      data.keys.toSet().difference({'kind', ...all.design.toJson().keys}),
      MergeSelection.labels.keys.toSet(),
    );
    for (final key in MergeSelection.labels.keys) {
      final rest = CardFields.fromJson({...data, key: ''});
      final left = ContactCard(id: 'a', fields: rest);
      final right = ContactCard(
        id: 'b',
        fields: CardFields.fromJson({
          ...const CardFields().toJson(),
          key: data[key],
        }),
      );
      for (final pair in [
        DuplicatePair(left, right, []),
        DuplicatePair(right, left, []),
      ]) {
        final selection = MergeSelection(pair)..style = left;
        expect(selection.result.toJson(), data, reason: key);
      }
    }
  });

  test('manual order survives restart, additions and deletes and is scoped to an account', () async {
    FlutterSecureStorage.setMockInitialValues({});
    final api = DemoApi();
    final session = await api.register('order@example.test', 'testPassword!');
    final a = await api.createCard(session, _anna);
    final b = await api.createCard(session, _ivan);
    Future<WalletController> open() async {
      final next = WalletController(
        api,
        await api.login(session.email, 'testPassword!'),
        false,
        () async {},
      );
      await next.load();
      await next.restore();
      return next;
    }

    final first = await open();
    first.move(1, 0);
    await Future<void>.delayed(Duration.zero);
    first.dispose();
    final c = await api.createCard(session, _copy);
    final next = await open();
    expect(next.contacts.value.map((x) => x.id), [c.id, a.id, b.id]);
    await next.delete(a.id);
    await Future<void>.delayed(Duration.zero);
    next.dispose();
    final last = await open();
    expect(last.preferences.order, [c.id, b.id]);
    final other = WalletPreferences('other@example.test', demo: false);
    await other.restore();
    expect(other.order, isEmpty);
    last.dispose();
  });

  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test('upcoming birthdays cross year, DST and leap day boundaries', () {
    final now = DateTime(2026, 12, 31, 23, 59);
    final smart = SmartStacks(
      const [
        ContactCard(id: 'b', fields: _ivan),
        ContactCard(id: 'unknown', fields: _copy),
        ContactCard(id: 'a', fields: _anna),
      ],
      ['gone', 'a', 'b'],
      now,
    );
    expect(smart.find('birthdays')!.cardIds.toList(), ['a', 'b']);
    expect(smart.find('recent')!.cardIds.toList(), ['a', 'b']);
    expect(smart.birthdays['a']!.label, 'Сегодня · 31 декабря');
    expect(smart.birthdays['b']!.label, 'Завтра · 1 января');
    expect(UpcomingBirthday.next('2000-02-29', DateTime(2025, 2, 28))!.days, 0);
    expect(UpcomingBirthday.next('2000-02-29', DateTime(2024, 2, 28))!.days, 1);
    expect(
      UpcomingBirthday.next('1980-03-31', DateTime(2026, 3, 28, 21))!.days,
      3,
    );
    expect(UpcomingBirthday.next('1980-02-30', now), isNull);
  });

  test('color chips match defaults and custom colors across sort changes', () {
    const cards = [
      ContactCard(id: '1', fields: _copy),
      ContactCard(id: '2', fields: _ivan),
      ContactCard(id: '3', fields: _anna),
    ];
    final options = const CardListOptions()
        .toggleColor('#D9002B')
        .toggleColor('#ABCDEF')
        .withKind(CardKind.person)
        .sortBy(CardOrder.name)
        .reversed()
        .withFilters({CardFilter.birthday});
    expect(options.apply(cards).single.id, '2');
    expect(options.withFilters({}).apply(cards), hasLength(2));
    expect(options.clearFilters().apply(cards), hasLength(3));
  });

  test(
    'do not group people with companies, or all cards without a company',
    () {
      const person = ContactCard(id: '1', fields: _anna);
      const business = ContactCard(
        id: '2',
        fields: CardFields(
          kind: CardKind.company,
          company: 'Бюро Слой',
          email: 'ann@example.org',
        ),
      );
      const other = ContactCard(id: '3', fields: _ivan);
      const none = ContactCard(id: '4', fields: _copy);
      const cards = [person, business, other, none];
      expect(colleaguesOf(person, cards), [other]);
      expect(colleaguesOf(business, cards), [person, other]);
      expect(colleaguesOf(none, cards), isEmpty);
      expect(findDuplicates(cards).single.reasons, ['имя', 'телефон']);
      expect(
        findDuplicates([
          person,
          const ContactCard(
            id: '5',
            fields: CardFields(fullName: 'Аня', email: 'ANN@example.org'),
          ),
        ]).single.reasons,
        ['почта'],
      );
    },
  );

  test(
    'recent IDs are bounded, deduplicated and scoped to account and mode',
    () async {
      final prefs = WalletPreferences('a@example.org', demo: true);
      for (var i = 0; i < 22; i++) {
        prefs.opened('$i');
      }
      prefs.opened('10');
      expect(prefs.recent, hasLength(20));
      expect(prefs.recent.take(2), ['10', '21']);
      prefs.retain(['21', '9'], replacements: {'10': '9'});
      expect(prefs.recent, ['9', '21']);
      await Future<void>.delayed(Duration.zero);
      for (final item in [
        ('a@example.org', true),
        ('b@example.org', true),
        ('a@example.org', false),
      ]) {
        final restored = WalletPreferences(item.$1, demo: item.$2);
        await restored.restore();
        expect(
          restored.recent,
          item == ('a@example.org', true) ? ['9', '21'] : <String>[],
        );
      }
    },
  );

  test(
    'merge keeps the chosen photo and style, rejecting stale snapshots',
    () async {
      final api = DemoApi();
      final session = await api.register('a@example.org', 'testPass!');
      final a = await api.createCard(session, _anna);
      final b = await api.createCard(session, _copy);
      final image = Uint8List.fromList([1, 2, 3]);
      final updated = await api.setPhoto(session, b, image);
      await expectLater(
        api.mergeCards(session, a, b, _anna),
        throwsA(isA<ApiFailure>()),
      );
      expect(await api.listCards(session), hasLength(2));
      final draft = MergeSelection(findDuplicates([a, updated]).single);
      expect(draft.keep, updated);
      final kept = await api.mergeCards(
        session,
        draft.keep,
        draft.remove,
        draft.result,
      );
      expect(kept.fields.design.color, '#2655CC');
      expect(kept.fields.design.showContacts, isTrue);
      expect(await api.getPhoto(session, kept.id), image);
      expect(await api.listCards(session), hasLength(1));
    },
  );

  test(
    'REST merge sends both precise versions and reports a conflict',
    () async {
      final keep = ContactCard(
        id: 'a',
        fields: _anna,
        updatedAt: DateTime.utc(2025, 1, 1, 1, 1, 1, 22, 123),
      );
      final other = ContactCard(
        id: 'b',
        fields: _copy,
        updatedAt: DateTime.utc(2025),
      );
      final api = RestApi(
        Uri.parse('https://example.test/'),
        MockClient((request) async {
          expect(request.url.path, '/api/v1/cards/a/merges');
          expect(request.method, 'POST');
          expect(jsonDecode(request.body), {
            ..._anna.toJson(),
            'duplicate_id': 'b',
            'updated_at': '2025-01-01T01:01:01.022123Z',
            'duplicate_updated_at': '2025-01-01T00:00:00.000Z',
          });
          return http.Response('', 409);
        }),
      );
      await expectLater(
        api.mergeCards(
          const Session(email: 'a@example.org', token: 'abc'),
          keep,
          other,
          _anna,
        ),
        throwsA(
          isA<ApiFailure>().having(
            (e) => e.message,
            'conflict',
            contains('Визитки изменились'),
          ),
        ),
      );
    },
  );

  late DemoApi api;
  late Session session;
  late MemorySessionStore store;
  Future<void> start(WidgetTester tester, {bool duplicate = false}) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    api = DemoApi();
    session = await api.register('wallet@example.org', 'testPass!');
    store = MemorySessionStore();
    await store.write(session);
    await api.createCard(session, _anna);
    await api.createCard(session, duplicate ? _copy : _ivan);
    await tester.pumpWidget(CardholderApp(api: api, store: store, demo: true));
    await tester.pumpAndSettle();
  }

  final back = find.byTooltip('Назад');
  final menu = find.byTooltip('Действия с визитками');
  final stacks = find.byTooltip('Выбрать или создать стопку');
  final wallet = find.byKey(const Key('wallet-deck'));

  testWidgets(
    'recent stack follows colleagues, persists and excludes deleted cards',
    (tester) async {
      await start(tester);
      Future<void> tap(Finder f) => _tap(tester, f);
      await tap(wallet);
      expect(find.text('Коллеги'), findsOneWidget);
      await tap(find.text('Анна Ли'));
      await tap(back);
      expect(find.text('Иван'), findsOneWidget);
      await tap(back);
      await tester.pumpWidget(
        CardholderApp(key: UniqueKey(), api: api, store: store, demo: true),
      );
      await tester.pumpAndSettle();
      await tap(stacks);
      await tap(find.text('Недавно просмотренные'));
      List<String> visible() => tester
          .widget<CardList>(find.byType(CardList))
          .cards
          .map((e) => e.fields.fullName)
          .toList();
      expect(visible(), ['Анна Ли', 'Иван']);
      expect(
        tester.widget<WalletDeck>(find.byType(WalletDeck)).onReorder,
        isNull,
      );
      await tap(stacks);
      await tap(find.text('Ближайшие дни рождения'));
      expect(visible(), hasLength(2));
      expect(find.textContaining('декабря'), findsWidgets);
      await tap(wallet);
      await tap(find.text('Удалить визитку'));
      await tap(find.text('Удалить'));
      await tap(stacks);
      await tap(find.text('Недавно просмотренные'));
      expect(visible(), hasLength(1));
    },
  );

  testWidgets(
    'quick hide restores the previous mode without changing any design',
    (tester) async {
      await start(tester);
      Future<void> tap(Finder f) => _tap(tester, f);
      Finder phone(String number) => find.descendant(
        of: find.byType(CardFace),
        matching: find.text(number),
      );
      expect(phone('12345'), findsNothing);
      await tap(menu);
      await tap(find.text('Показывать на всех'));
      expect(phone('12345'), findsOneWidget);
      await tap(find.byTooltip('Скрыть телефон и почту'));
      expect(phone('12345'), findsNothing);
      await tester.pumpWidget(
        CardholderApp(key: UniqueKey(), api: api, store: store, demo: true),
      );
      await tester.pumpAndSettle();
      expect(phone('12345'), findsNothing);
      await tap(find.byTooltip('Вернуть показ телефона и почты'));
      expect(phone('12345'), findsOneWidget);
      await tap(menu);
      await tap(find.text('По настройкам визиток'));
      expect(phone('12345'), findsNothing);
      await tap(find.byTooltip('Следующая визитка'));
      expect(phone(_anna.email), findsOneWidget);
      await tap(find.byTooltip('Скрыть телефон и почту'));
      expect(phone(_anna.email), findsNothing);
      expect(
        (await api.listCards(session)).map((c) => c.fields.design.showContacts),
        [false, true],
      );
    },
  );

  testWidgets(
    'filter the list and search by custom color, then clear the chip',
    (tester) async {
      await start(tester);
      Future<void> tap(Finder f) => _tap(tester, f);
      await tap(find.byTooltip('Фильтры'));
      await tap(find.byTooltip('#ABCDEF'));
      await tap(find.text('Показать 1 визитку'));
      expect(find.widgetWithText(ListTile, 'Иван'), findsOneWidget);
      await tap(find.byTooltip('Поиск визиток'));
      expect(find.text('Найдено: 1'), findsOneWidget);
      await tap(find.byTooltip('Снять фильтр «#ABCDEF»'));
      expect(find.text('Все визитки'), findsOneWidget);
    },
  );

  testWidgets(
    'compare, cancel, then merge with chosen email and union of stacks',
    (tester) async {
      await start(tester, duplicate: true);
      Future<void> tap(Finder f) => _tap(tester, f);
      final cards = await api.listCards(session);
      await api.createStack(session, 'Работа', cardId: cards.first.id);
      await api.setMembership(
        session,
        'favorites',
        cards.last.id,
        present: true,
      );
      await tap(find.byTooltip('Обновить визитки'));
      await tap(menu);
      await tap(find.text('Поиск дубликатов'));
      await tap(find.text('Сравнить визитки'));
      await tap(find.text(_anna.email));
      await tap(find.text('Объединить визитки'));
      await tap(find.text('Отмена'));
      expect(await api.listCards(session), hasLength(2));
      await tap(find.text('Объединить визитки'));
      await tap(find.text('Объединить'));
      expect(find.text('Дубликаты не найдены'), findsOneWidget);
      final result = (await api.listCards(session)).single;
      expect(result.fields.email, _anna.email);
      expect(result.fields.address, _copy.address);
      expect(result.fields.notes, 'Встреча\nПроект');
      for (final stack in await api.listStacks(session)) {
        expect(stack.cardIds, {result.id});
      }
      await tap(back);
      expect(
        tester.widget<CardList>(find.byType(CardList)).cards,
        hasLength(1),
      );
    },
  );
}
