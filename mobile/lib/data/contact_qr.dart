import 'package:qr/qr.dart';

import 'cardholder_api.dart';
import 'contact_links.dart';
import 'vcard.dart';

enum QrField {
  phone,
  email,
  company,
  representative,
  position,
  url,
  address,
  birthday,
  instagram(ContactService.instagram),
  x(ContactService.x),
  linkedin(ContactService.linkedin),
  facebook(ContactService.facebook),
  vk(ContactService.vk),
  socialProfile(ContactService.socialProfile),
  telegram(ContactService.telegram),
  whatsapp(ContactService.whatsapp),
  signal(ContactService.signal),
  wechat(ContactService.wechat),
  messenger(ContactService.messenger),
  notes;

  const QrField([this.service]);
  final ContactService? service;

  String value(CardFields fields, Map<ContactService, String> links) =>
      switch (this) {
        phone => fields.phone,
        email => fields.email,
        company => fields.isCompany ? '' : fields.company,
        representative => fields.isCompany ? fields.fullName : '',
        position => fields.position,
        url => fields.url,
        address => fields.address,
        birthday => fields.birthday,
        notes => fields.notes,
        _ => links[service] ?? '',
      };
}

/// Only explicitly selected optional fields are encoded in the QR code.
/// A company name is mandatory, its representative's name is optional.
CardFields qrContact(CardFields source, Set<QrField> selected) {
  final links = source.contactLinks;
  String include(QrField field) =>
      selected.contains(field) ? field.value(source, links) : '';
  final shared = {for (final field in selected) ?field.service: include(field)};

  return CardFields(
    kind: source.kind,
    fullName: source.isCompany
        ? include(QrField.representative)
        : source.fullName,
    company: source.isCompany ? source.company : include(QrField.company),
    position: include(QrField.position),
    phone: include(QrField.phone),
    email: include(QrField.email),
    url: include(QrField.url),
    address: include(QrField.address),
    birthday: include(QrField.birthday),
    socialProfile: ContactGroup.social.encode(shared),
    messenger: ContactGroup.messenger.encode(shared),
    notes: include(QrField.notes),
  );
}

QrImage? contactQrImage(CardFields source, Set<QrField> selected) {
  final bytes = VCard.encode(qrContact(source, selected));
  final payload = QrPayload()
    ..addECI(QrEciValue.utf8)
    ..addTypedData(bytes);
  try {
    return QrImage(QrCode(payload: payload));
  } on InputTooLongException {
    // Let the user remove fields. Never truncate a vCard or reuse an old QR.
    return null;
  }
}
