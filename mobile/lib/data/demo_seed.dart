import 'package:flutter/foundation.dart' show mapEquals;

import 'cardholder_api.dart';
import 'contact_links.dart';

// PhotoCache checks the JPEG's SHA-256. Keep the bytes out of localStorage
// and load the bundled file only when the portrait is actually visible.
enum _Portrait {
  artem('0898b2fc40862a0a90561fd8e726f389d87bf984d7009d2b6adbd51c6e41d931'),
  alisa('a6285aef8be66c50d093e4900879640fe05d79d9d962983b118ca15b03ffe33f'),
  vera('d13a64775730ab5d9294c9d4cf7637605ddfdc7099dc95716cef9321020eb4fc'),
  lev('7da7f4e7bf08aec945ede3802ff6d15eb088c0d68fad1b5a7fb99c2b43c32e37'),
  rita('122fa2034b900dcc05b2deab6f73013c2a2d8b90d4b59cc7a4e7d9673f8851be'),
  oleg('0c2b82cb41248f0f7a38478f80b9572d8d928b40fb744a69397ad3b5926ed343'),
  sofia('ccf4b5cd4035dfc471d7680dd483d45f5980ca5190c36c402670014beee978fd'),
  mark('aec3873759dd7dfc449f1b2eedd8c1d3ccb675cc625610ca1eefee88e3a69bcf'),
  elena('b367c5d34fff7d945cebae780964d0a1c7936789e62a8d00d54c47a0f31ce08b'),
  timur('7e7b6ac9022a765eaa010b502a488f542cffee12fd088b193f9b823479e2b919'),
  dasha('c968f690bd39d2c9195cf57d0d09db0dd8cde7464c0b401ecd5f01705b1a5907'),
  boris('784bf425181e2d8a6df2ba4d34dbe3a652e9a43bf187224d84d7d12a6dccd46f'),
  lidia('3d3c350185affc0eb08585897fc4e11d70e29fc7e0225add27d4a87b92976ca7'),
  nikita('59320198944a2f3fbb5e396518601701eb61fc55de117ac8f0309d990ead49f6'),
  amina('27860a082318168e72aa23976811a9aa2a8ce13c7f69ac06ac590bb997a7cd15'),
  vadim('d1b1557dca8fb2563e1ec5de45ba93420fb564af04f96f24b508c99ba1161ced'),
  asya('0d4d0ed97fcd5c008d0bbd023cadc2174cbca3b68b7ec3b21eacadc7ffa5016f');

  const _Portrait(this.version);
  final String version;
}

abstract final class DemoSeed {
  static const version = 9;
  static const originalCount = 4;

  static final photoAssets = {
    for (final portrait in _Portrait.values)
      portrait.version: 'assets/demo/${portrait.name}.jpg',
  };

  static final _now = DateTime.now();

  static final personalCard = ContactCard(
    id: '00000000-0000-4000-8002-000000000001',
    photoVersion: _Portrait.artem.version,
    fields: const CardFields(
      fullName: 'Артём',
      company: 'МТС',
      position: 'Lead Go',
      url: 'https://www.linkedin.com/in/avslyv/',
      notes: 'Я студент МФТИ. Подготовил этот небольшой проект в рамках курса МФТИ «Технические основы продуктового менеджмента».',
      design: CardDesign(
        icon: CardSymbol.code,
        color: '#D9002B',
        pattern: CardPattern.circuit,
      ),
    ),
    createdAt: _now,
    updatedAt: _now,
  );

  // Only the built-in project description is intended for sharing by default.
  static bool hasProjectNote(ContactCard card) =>
      card.id == personalCard.id &&
      card.fields.notes == personalCard.fields.notes;

  static ContactCard upgradePersonal(ContactCard card, int fromVersion) {
    if (fromVersion >= 6 ||
        card.id != personalCard.id ||
        card.photoVersion != null) {
      return card;
    }
    return ContactCard(
      id: card.id,
      fields: card.fields,
      photoVersion: personalCard.photoVersion,
      createdAt: card.createdAt,
      updatedAt: card.updatedAt,
    );
  }

  static ContactCard _card(
    int number,
    CardFields fields, {
    required int daysAgo,
    Duration? updatedAgo,
    _Portrait? portrait,
  }) {
    // IDs 5 onward in the original namespace may belong to user-created
    // cards in any account. Photo storage is shared across those accounts.
    final group = number <= originalCount ? '8000' : '8001';
    final suffix = number.toRadixString(16).padLeft(12, '0');
    final createdAt = _now.subtract(Duration(days: daysAgo));
    return ContactCard(
      id: '00000000-0000-4000-$group-$suffix',
      fields: fields,
      createdAt: createdAt,
      updatedAt: updatedAgo == null ? createdAt : _now.subtract(updatedAgo),
      photoVersion: portrait?.version,
    );
  }

  // Match both the seed ID and its exact old number. Keep edited numbers,
  // empty fields, imported contacts and all other saved fields intact.
  static void _upgradePhones(List<ContactCard> holder, int fromVersion) {
    // Default numbers that changed after versions 5–7, keyed by card number.
    const previousPhones = {
      4: '+7 (921) 480-73-12',
      5: '+7 (917) 265-40-05',
      7: '+7 (985) 715-38-26',
      8: '+7 (912) 604-31-58',
      9: '+7 (913) 326-87-41',
      12: '+7 (968) 742-50-19',
      14: '+7 (950) 387-41-20',
      15: '+7 (937) 169-85-34',
      16: '+7 (915) 408-16-93',
      20: '+7 (911) 725-30-64',
      21: '+7 (967) 540-27-13',
      26: '+7 (919) 283-61-74',
      28: '+7 (922) 510-80-08',
      29: '+7 (914) 637-02-95',
      30: '+7 (977) 352-64-10',
      31: '+7 (921) 805-43-72',
      34: '+7 (905) 641-78-53',
      37: '+7 (916) 284-06-37',
      38: '+7 (925) 730-18-62',
      39: '+7 (903) 516-92-08',
      40: '+7 (977) 351-84-20',
      41: '+7 (926) 608-29-14',
    };
    final replacements = <(String, String), String>{};
    for (final seed in cards) {
      if (seed.fields.phone.isEmpty) continue;
      final number = int.parse(seed.id.split('-').last, radix: 16);
      if (fromVersion >= 5) {
        final previous = previousPhones[number];
        if (previous != null) {
          replacements[(seed.id, previous)] = seed.fields.phone;
        }
        continue;
      }
      // Before v5 the suffix was the decimal card number, with two exceptions.
      final suffix = switch (number) {
        2 => '47',
        4 => '73',
        _ => number.toString().padLeft(2, '0'),
      };
      replacements[(seed.id, '+1 202 555 01$suffix')] = seed.fields.phone;
    }
    for (final (index, card) in holder.indexed) {
      final phone = replacements[(card.id, card.fields.phone)];
      if (phone == null) continue;
      holder[index] = ContactCard.fromJson({...card.toJson(), 'phone': phone});
    }
  }

  static void _upgradeDesigns(List<ContactCard> holder) {
    // v6 used a plain surface and a line icon on every example. Only
    // replace that exact design, even if a contact has since been moved.
    const previousIcons = {
      CardSymbol.emojiArt: CardSymbol.brush,
      CardSymbol.emojiBall: CardSymbol.football,
      CardSymbol.emojiBlossom: CardSymbol.flower,
      CardSymbol.emojiCamera: CardSymbol.camera,
      CardSymbol.emojiCat: CardSymbol.paw,
      CardSymbol.emojiClover: CardSymbol.leaf,
      CardSymbol.emojiCoffee: CardSymbol.coffee,
      CardSymbol.emojiCool: CardSymbol.happy,
      CardSymbol.emojiDiamond: CardSymbol.diamond,
      CardSymbol.emojiFire: CardSymbol.fire,
      CardSymbol.emojiGame: CardSymbol.gamepad,
      CardSymbol.emojiGlobe: CardSymbol.plane,
      CardSymbol.emojiGuitar: CardSymbol.bolt,
      CardSymbol.emojiHeart: CardSymbol.heart,
      CardSymbol.emojiMuscle: CardSymbol.fitness,
      CardSymbol.emojiParty: CardSymbol.mic,
      CardSymbol.emojiRocket: CardSymbol.rocket,
      CardSymbol.emojiSmile: CardSymbol.smile,
      CardSymbol.emojiStar: CardSymbol.star,
      CardSymbol.emojiWave: CardSymbol.badge,
    };
    final designs = {for (final card in cards) card.id: card.fields.design};
    for (final (index, card) in holder.indexed) {
      final design = designs[card.id];
      if (design == null) continue;
      final previous = design.copyWith(
        icon: previousIcons[design.icon],
        finish: CardFinish.plain,
      );
      if (!mapEquals(previous.toJson(), card.fields.design.toJson())) continue;
      holder[index] = ContactCard(
        id: card.id,
        fields: card.fields.withDesign(design),
        photoVersion: card.photoVersion,
        createdAt: card.createdAt,
        updatedAt: card.updatedAt,
      );
    }
  }

  // Only attach services to the original sample handles. Never guess which
  // network a user-entered handle belongs to or restore a deleted field.
  static void _upgradeLinks(List<ContactCard> holder) {
    final examples = {for (final card in cards) card.id: card.fields};
    for (final (index, card) in holder.indexed) {
      final seed = examples[card.id];
      if (seed == null) continue;
      final handle = ContactGroup.social
          .decode(seed.socialProfile)
          .values
          .singleOrNull;
      final telegram = seed.contactLinks[ContactService.telegram];
      final updateSocial =
          handle != null && card.fields.socialProfile == handle;
      final updateMessenger =
          telegram != null && card.fields.messenger == 'Telegram $telegram';
      if (updateSocial || updateMessenger) {
        holder[index] = ContactCard.fromJson({
          ...card.toJson(),
          if (updateSocial) 'social_profile': seed.socialProfile,
          if (updateMessenger) 'messenger': seed.messenger,
        });
      }
    }
  }

  static void upgrade(List<ContactCard> holder, int fromVersion) {
    if (fromVersion < 9) _upgradeLinks(holder);
    if (fromVersion < 7) _upgradeDesigns(holder);
    if (fromVersion < 8) _upgradePhones(holder, fromVersion);
    if (fromVersion == 2 || fromVersion == 3) {
      final additions = [_endovini, _bank];
      if (fromVersion == 2) {
        additions.addAll(_friends);
      } else {
        // Spread the old group only if it is still together in its original
        // order. Move the saved cards so edits and photos stay attached.
        final start = holder.indexWhere((c) => c.id == _friends.first.id);
        if (start >= 0 &&
            start + 2 < holder.length &&
            holder[start + 1].id == _friends[1].id &&
            holder[start + 2].id == _friends[2].id) {
          additions.addAll(holder.getRange(start + 1, start + 3));
          holder.removeRange(start + 1, start + 3);
        }
      }
      final byId = {for (final card in additions) card.id: card};
      for (final (index, card) in cards.indexed) {
        if (byId[card.id] case final addition?) {
          holder.insert(index.clamp(0, holder.length), addition);
        }
      }
      return;
    }
    if (fromVersion != 1) return;

    // Upgrade untouched originals in place, keeping edits, deletions and order.
    for (final card in cards.take(originalCount)) {
      final index = holder.indexWhere((item) => item.id == card.id);
      if (index < 0) continue;
      final previous = holder[index];
      final original = card.fields.withDesign(const CardDesign());
      if (previous.photoVersion == null &&
          mapEquals(previous.fields.toJson(), original.toJson())) {
        holder[index] = ContactCard(
          id: card.id,
          fields: card.fields,
          photoVersion: card.photoVersion,
          createdAt: previous.createdAt,
          updatedAt: previous.updatedAt,
        );
      }
    }
    holder.addAll(cards.skip(originalCount));
  }

  static final _friends = [
    _card(
      37,
      const CardFields(
        fullName: 'Лёха',
        phone: '+7 (999) 111-11-11',
        design: CardDesign(
          icon: CardSymbol.emojiCool,
          color: '#B8F779',
          pattern: CardPattern.zigzag,
          showContacts: true,
        ),
      ),
      daysAgo: 3,
    ),
    _card(
      38,
      const CardFields(
        fullName: 'Жека',
        phone: '+7 (999) 222-22-22',
        design: CardDesign(
          icon: CardSymbol.trophy,
          color: '#5035B5',
          pattern: CardPattern.rays,
          finish: CardFinish.metal,
          showContacts: true,
        ),
      ),
      daysAgo: 9,
    ),
    _card(
      39,
      const CardFields(
        fullName: 'Аня',
        phone: '+7 (999) 777-77-77',
        design: CardDesign(
          icon: CardSymbol.emojiSmile,
          color: '#FFACB0',
          pattern: CardPattern.flowers,
          finish: CardFinish.glass,
          showContacts: true,
        ),
      ),
      daysAgo: 11,
    ),
  ];

  static final _endovini = _card(
    40,
    const CardFields(
      fullName: 'Дмитрий Ендовини',
      phone: '+7 (999) 765-43-21',
      design: CardDesign(
        icon: CardSymbol.emojiWave,
        color: '#FFD4A1',
        pattern: CardPattern.waves,
        finish: CardFinish.matte,
        showContacts: true,
      ),
    ),
    daysAgo: 21,
  );

  static final _bank = _card(
    41,
    const CardFields(
      fullName: 'Дмитрий Банк',
      phone: '+7 (999) 444-44-44',
      design: CardDesign(
        icon: CardSymbol.work,
        color: '#063B83',
        pattern: CardPattern.arches,
        finish: CardFinish.metal,
        showContacts: true,
      ),
    ),
    daysAgo: 56,
  );

  static final cards = List<ContactCard>.unmodifiable([
    _card(
      1,
      const CardFields(
        fullName: 'Алиса Морозова',
        company: 'Форма',
        position: 'Арт-директор',
        email: 'alisa@forma.example',
        design: CardDesign(
          icon: CardSymbol.palette,
          color: '#D9002B',
          pattern: CardPattern.sparkles,
          finish: CardFinish.matte,
          showContacts: true,
        ),
      ),
      daysAgo: 2,
      portrait: _Portrait.alisa,
    ),
    _card(
      2,
      const CardFields(
        fullName: 'Даниил Ветров',
        company: 'Орбита',
        position: 'Руководитель продукта',
        email: 'dan@orbita.example',
        phone: '+7 (999) 123-45-67',
        design: CardDesign(
          icon: CardSymbol.emojiRocket,
          color: '#2655CC',
          pattern: CardPattern.orbits,
          finish: CardFinish.holographic,
          showContacts: true,
        ),
      ),
      daysAgo: 5,
      updatedAgo: const Duration(hours: 3),
    ),
    _card(
      3,
      const CardFields(
        fullName: 'Вера Ким',
        company: 'Контур',
        position: 'Фотограф',
        email: 'vera@kontur.example',
        url: 'https://kontur.example',
        address: 'Москва, ул. Садовая, 12',
        birthday: '1995-04-18',
        socialProfile: '1:@vera.photo',
        messenger: '1:@vera_kim',
        notes: 'Снимает портреты и репортажи.\nПисать после 10 утра.',
        design: CardDesign(
          icon: CardSymbol.emojiCamera,
          color: '#CEBFFF',
          pattern: CardPattern.rings,
          finish: CardFinish.glass,
        ),
      ),
      daysAgo: 7,
      portrait: _Portrait.vera,
    ),
    _card(
      4,
      const CardFields(
        fullName: 'Максим Орлов',
        company: 'Модуль',
        position: 'Архитектор',
        email: 'maxim@modul.example',
        phone: '+7 (999) 999-99-99',
        design: CardDesign(
          icon: CardSymbol.home,
          color: '#343B4D',
          pattern: CardPattern.skyline,
          finish: CardFinish.metal,
        ),
      ),
      daysAgo: 12,
      updatedAgo: const Duration(days: 4),
    ),
    _friends[0],
    _card(
      5,
      const CardFields(
        kind: CardKind.company,
        company: 'Кофейня Полдень',
        phone: '+7 (999) 000-00-00',
        address: 'Казань, ул. Тихая, 6',
        socialProfile: '5:@polden.coffee',
        notes:
            'Во дворе за книжным. По субботам с 11 утра проводят дегустации.',
        design: CardDesign(
          icon: CardSymbol.emojiCoffee,
          color: '#FFD16C',
          pattern: CardPattern.arches,
          finish: CardFinish.embossed,
          showContacts: true,
        ),
      ),
      daysAgo: 13,
    ),
    _card(
      6,
      const CardFields(
        fullName: 'Лев Громов',
        position: 'Звукорежиссёр',
        company: 'Дубль два',
        email: 'lev@dubl.example',
        messenger: '1:@lev_mix',
        url: 'https://dubl.example/live',
        notes: 'Сводил живой концерт в парке.',
        design: CardDesign(
          icon: CardSymbol.headphones,
          color: '#413080',
          pattern: CardPattern.equalizer,
          finish: CardFinish.holographic,
        ),
      ),
      daysAgo: 14,
      updatedAgo: const Duration(days: 1),
      portrait: _Portrait.lev,
    ),
    _card(
      7,
      const CardFields(
        fullName: 'Рита Лескова',
        position: 'Флорист',
        company: 'Тихий сад',
        phone: '+7 (999) 123-45-56',
        birthday: '1992-05-21',
        socialProfile: '1:@rita.bloom',
        notes: 'Для букета прислать фото и палитру за три дня.',
        design: CardDesign(
          icon: CardSymbol.emojiBlossom,
          color: '#A0E5CE',
          pattern: CardPattern.flowers,
          finish: CardFinish.matte,
          showContacts: true,
        ),
      ),
      daysAgo: 17,
      portrait: _Portrait.rita,
    ),
    _card(
      8,
      const CardFields(
        kind: CardKind.company,
        company: 'Веломастерская Ход',
        fullName: 'Пётр Власов',
        position: 'Механик',
        phone: '+7 (999) 222-33-44',
        email: 'service@hod.example',
        url: 'https://hod.example/repair',
        address: 'Пермь, ул. Речная, 18',
        notes: 'Зимнее хранение велосипедов. Вход со двора.',
        design: CardDesign(
          icon: CardSymbol.bike,
          color: '#106854',
          pattern: CardPattern.stripes,
          finish: CardFinish.metal,
          showContacts: true,
        ),
      ),
      daysAgo: 18,
    ),
    _card(
      9,
      const CardFields(
        fullName: 'Олег Седых',
        position: 'Горный гид',
        company: 'Верхняя тропа',
        phone: '+7 (999) 333-33-33',
        messenger: '1:@oleg_trail',
        notes: 'Ведёт группы на Алтае. В походе бывает без связи.',
        design: CardDesign(
          icon: CardSymbol.pin,
          color: '#A2D8F5',
          pattern: CardPattern.mountains,
        ),
      ),
      daysAgo: 20,
      portrait: _Portrait.oleg,
    ),
    _endovini,
    _card(
      10,
      const CardFields(
        fullName: 'София Нури',
        position: 'Керамист',
        url: 'https://nuri.example',
        address: 'Тула, Гончарный пер., 9',
        socialProfile: '1:@nuri.clay',
        notes: 'Спросить про обжиг чашек с синей глазурью.',
        design: CardDesign(
          icon: CardSymbol.emojiFire,
          color: '#F4BA90',
          pattern: CardPattern.ripples,
          finish: CardFinish.glass,
        ),
      ),
      daysAgo: 24,
      updatedAgo: const Duration(days: 8),
      portrait: _Portrait.sofia,
    ),
    _card(
      11,
      const CardFields(
        kind: CardKind.company,
        company: 'Студия Такт',
        email: 'rec@takt.example',
        url: 'https://takt.example',
        address: 'Москва, ул. Виниловая, 11',
        notes: 'Запись вокала и подкастов. В большой студии есть рояль.',
        design: CardDesign(
          icon: CardSymbol.music,
          color: '#164D66',
          pattern: CardPattern.dots,
          finish: CardFinish.embossed,
          showContacts: true,
        ),
      ),
      daysAgo: 26,
    ),
    _card(
      12,
      const CardFields(
        fullName: 'Марк Адамс',
        position: 'Ведущий',
        company: 'Радио Плюс',
        email: 'mark@radioplus.example',
        phone: '+7 (999) 444-55-66',
        socialProfile: '1:@mark.onair',
        birthday: '1994-11-09',
        design: CardDesign(
          icon: CardSymbol.emojiParty,
          color: '#FFB8D0',
          pattern: CardPattern.confetti,
          finish: CardFinish.holographic,
          showContacts: true,
        ),
      ),
      daysAgo: 29,
      portrait: _Portrait.mark,
    ),
    _card(
      13,
      const CardFields(
        fullName: 'Елена Вишнякова',
        position: 'Главный редактор',
        company: 'Поля',
        email: 'elena@polya.example',
        notes:
            'Познакомились на книжной ярмарке. Ждёт синопсис и первую главу.',
        design: CardDesign(
          icon: CardSymbol.book,
          color: '#722E4B',
          pattern: CardPattern.weave,
          finish: CardFinish.matte,
        ),
      ),
      daysAgo: 30,
      portrait: _Portrait.elena,
    ),
    _card(
      14,
      const CardFields(
        kind: CardKind.company,
        company: 'Ветклиника Лапа',
        phone: '+7 (999) 555-55-55',
        address: 'Омск, ул. Озёрная, 32',
        url: 'https://lapa.example/visit',
        notes: 'Отдельная приёмная для кошек.',
        design: CardDesign(
          icon: CardSymbol.emojiCat,
          color: '#D7E993',
          pattern: CardPattern.paws,
          showContacts: true,
        ),
      ),
      daysAgo: 32,
      updatedAgo: const Duration(days: 6),
    ),
    _card(
      15,
      const CardFields(
        fullName: 'Тимур Абдуллин',
        company: 'Тёплый хлеб',
        position: 'Шеф-повар',
        phone: '+7 (999) 666-77-88',
        socialProfile: '5:@timur.kitchen',
        notes: 'Готовит сезонные ужины на открытом огне.',
        design: CardDesign(
          icon: CardSymbol.restaurant,
          color: '#943D25',
          pattern: CardPattern.checkers,
          finish: CardFinish.embossed,
        ),
      ),
      daysAgo: 36,
      portrait: _Portrait.timur,
    ),
    _friends[1],
    _card(
      16,
      const CardFields(
        fullName: 'Дарья Рощина',
        position: 'Тренер по бегу',
        phone: '+7 (999) 777-88-99',
        messenger: '1:@dasha_run',
        birthday: '1999-02-14',
        notes: 'Тренируемся в парке по средам в 7 утра.',
        design: CardDesign(
          icon: CardSymbol.emojiMuscle,
          color: '#FF986D',
          pattern: CardPattern.rays,
          finish: CardFinish.matte,
          showContacts: true,
        ),
      ),
      daysAgo: 38,
      portrait: _Portrait.dasha,
    ),
    _card(
      17,
      const CardFields(
        kind: CardKind.company,
        company: 'Пиксельный лес',
        fullName: 'Богдан Лукин',
        position: 'Продюсер',
        url: 'https://pixelforest.example/games',
        email: 'play@pixelforest.example',
        notes: 'Команда мобильных игр. Ищут композитора для головоломки.',
        design: CardDesign(
          icon: CardSymbol.emojiGame,
          color: '#282250',
          pattern: CardPattern.cubes,
          finish: CardFinish.holographic,
        ),
      ),
      daysAgo: 41,
    ),
    _card(
      18,
      const CardFields(
        fullName: 'Борис Маркин',
        position: 'Разработчик',
        company: 'Логика',
        email: 'boris@logika.example',
        url: 'https://markin.example',
        messenger: '1:@b_markin',
        design: CardDesign(
          icon: CardSymbol.laptop,
          color: '#E6DFD7',
          pattern: CardPattern.none,
          finish: CardFinish.metal,
          showContacts: true,
        ),
      ),
      daysAgo: 42,
      updatedAgo: const Duration(days: 13),
      portrait: _Portrait.boris,
    ),
    _card(
      19,
      const CardFields(
        fullName: 'Яна Зорина',
        position: 'Тревел-консультант',
        company: 'Вне сезона',
        email: 'yana@offseason.example',
        url: 'https://offseason.example',
        notes: 'Помогла собрать маршрут по островам.',
        design: CardDesign(
          icon: CardSymbol.emojiGlobe,
          color: '#096889',
          pattern: CardPattern.balloon,
          finish: CardFinish.glass,
        ),
      ),
      daysAgo: 44,
    ),
    _card(
      20,
      const CardFields(
        kind: CardKind.company,
        company: 'Дом у озера',
        fullName: 'Антон Зарецкий',
        position: 'Управляющий',
        phone: '+7 (999) 888-88-88',
        email: 'stay@ozero.example',
        address: 'Карелия, пос. Сосны, 4',
        notes: 'В стоимость домика входит прокат лодки.',
        design: CardDesign(
          icon: CardSymbol.sun,
          color: '#FFE29F',
          pattern: CardPattern.forest,
          finish: CardFinish.embossed,
          showContacts: true,
        ),
      ),
      daysAgo: 46,
    ),
    _card(
      21,
      const CardFields(
        fullName: 'Лидия Журавлёва',
        position: 'Юрист',
        company: 'Линия права',
        email: 'lidia@line.example',
        phone: '+7 (999) 999-00-11',
        notes: 'Проверяет договоры с авторами и иллюстраторами.',
        design: CardDesign(
          icon: CardSymbol.scales,
          color: '#E6E9F1',
          pattern: CardPattern.arches,
        ),
      ),
      daysAgo: 48,
      portrait: _Portrait.lidia,
    ),
    _card(
      22,
      const CardFields(
        kind: CardKind.company,
        company: 'Мастерская Грань',
        email: 'atelier@gran.example',
        address: 'Самара, ул. Гранатовая, 15',
        socialProfile: '5:@gran.atelier',
        notes: 'Делают кольца по эскизам. Примерка по записи.',
        design: CardDesign(
          icon: CardSymbol.emojiDiamond,
          color: '#682FA5',
          pattern: CardPattern.diamonds,
          finish: CardFinish.holographic,
          showContacts: true,
        ),
      ),
      daysAgo: 51,
    ),
    _card(
      23,
      const CardFields(
        fullName: 'Фёдор Лунев',
        company: 'Спектр',
        position: 'Физик',
        email: 'lunev@spectrum.example',
        url: 'https://spectrum.example/lectures',
        birthday: '1986-12-11',
        design: CardDesign(
          icon: CardSymbol.science,
          color: '#8EE1ED',
          pattern: CardPattern.orbits,
          finish: CardFinish.glass,
        ),
      ),
      daysAgo: 55,
      updatedAgo: const Duration(days: 9),
    ),
    _bank,
    _card(
      24,
      const CardFields(
        fullName: 'Никита Пак',
        company: 'Ветер',
        position: 'Картограф',
        email: 'nikita@veter.example',
        socialProfile: '3:@pak.maps',
        notes: 'Делает рельефные карты Кавказа.',
        design: CardDesign(
          icon: CardSymbol.globe,
          color: '#144C42',
          pattern: CardPattern.compass,
          finish: CardFinish.embossed,
          showContacts: true,
        ),
      ),
      daysAgo: 58,
      portrait: _Portrait.nikita,
    ),
    _card(
      25,
      const CardFields(
        kind: CardKind.company,
        company: 'Фонд По пути',
        fullName: 'Инга Фомина',
        position: 'Координатор',
        url: 'https://poputi.example',
        email: 'team@poputi.example',
        messenger: '1:@poputi_team',
        notes: 'Волонтёры помогают пожилым людям с поездками по городу.',
        design: CardDesign(
          icon: CardSymbol.emojiHeart,
          color: '#FFADB8',
          pattern: CardPattern.hearts,
          finish: CardFinish.matte,
        ),
      ),
      daysAgo: 60,
    ),
    _card(
      26,
      const CardFields(
        fullName: 'Амина Закирова',
        position: 'Преподаватель вокала',
        phone: '+7 (999) 111-22-33',
        email: 'amina@vocal.example',
        birthday: '1991-08-03',
        notes: 'Уроки по вторникам и четвергам после 17 часов.',
        design: CardDesign(
          icon: CardSymbol.school,
          color: '#532A56',
          pattern: CardPattern.notes,
          finish: CardFinish.glass,
          showContacts: true,
        ),
      ),
      daysAgo: 63,
      updatedAgo: const Duration(days: 10),
      portrait: _Portrait.amina,
    ),
    _card(
      27,
      const CardFields(
        fullName: 'Анна Яшина',
        company: 'Живая крона',
        position: 'Дендролог',
        messenger: '1:@yashina_tree',
        notes: 'Спросить, когда пересаживать яблони.',
        design: CardDesign(
          icon: CardSymbol.emojiClover,
          color: '#D0EDC3',
          pattern: CardPattern.leaves,
          finish: CardFinish.matte,
        ),
      ),
      daysAgo: 65,
    ),
    _card(
      28,
      const CardFields(
        kind: CardKind.company,
        company: 'Восьмой гараж',
        phone: '+7 (999) 888-99-00',
        address: 'Екатеринбург, Заводской проезд, 8',
        notes: 'Реставрация ретроавтомобилей. Въезд через вторые ворота.',
        design: CardDesign(
          icon: CardSymbol.car,
          color: '#C4D7FA',
          pattern: CardPattern.checkers,
          finish: CardFinish.metal,
          showContacts: true,
        ),
      ),
      daysAgo: 68,
    ),
    _card(
      29,
      const CardFields(
        fullName: 'Вадим Соколов',
        company: 'Причал',
        position: 'Директор по логистике',
        email: 'vadim@port.example',
        phone: '+7 (999) 666-66-66',
        address: 'Владивосток, ул. Морская, 27',
        design: CardDesign(
          icon: CardSymbol.work,
          color: '#1A314F',
          pattern: CardPattern.sailboat,
        ),
      ),
      daysAgo: 71,
      portrait: _Portrait.vadim,
    ),
    _card(
      30,
      const CardFields(
        kind: CardKind.company,
        company: 'Сервис Заряд',
        fullName: 'Роман Цой',
        position: 'Мастер',
        phone: '+7 (999) 333-44-55',
        url: 'https://zaryad.example/order',
        notes: 'Ремонтируют синтезаторы и гитарные усилители.',
        design: CardDesign(
          icon: CardSymbol.emojiGuitar,
          color: '#FEBD5A',
          pattern: CardPattern.circuit,
          finish: CardFinish.metal,
          showContacts: true,
        ),
      ),
      daysAgo: 75,
      updatedAgo: const Duration(days: 17),
    ),
    _friends[2],
    _card(
      31,
      const CardFields(
        fullName: 'Светлана Гущина',
        position: 'Педиатр',
        company: 'Родник',
        phone: '+7 (999) 555-66-77',
        address: 'Псков, ул. Радужная, 5',
        notes: 'Приём в новом корпусе, кабинет 204.',
        design: CardDesign(
          icon: CardSymbol.medicine,
          color: '#90C9B0',
          pattern: CardPattern.clouds,
          finish: CardFinish.matte,
        ),
      ),
      daysAgo: 78,
    ),
    _card(
      32,
      const CardFields(
        fullName: 'Ася Миронова',
        company: 'Форма',
        position: 'Иллюстратор',
        email: 'hello@asya.example',
        url: 'https://asya.example/print',
        socialProfile: '1:@asya.ink',
        birthday: '2001-07-12',
        notes: 'Рисует обложки и афиши. Прислать размеры плаката.',
        design: CardDesign(
          icon: CardSymbol.emojiArt,
          color: '#FE9BE3',
          pattern: CardPattern.pinwheels,
          finish: CardFinish.embossed,
          showContacts: true,
        ),
      ),
      daysAgo: 81,
      portrait: _Portrait.asya,
    ),
    _card(
      33,
      const CardFields(
        kind: CardKind.company,
        company: 'Кинотеатр Луна',
        email: 'club@luna.example',
        address: 'Санкт-Петербург, ул. Экранная, 10',
        url: 'https://luna.example/club',
        notes: 'Киноклуб собирается в последний четверг месяца.',
        design: CardDesign(
          icon: CardSymbol.moon,
          color: '#26214A',
          pattern: CardPattern.planet,
          finish: CardFinish.holographic,
        ),
      ),
      daysAgo: 84,
    ),
    _card(
      34,
      const CardFields(
        fullName: 'Семён Борисов',
        company: 'Вираж',
        position: 'Капитан команды',
        phone: '+7 (999) 000-11-22',
        messenger: '1:@sema_goal',
        notes: 'Играем по воскресеньям на поле у реки.',
        design: CardDesign(
          icon: CardSymbol.emojiBall,
          color: '#AB1946',
          pattern: CardPattern.honeycomb,
          showContacts: true,
        ),
      ),
      daysAgo: 86,
    ),
    _card(
      35,
      const CardFields(
        kind: CardKind.company,
        company: 'Бюро Слой',
        fullName: 'Нина Артемьева',
        position: 'Технический директор',
        email: 'team@sloy.example',
        url: 'https://sloy.example/web',
        notes: 'Сайты для музеев и выставок.',
        design: CardDesign(
          icon: CardSymbol.code,
          color: '#075560',
          pattern: CardPattern.maze,
          finish: CardFinish.glass,
          showContacts: true,
        ),
      ),
      daysAgo: 90,
      updatedAgo: const Duration(days: 23),
    ),
    _card(
      36,
      const CardFields(
        fullName: 'Кира Рэй',
        position: 'Сценограф',
        socialProfile: '5:@kira.stage',
        notes: 'Встретились за кулисами на премьере. Пишет только в соцсетях.',
        design: CardDesign(
          icon: CardSymbol.emojiStar,
          color: '#FFCFB7',
          pattern: CardPattern.sunset,
          finish: CardFinish.holographic,
        ),
      ),
      daysAgo: 93,
    ),
  ]);
}
