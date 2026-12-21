import 'cardholder_api.dart';
import 'contact_links.dart';

extension ContactAddresses on CardFields {
  Uri? get emailUri {
    final value = email.trim();
    if (InputRules.email(value) != null) return null;
    // Keep characters such as ? and % in the address, outside mail headers.
    final address = value.split('@').map(Uri.encodeComponent).join('@');
    return Uri.parse('mailto:$address');
  }

  Uri? get websiteUri {
    final value = url.trim();
    if (value.isEmpty || InputRules.url(value) != null) return null;
    return Uri.parse(value);
  }
}

/// Use the same public address for app links and browser fallback. Values
/// may come from an imported vCard, so never launch arbitrary URI schemes.
Uri? contactUri(ContactService service, String raw) {
  var value = raw.trim();
  if (value.isEmpty) return null;

  // Older cards stored text such as "Telegram @vera_kim".
  if (service.id == 0) {
    for (final candidate in service.group.services) {
      if (candidate.id == 0) continue;
      final prefix = RegExp(
        '^${RegExp.escape(candidate.title)}(?:\\s*:\\s*|\\s+)',
        caseSensitive: false,
      );
      if (prefix.hasMatch(value)) {
        return contactUri(candidate, value.replaceFirst(prefix, ''));
      }
    }
  }

  // A dot alone is common in usernames, e.g. vera.photo.
  if (_webLink.hasMatch(value) || _hostAndPath.hasMatch(value)) {
    if (!_webLink.hasMatch(value)) value = 'https://$value';
    if (InputRules.url(value) != null) return null;
    final uri = Uri.parse(value);
    if (service.id == 0) return uri;
    if (!_hosts[service]!.any(
      (domain) => uri.host == domain || uri.host.endsWith('.$domain'),
    )) {
      return null;
    }
    return uri.scheme == 'https' ? uri : uri.replace(scheme: 'https');
  }

  if (service == ContactService.telegram ||
      service == ContactService.whatsapp ||
      service == ContactService.signal) {
    final digits = _internationalNumber(value);
    if (digits != null) {
      return switch (service) {
        ContactService.telegram => Uri.https('t.me', '/+$digits'),
        ContactService.whatsapp => Uri.https('wa.me', '/$digits'),
        _ => Uri.https('signal.me', '/').replace(fragment: 'p/+$digits'),
      };
    }
  }

  final handle = value.replaceFirst(RegExp(r'^@'), '');
  if (!_handle.hasMatch(handle)) return null;
  return switch (service) {
    ContactService.instagram => Uri.https('www.instagram.com', '/$handle/'),
    ContactService.x => Uri.https('x.com', '/$handle'),
    ContactService.linkedin => Uri.https('www.linkedin.com', '/in/$handle/'),
    ContactService.facebook => Uri.https('www.facebook.com', '/$handle'),
    ContactService.vk => Uri.https('vk.com', '/$handle'),
    ContactService.telegram
        when RegExp(r'^[a-zA-Z][a-zA-Z0-9_]*$').hasMatch(handle) =>
      Uri.https('t.me', '/$handle'),
    // Signal username links and WeChat QR links contain opaque tokens.
    _ => null,
  };
}

final _webLink = RegExp(r'^https?://', caseSensitive: false);
final _hostAndPath = RegExp(r'^(?:[a-zA-Z0-9-]+\.)+[a-zA-Z]{2,}/');
final _handle = RegExp(r'^[\p{L}\p{Nd}_-][\p{L}\p{Nd}_.-]*$', unicode: true);

const _hosts = {
  ContactService.instagram: ['instagram.com', 'instagr.am'],
  ContactService.x: ['x.com', 'twitter.com'],
  ContactService.linkedin: ['linkedin.com', 'lnkd.in'],
  ContactService.facebook: ['facebook.com', 'fb.com', 'fb.me', 'm.me'],
  ContactService.vk: ['vk.com', 'vk.ru', 'vk.me', 'vk.cc', 'vkontakte.ru'],
  ContactService.telegram: ['t.me', 'telegram.me', 'telegram.dog'],
  ContactService.whatsapp: ['wa.me', 'whatsapp.com'],
  ContactService.signal: ['signal.me', 'signal.group'],
  ContactService.wechat: ['weixin.qq.com', 'wechat.com', 'wechatapp.com'],
};

String? _internationalNumber(String value) {
  final number = value.replaceAll(RegExp(r'[\s().-]'), '');
  if (!RegExp(r'^\+?[1-9][0-9]{6,14}$').hasMatch(number)) return null;
  if (number.length == 11 && number.startsWith('8')) {
    return '7${number.substring(1)}';
  }
  return number.replaceFirst('+', '');
}
