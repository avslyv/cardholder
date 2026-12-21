import '../../data/cardholder_api.dart';
import 'card_palette.dart';

enum CardFilter {
  phone('Телефон'),
  email('Почта'),
  company('Компания'),
  position('Должность'),
  url('URL'),
  address('Адрес'),
  birthday('День рождения'),
  socialProfile('Профиль в соцсети'),
  messenger('Мессенджер'),
  notes('Заметки');

  const CardFilter(this.label);
  final String label;

  bool matches(CardFields fields) => switch (this) {
    phone => fields.phone.isNotEmpty,
    email => fields.email.isNotEmpty,
    company => fields.company.isNotEmpty,
    position => fields.position.isNotEmpty,
    url => fields.url.isNotEmpty,
    address => fields.address.isNotEmpty,
    birthday => fields.birthday.isNotEmpty,
    socialProfile => fields.socialProfile.isNotEmpty,
    messenger => fields.messenger.isNotEmpty,
    notes => fields.notes.isNotEmpty,
  };
}

enum CardOrder {
  wallet('Как в стопке'),
  name('По алфавиту'),
  created('По дате создания'),
  updated('По дате обновления');

  const CardOrder(this.label);
  final String label;
}

class CardListOptions {
  const CardListOptions({
    this.order = CardOrder.wallet,
    this.ascending = true,
    this.filters = const {},
    this.kind,
    this.colors = const {},
  });

  final CardOrder order;
  final bool ascending;
  final Set<CardFilter> filters;
  final CardKind? kind;
  final Set<String> colors;
  int get filterCount =>
      filters.length + colors.length + (kind == null ? 0 : 1);

  CardListOptions withKind(CardKind? value) => CardListOptions(
    order: order,
    ascending: ascending,
    filters: filters,
    kind: value,
    colors: colors,
  );

  CardListOptions toggleColor(String color) {
    final next = {...colors};
    if (!next.remove(color)) next.add(color);
    return CardListOptions(
      order: order,
      ascending: ascending,
      filters: filters,
      kind: kind,
      colors: next,
    );
  }

  CardListOptions clearFilters() =>
      CardListOptions(order: order, ascending: ascending);

  CardListOptions sortBy(CardOrder value) => CardListOptions(
    order: value,
    ascending: value == CardOrder.name,
    filters: filters,
    kind: kind,
    colors: colors,
  );

  CardListOptions reversed() => CardListOptions(
    order: order,
    ascending: !ascending,
    filters: filters,
    kind: kind,
    colors: colors,
  );

  CardListOptions withFilters(Set<CardFilter> values) => CardListOptions(
    order: order,
    ascending: ascending,
    filters: values,
    kind: kind,
    colors: colors,
  );

  List<ContactCard> apply(List<ContactCard> cards) {
    if (order == CardOrder.wallet && filterCount == 0) return cards;
    final visible = cards
        .where(
          (card) =>
              (kind == null || kind == card.fields.kind) &&
              (colors.isEmpty || colors.contains(CardPalette.colorOf(card))) &&
              filters.every((filter) => filter.matches(card.fields)),
        )
        .toList();
    if (order != CardOrder.wallet) visible.sort(_compare);
    return visible;
  }

  int _compare(ContactCard a, ContactCard b) {
    final result = switch (order) {
      CardOrder.wallet => 0,
      CardOrder.name => _name(a).compareTo(_name(b)) * (ascending ? 1 : -1),
      CardOrder.created => _compareDates(a.createdAt, b.createdAt),
      CardOrder.updated => _compareDates(a.updatedAt, b.updatedAt),
    };
    return result != 0 ? result : a.id.compareTo(b.id);
  }

  static final _letter = RegExp(r'^\p{L}', unicode: true);

  static String _name(ContactCard card) {
    final name = card.fields.displayName.trimLeft().toLowerCase().replaceAll(
      'ё',
      'е',
    );
    // Keep numbers and symbols together in the same section in either direction.
    return _letter.hasMatch(name) ? name : '#$name';
  }

  static String initial(ContactCard card) =>
      String.fromCharCode(_name(card).runes.first).toUpperCase();

  int _compareDates(DateTime? a, DateTime? b) {
    if (a == null) return b == null ? 0 : 1;
    if (b == null) return -1;
    return ascending ? a.compareTo(b) : b.compareTo(a);
  }
}
