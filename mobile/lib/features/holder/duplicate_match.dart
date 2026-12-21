import '../../data/cardholder_api.dart';
import '../../data/contact_links.dart';
import 'card_palette.dart';
import 'smart_stacks.dart';

class DuplicatePair {
  DuplicatePair(this.first, this.second, this.reasons);
  final ContactCard first;
  final ContactCard second;
  final List<String> reasons;
}

String _phone(String raw) {
  final digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
  if (digits.length == 11 && digits.startsWith('8')) {
    return '7${digits.substring(1)}';
  }
  return digits;
}

/// Index one field at a time. Sharing a switchboard is a reason to compare,
/// never a reason to delete a contact automatically.
Iterable<DuplicatePair> findDuplicates(List<ContactCard> cards) sync* {
  final index = <(CardKind, String, String), List<ContactCard>>{};
  for (final card in cards) {
    final f = card.fields;
    final name = normalizedName(f.displayName);
    final keys = {
      if (f.isCompany)
        'название': name
      else
        'имя': (name.split(' ')..sort()).join(' '),
      'почта': f.email.trim().toLowerCase(),
      'телефон': _phone(f.phone),
    };
    final matches = <ContactCard, List<String>>{};
    for (final entry in keys.entries) {
      if (entry.value.isEmpty) continue;
      final group = index.putIfAbsent((
        f.kind,
        entry.key,
        entry.value,
      ), () => []);
      for (final previous in group) {
        (matches[previous] ??= []).add(entry.key);
      }
      group.add(card);
    }
    for (final entry in matches.entries) {
      yield DuplicatePair(entry.key, card, entry.value);
    }
  }
}

class MergeSelection {
  MergeSelection(this.pair) {
    final a = _values(pair.first.fields);
    final b = _values(pair.second.fields);
    for (final key in fieldLabels.keys) {
      final values = <String>{a[key] as String? ?? '', b[key] as String? ?? ''}
        ..remove('');
      if (values.isEmpty) continue;
      final both = values.join('\n');
      if (key == 'notes' &&
          values.length == 2 &&
          InputRules.notes(both) == null) {
        values.add(both);
        selected[key] = both;
      } else {
        selected[key] = values.first;
      }
      choices[key] = values.toList();
    }
  }
  static const labels = {
    'full_name': 'Имя и фамилия',
    'company': 'Компания',
    'position': 'Должность',
    'phone': 'Телефон',
    'email': 'Почта',
    'url': 'Сайт',
    'address': 'Адрес',
    'birthday': 'День рождения',
    'social_profile': 'Профиль в соцсети',
    'messenger': 'Мессенджер',
    'notes': 'Заметки',
  };

  // Choose each service independently so disjoint profiles survive a merge.
  static final fieldLabels = {
    ...labels,
    for (final service in ContactService.values)
      if (service.id != 0) service.name: service.label,
  };

  static String _key(ContactService service) =>
      service.id == 0 ? service.group.key : service.name;

  static Map<String, Object> _values(CardFields fields) => {
    ...fields.toJson(),
    for (final group in ContactGroup.values) group.key: '',
    for (final entry in fields.contactLinks.entries)
      _key(entry.key): entry.value,
  };

  final DuplicatePair pair;
  final choices = <String, List<String>>{};
  final selected = <String, String>{};
  late ContactCard style = pair.first;
  late ContactCard keep =
      pair.first.photoVersion == null && pair.second.photoVersion != null
      ? pair.second
      : pair.first;
  ContactCard get remove => keep == pair.first ? pair.second : pair.first;
  String get requiredKey =>
      pair.first.fields.isCompany ? 'company' : 'full_name';

  CardFields get result {
    var design = style.fields.design;
    // Uncustomized cards take their color from the ID. Keep the chosen
    // appearance even if the other card's ID survives for its photo.
    if (style != keep && design.color.isEmpty) {
      design = design.copyWith(color: CardPalette.colorOf(style));
    }
    final links = {
      for (final service in ContactService.values)
        service: ?selected[_key(service)],
    };
    return CardFields.fromJson({
      ...CardFields(kind: pair.first.fields.kind).toJson(),
      ...selected,
      for (final group in ContactGroup.values) group.key: group.encode(links),
    }).withDesign(design);
  }
}
