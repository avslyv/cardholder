import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

class Session {
  const Session({required this.token, required this.email});

  factory Session.fromJson(Map<String, dynamic> json) =>
      Session(token: json['token'] as String, email: json['email'] as String);

  final String token;
  final String email;

  Map<String, String> toJson() => {'token': token, 'email': email};
}

enum CardSymbol {
  badge,
  smile,
  happy,
  heart,
  star,
  work,
  camera,
  palette,
  code,
  music,
  rocket,
  bolt,
  diamond,
  fire,
  trophy,
  sun,
  moon,
  flower,
  leaf,
  paw,
  school,
  book,
  science,
  medicine,
  scales,
  laptop,
  brush,
  mic,
  headphones,
  gamepad,
  home,
  car,
  plane,
  globe,
  pin,
  coffee,
  restaurant,
  fitness,
  football,
  bike,
  emojiSmile,
  emojiLaugh,
  emojiLove,
  emojiCool,
  emojiParty,
  emojiHeart,
  emojiStar,
  emojiFire,
  emojiSparkles,
  emojiRocket,
  emojiWave,
  emojiLike,
  emojiClap,
  emojiHandshake,
  emojiMuscle,
  emojiCat,
  emojiDog,
  emojiFox,
  emojiPanda,
  emojiUnicorn,
  emojiSun,
  emojiRainbow,
  emojiClover,
  emojiBlossom,
  emojiSunflower,
  emojiBriefcase,
  emojiLaptop,
  emojiBulb,
  emojiTarget,
  emojiCrown,
  emojiArt,
  emojiCamera,
  emojiGuitar,
  emojiGame,
  emojiBall,
  emojiCoffee,
  emojiPizza,
  emojiCake,
  emojiDiamond,
  emojiGlobe,
}

enum CardPattern {
  waves,
  rings,
  stripes,
  dots,
  none,
  sparkles,
  honeycomb,
  flowers,
  mountains,
  orbits,
  diamonds,
  zigzag,
  checkers,
  arches,
  rays,
  leaves,
  confetti,
  equalizer,
  skyline,
  sunset,
  cubes,
  weave,
  pinwheels,
  maze,
  circuit,
  hearts,
  paws,
  notes,
  clouds,
  ripples,
  forest,
  sailboat,
  balloon,
  compass,
  planet,
}

enum CardFinish { plain, matte, holographic, embossed, glass, metal }

class CardDesign {
  static final _icons = CardSymbol.values.asNameMap();
  static final _patterns = CardPattern.values.asNameMap();
  static final _finishes = CardFinish.values.asNameMap();

  const CardDesign({
    this.icon = CardSymbol.badge,
    this.color = '',
    this.pattern = CardPattern.waves,
    this.finish = CardFinish.plain,
    this.showContacts = false,
  });

  factory CardDesign.fromJson(Map<String, dynamic> json) => CardDesign(
    icon: _icons[json['icon']] ?? CardSymbol.badge,
    color: json['color'] as String? ?? '',
    pattern: _patterns[json['pattern']] ?? CardPattern.waves,
    finish: _finishes[json['finish']] ?? CardFinish.plain,
    showContacts: json['show_contacts'] as bool? ?? false,
  );

  final CardSymbol icon;
  // Empty selects the original palette based on the card ID.
  final String color;
  final CardPattern pattern;
  final CardFinish finish;
  final bool showContacts;

  CardDesign copyWith({
    CardSymbol? icon,
    String? color,
    CardPattern? pattern,
    CardFinish? finish,
    bool? showContacts,
  }) => CardDesign(
    icon: icon ?? this.icon,
    color: color ?? this.color,
    pattern: pattern ?? this.pattern,
    finish: finish ?? this.finish,
    showContacts: showContacts ?? this.showContacts,
  );

  Map<String, Object> toJson() => {
    if (icon != CardSymbol.badge) 'icon': icon.name,
    if (color.isNotEmpty) 'color': color,
    if (pattern != CardPattern.waves) 'pattern': pattern.name,
    if (finish != CardFinish.plain) 'finish': finish.name,
    if (showContacts) 'show_contacts': true,
  };
}

enum CardKind { person, company }

/// One random UUID per editor draft or VCF row, independent of contact data.
String newCardId() {
  final random = Random.secure();
  final bytes = List.generate(16, (_) => random.nextInt(256));
  bytes[6] = 0x40 | (bytes[6] & 15);
  bytes[8] = 0x80 | (bytes[8] & 63);
  return [
    for (var i = 0; i < bytes.length; i++) ...[
      if (const {4, 6, 8, 10}.contains(i)) '-',
      bytes[i].toRadixString(16).padLeft(2, '0'),
    ],
  ].join();
}

class CardFields {
  const CardFields({
    this.draftId,
    this.kind = CardKind.person,
    this.fullName = '',
    this.company = '',
    this.position = '',
    this.phone = '',
    this.email = '',
    this.url = '',
    this.address = '',
    this.birthday = '',
    this.socialProfile = '',
    this.messenger = '',
    this.notes = '',
    this.design = const CardDesign(),
  });

  factory CardFields.fromJson(Map<String, dynamic> json) => CardFields(
    kind: switch (json['kind']) {
      null || 'person' => CardKind.person,
      'company' => CardKind.company,
      _ => throw const FormatException('Unknown card kind'),
    },
    fullName: json['full_name'] as String,
    company: json['company'] as String,
    position: json['position'] as String,
    phone: json['phone'] as String,
    email: json['email'] as String,
    url: json['url'] as String? ?? '',
    address: json['address'] as String? ?? '',
    birthday: json['birthday'] as String? ?? '',
    socialProfile: json['social_profile'] as String? ?? '',
    messenger: json['messenger'] as String? ?? '',
    notes: json['notes'] as String? ?? '',
    design: CardDesign.fromJson(json),
  );

  // Sent as id only on creation. A draft (including a VCF row) keeps its
  // ID across retries. Updates, QR codes and exports never include it.
  final String? draftId;
  final CardKind kind;
  bool get isCompany => kind == CardKind.company;
  String get displayName => isCompany ? company : fullName;

  final String fullName;
  final String company;
  final String position;
  final String phone;
  final String email;
  final String url;
  final String address;
  final String birthday;
  final String socialProfile;
  final String messenger;
  final String notes;
  final CardDesign design;

  CardFields withDesign(CardDesign design, {String? draftId}) => CardFields(
    draftId: draftId ?? this.draftId,
    kind: kind,
    fullName: fullName,
    company: company,
    position: position,
    phone: phone,
    email: email,
    url: url,
    address: address,
    birthday: birthday,
    socialProfile: socialProfile,
    messenger: messenger,
    notes: notes,
    design: design,
  );

  Map<String, Object> toJson() => {
    'kind': kind.name,
    'full_name': fullName.trim(),
    'company': company.trim(),
    'position': position.trim(),
    'phone': phone.trim(),
    'email': email.trim(),
    if (url.trim().isNotEmpty) 'url': url.trim(),
    if (address.trim().isNotEmpty) 'address': address.trim(),
    if (birthday.trim().isNotEmpty) 'birthday': birthday.trim(),
    if (socialProfile.trim().isNotEmpty) 'social_profile': socialProfile.trim(),
    if (messenger.trim().isNotEmpty) 'messenger': messenger.trim(),
    if (notes.trim().isNotEmpty) 'notes': normalizeNotes(notes),
    ...design.toJson(),
  };

  static String normalizeNotes(String text) =>
      text.trim().replaceAll(RegExp(r'\r\n?'), '\n');
}

/// A date without a time zone. Leave invalid imports visible for correction.
abstract final class Birthday {
  static final _iso = RegExp(r'^\d{4}-\d{2}-\d{2}$');
  static final _local = RegExp(r'^\d{2}\.\d{2}\.\d{4}$');

  static String display(String value) =>
      _iso.hasMatch(value) ? value.split('-').reversed.join('.') : value;

  static String fromInput(String input) {
    final value = input.trim();
    return _local.hasMatch(value) ? value.split('.').reversed.join('-') : value;
  }

  static String iso(DateTime date) => date.toIso8601String().split('T').first;

  static DateTime? parse(String value) {
    if (!_iso.hasMatch(value)) return null;
    final date = DateTime.tryParse(value);
    // DateTime.tryParse rolls February 30 into March.
    if (date == null || date.year < 1 || iso(date) != value) return null;
    return date;
  }
}

class ContactCard {
  const ContactCard({
    required this.id,
    required this.fields,
    this.photoVersion,
    this.createdAt,
    this.updatedAt,
  });

  factory ContactCard.fromJson(Map<String, dynamic> json) => ContactCard(
    id: json['id'] as String,
    fields: CardFields.fromJson(json),
    photoVersion: json['photo_version'] as String?,
    createdAt: DateTime.tryParse(json['created_at'] as String? ?? ''),
    updatedAt: DateTime.tryParse(json['updated_at'] as String? ?? ''),
  );

  final String id;
  final CardFields fields;
  final String? photoVersion;
  // Earlier API versions did not return timestamps.
  final DateTime? createdAt;
  final DateTime? updatedAt;

  Map<String, Object> toJson() => {
    'id': id,
    'photo_version': ?photoVersion,
    ...fields.toJson(),
    if (createdAt != null) 'created_at': createdAt!.toUtc().toIso8601String(),
    if (updatedAt != null) 'updated_at': updatedAt!.toUtc().toIso8601String(),
  };

  String get organizationLine => [
    if (fields.isCompany) ...[
      'Компания',
      fields.fullName,
    ] else ...[
      fields.position,
      fields.company,
    ],
  ].where((value) => value.isNotEmpty).join(' · ');
}

class CardStack {
  const CardStack({
    required this.id,
    required this.name,
    this.isFavorites = false,
    this.cardIds = const {},
  });

  factory CardStack.fromJson(Map<String, dynamic> json) => CardStack(
    id: json['id'] as String,
    name: json['name'] as String,
    isFavorites: json['is_favorites'] as bool,
    cardIds: Set.unmodifiable((json['card_ids'] as List).cast<String>()),
  );

  final String id;
  final String name;
  final bool isFavorites;
  final Set<String> cardIds;

  CardStack afterMerge(String keep, String remove) => cardIds.contains(remove)
      ? withCard(remove, false).withCard(keep, true)
      : this;

  CardStack renamed(String next) =>
      CardStack(id: id, name: next, isFavorites: isFavorites, cardIds: cardIds);

  CardStack withCard(String cardId, bool present) {
    if (cardIds.contains(cardId) == present) return this;
    final next = {...cardIds};
    present ? next.add(cardId) : next.remove(cardId);
    return CardStack(
      id: id,
      name: name,
      isFavorites: isFavorites,
      cardIds: Set.unmodifiable(next),
    );
  }

  Map<String, Object> toJson() => {
    'id': id,
    'name': name,
    'is_favorites': isFavorites,
    'card_ids': cardIds.toList(),
  };
}

/// The profile card travels with the collection but is never a contact in it.
typedef CardCollection = ({List<ContactCard> cards, ContactCard? personal});

abstract class CardholderApi {
  Future<Session> register(String email, String password);
  Future<Session> login(String email, String password);
  Future<bool> hasRecoveryCode(Session session);
  Future<String> issueRecoveryCode(
    Session session,
    String password, {
    bool replace = false,
  });
  Future<void> changePassword(
    Session session,
    String password,
    String newPassword,
  );
  Future<String> resetPassword(String email, String code, String password);
  Future<void> logout(Session session);

  Future<List<CardStack>> listStacks(Session session);
  Future<CardStack> createStack(Session session, String name, {String? cardId});
  Future<void> renameStack(Session session, String id, String name);
  Future<void> deleteStack(Session session, String id);
  Future<void> setMembership(
    Session session,
    String stackId,
    String cardId, {
    required bool present,
  });

  Future<CardCollection> loadCards(Session session);
  Future<List<ContactCard>> listCards(Session session) async =>
      (await loadCards(session)).cards;
  Future<ContactCard> createCard(
    Session session,
    CardFields fields, {
    bool personal = false,
  });
  Future<ContactCard> replaceCard(
    Session session,
    String id,
    CardFields fields, {
    DateTime? expectedUpdatedAt,
  });
  Future<ContactCard> mergeCards(
    Session session,
    ContactCard keep,
    ContactCard duplicate,
    CardFields fields,
  );
  Future<void> deleteCard(Session session, String id);
  Future<Uint8List> getPhoto(Session session, String id);

  /// Use the photo version seen by the editor, even after a background refresh.
  Future<ContactCard> setPhoto(
    Session session,
    ContactCard original,
    Uint8List? jpeg,
  );
}

class ApiFailure implements Exception {
  const ApiFailure(this.message, {this.status});

  static const photoChanged = ApiFailure(
    'Фото изменилось. Обновите список и откройте визитку заново.',
    status: 409,
  );

  final String message;
  final int? status;

  bool get sessionExpired => status == 401;

  bool get creationUnconfirmed =>
      status == null || const {500, 502, 503, 504}.contains(status);
}

abstract final class InputRules {
  static final cardId = RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
    caseSensitive: false,
  );
  static final _email = RegExp(
    r'^[^\s@.<>(),:;"\\\[\]]+(?:\.[^\s@.<>(),:;"\\\[\]]+)*@'
    r'[\p{L}\p{Nd}](?:[\p{L}\p{Nd}-]*[\p{L}\p{Nd}])?'
    r'(?:\.[\p{L}\p{Nd}](?:[\p{L}\p{Nd}-]*[\p{L}\p{Nd}])?)+$',
    unicode: true,
  );
  static final _controls = RegExp(r'[\x00-\x1F\x7F-\x9F]');

  static String? email(String? value, {bool required = true}) {
    final input = (value ?? '').trim();
    if (input.isEmpty) return required ? 'Введите электронную почту' : null;
    if (utf8.encode(input).length > 254 ||
        _controls.hasMatch(input) ||
        !_email.hasMatch(input)) {
      return 'Проверьте адрес электронной почты';
    }
    return null;
  }

  static String? stackName(String? value) {
    final input = (value ?? '').trim().toLowerCase();
    if (input == 'избранное' ||
        input == 'все визитки' ||
        input == 'ближайшие дни рождения' ||
        input == 'недавно просмотренные') {
      return 'Стопка с таким названием уже есть.';
    }
    return text(input, 60, emptyMessage: 'Введите название стопки');
  }

  static String? name(String? value, CardKind kind) => text(
    value,
    120,
    emptyMessage: kind == CardKind.person ? 'Введите имя' : null,
  );

  static String? company(String? value, CardKind kind) => text(
    value,
    120,
    emptyMessage: kind == CardKind.company ? 'Введите название компании' : null,
  );

  static String? card(CardFields fields) =>
      name(fields.fullName, fields.kind) ??
      company(fields.company, fields.kind) ??
      text(fields.position, 120) ??
      text(fields.phone, 32) ??
      email(fields.email, required: false) ??
      url(fields.url) ??
      text(fields.address, 512) ??
      birthday(fields.birthday) ??
      text(fields.socialProfile, 512) ??
      text(fields.messenger, 512) ??
      notes(fields.notes);

  // Inspect the original authority before Uri normalizes it. Keep in sync
  // with cardAuthority in the Go service and CardInput.url in OpenAPI.
  static final _webAuthority = RegExp(
    r'^https?://(?:[^\s/?#@%\\:\[\]{}|^\x60"<>]+|\[[0-9A-Fa-f:.]+\])(?::([0-9]*))?(?=[/?#]|$)',
    caseSensitive: false,
  );

  static String? url(String? value) {
    final input = (value ?? '').trim();
    final error = text(input, 2048);
    if (input.isEmpty || error != null) return error;
    final authority = _webAuthority.firstMatch(input);
    final port = authority?.group(1) ?? '';
    final uri = Uri.tryParse(input);
    if (authority == null ||
        (port.isNotEmpty && (int.tryParse(port) ?? 65536) > 65535) ||
        uri == null ||
        (uri.scheme != 'https' && uri.scheme != 'http') ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        input.contains(RegExp(r'[\s\\]|%(?![0-9a-fA-F]{2})'))) {
      return 'Укажите ссылку с https:// или http://';
    }
    return null;
  }

  static String? birthday(String value) {
    if (value.isEmpty) return null;
    if (Birthday.parse(value) == null) {
      return 'Введите корректную дату';
    }
    if (value.compareTo(Birthday.iso(DateTime.now().toUtc())) > 0) {
      return 'День рождения не может быть в будущем';
    }
    return null;
  }

  static String? notes(String? value) {
    final input = CardFields.normalizeNotes(value ?? '');
    return text(input.replaceAll('\n', ' '), 2000);
  }

  static String cleanCode(String value) =>
      value.trim().replaceAll(RegExp('[- ]'), '').toUpperCase();

  static String? recoveryCode(String? value) {
    final code = cleanCode(value ?? '');
    if (code.isEmpty) return 'Введите резервный код';
    if (!RegExp(r'^[A-Z2-7]{24}$').hasMatch(code)) {
      return 'В коде 24 символа. Используйте латинские буквы и цифры от 2 до 7.';
    }
    return null;
  }

  static String? password(String? value) {
    final input = value ?? '';
    final length = utf8.encode(input).length;
    if (length == 0) return 'Введите пароль';
    if (length < 8) {
      return 'Пароль слишком короткий. Введите хотя бы 8 латинских или 4 русские буквы.';
    }
    if (length > 72) {
      return 'Сократите пароль до 72 байт. Русская буква занимает два байта.';
    }
    if (input.trim().isEmpty || _controls.hasMatch(input)) {
      return 'Введите пароль без управляющих символов';
    }
    return null;
  }

  static String? text(String? value, int max, {String? emptyMessage}) {
    final input = (value ?? '').trim();
    if (input.isEmpty) return emptyMessage;
    if (_controls.hasMatch(input)) return 'Уберите управляющие символы';
    return input.runes.length > max ? 'До $max символов' : null;
  }
}
