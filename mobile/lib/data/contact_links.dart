import 'cardholder_api.dart';

/// IDs are stable within each column. Never persist an enum index.
enum ContactService {
  instagram(
    ContactGroup.social,
    1,
    'Instagram',
    'instagram.com/username',
    meta: true,
  ),
  x(ContactGroup.social, 2, 'X', 'x.com/username'),
  linkedin(ContactGroup.social, 3, 'LinkedIn', 'linkedin.com/in/username'),
  facebook(
    ContactGroup.social,
    4,
    'Facebook',
    'facebook.com/username',
    meta: true,
  ),
  vk(ContactGroup.social, 5, 'ВКонтакте', 'vk.com/username'),
  socialProfile(
    ContactGroup.social,
    0,
    'Профиль в соцсети',
    'Ссылка или имя профиля',
  ),
  telegram(ContactGroup.messenger, 1, 'Telegram', 't.me/username'),
  whatsapp(
    ContactGroup.messenger,
    2,
    'WhatsApp',
    'wa.me/79991234567',
    meta: true,
  ),
  signal(ContactGroup.messenger, 3, 'Signal', 'Ссылка или номер телефона'),
  wechat(ContactGroup.messenger, 4, 'WeChat', 'Ссылка из QR-кода WeChat'),
  messenger(ContactGroup.messenger, 0, 'Мессенджер', 'Ссылка, имя или номер');

  const ContactService(
    this.group,
    this.id,
    this.title,
    this.hint, {
    this.meta = false,
  });

  final ContactGroup group;
  final int id;
  final String title;
  final String hint;
  final bool meta;

  String get label => meta ? '$title*' : title;
  String describe(String value, {bool marked = true}) =>
      id == 0 ? value : '${marked ? label : title} $value';
  String get pickerLabel => switch (this) {
    socialProfile => 'Другая соцсеть',
    messenger => 'Другой мессенджер',
    _ => label,
  };
}

enum ContactGroup {
  social('social_profile', 'Соцсети'),
  messenger('messenger', 'Мессенджеры');

  const ContactGroup(this.key, this.title);
  final String key;
  final String title;

  Iterable<ContactService> get services =>
      ContactService.values.where((service) => service.group == this);
  ContactService get other =>
      this == social ? ContactService.socialProfile : ContactService.messenger;

  // Separate pairs with commas. Only commas and backslashes need escaping,
  // so schemes, ports and existing percent escapes in URLs stay readable.
  static final _pair = RegExp(r'(\d+):((?:[^,\\]|\\[,\\])+)(?:, *(?=\d+:)|$)');
  static final _escaped = RegExp(r'\\([,\\])');

  Map<ContactService, String> decode(String raw) {
    if (raw.isEmpty) return {};
    final result = <ContactService, String>{};
    var offset = 0;
    while (offset < raw.length) {
      final match = _pair.matchAsPrefix(raw, offset);
      if (match == null) return {other: raw};
      final service = services.where((s) => '${s.id}' == match[1]).firstOrNull;
      final value = match[2]!.replaceAllMapped(_escaped, (m) => m[1]!).trim();
      // Keep old free text and unknown formats intact, including on edit.
      if (service == null || result.containsKey(service) || value.isEmpty) {
        return {other: raw};
      }
      result[service] = value;
      offset = match.end;
    }
    return result;
  }

  String encode(Map<ContactService, String> links) {
    final parts = <String>[];
    for (final service in services) {
      final value = links[service]?.trim() ?? '';
      if (value.isEmpty) continue;
      final escaped = value.replaceAll(r'\', r'\\').replaceAll(',', r'\,');
      parts.add('${service.id}:$escaped');
    }
    // A standalone free-form field keeps its original representation, unless
    // it could itself be mistaken for a sequence of service IDs.
    final legacy = links[other]?.trim();
    if (parts.length == 1 &&
        legacy != null &&
        legacy.isNotEmpty &&
        decode(legacy)[other] == legacy) {
      return legacy;
    }
    return parts.join(',');
  }

  String? validate(String encoded) {
    if (encoded.runes.length > 512) {
      return 'В разделе «$title» превышен лимит в 512 символов. Сократите ссылки.';
    }
    return InputRules.text(encoded, 512);
  }
}

extension ContactLinks on CardFields {
  Map<ContactService, String> get contactLinks => {
    ...ContactGroup.social.decode(socialProfile),
    ...ContactGroup.messenger.decode(messenger),
  };
}
