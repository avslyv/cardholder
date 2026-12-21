import '../../data/cardholder_api.dart';

String normalizedName(String value) => value
    .trim()
    .toLowerCase()
    .replaceAll('ё', 'е')
    .replaceAll(RegExp(r'\s+'), ' ');

List<ContactCard> colleaguesOf(ContactCard card, List<ContactCard> cards) {
  final company = normalizedName(card.fields.company);
  if (company.isEmpty) return const [];
  return [
    for (final other in cards)
      if (other.id != card.id &&
          !other.fields.isCompany &&
          normalizedName(other.fields.company) == company)
        other,
  ];
}

/// Calendar arithmetic uses the local calendar date, independent of DST.
class UpcomingBirthday {
  UpcomingBirthday(this.date, this.days);
  final DateTime date;
  final int days;

  static UpcomingBirthday? next(String value, DateTime now) {
    final birth = Birthday.parse(value);
    if (birth == null) return null;
    final today = DateTime.utc(now.year, now.month, now.day);
    DateTime inYear(int year) {
      final day = DateTime.utc(year, birth.month, birth.day);
      // Celebrate February 29 on the last day of February in shorter years.
      return day.month == birth.month ? day : DateTime.utc(year, 2, 28);
    }

    var next = inYear(now.year);
    if (next.isBefore(today)) next = inYear(now.year + 1);
    return UpcomingBirthday(next, next.difference(today).inDays);
  }

  String get label {
    const months = [
      'января',
      'февраля',
      'марта',
      'апреля',
      'мая',
      'июня',
      'июля',
      'августа',
      'сентября',
      'октября',
      'ноября',
      'декабря',
    ];
    final unit = switch (days % 100) {
      >= 11 && <= 14 => 'дней',
      _ when days % 10 == 1 => 'день',
      _ when days % 10 >= 2 && days % 10 <= 4 => 'дня',
      _ => 'дней',
    };
    final when = switch (days) {
      0 => 'Сегодня',
      1 => 'Завтра',
      _ => 'Через $days $unit',
    };
    return '$when · ${date.day} ${months[date.month - 1]}';
  }
}

enum SmartStack {
  birthdays('Ближайшие дни рождения', 'Дни рождения'),
  recent('Недавно просмотренные', 'Недавние');

  const SmartStack(this.title, this.shortTitle);
  final String title;
  final String shortTitle;

  static SmartStack? find(String? id) => values.asNameMap()[id];
  CardStack stack(Iterable<String> ids) =>
      CardStack(id: name, name: title, cardIds: ids.toSet());
}

class SmartStacks {
  SmartStacks(this._cards, List<String> recent, this._today) {
    final cards = _cards;
    final today = _today;
    _byId = {for (final card in cards) card.id: card};
    for (final card in cards) {
      if (UpcomingBirthday.next(card.fields.birthday, today)
          case final birthday?) {
        birthdays[card.id] = birthday;
      }
    }
    final ordered = birthdays.keys.toList()
      ..sort((a, b) {
        final result = birthdays[a]!.days.compareTo(birthdays[b]!.days);
        if (result != 0) return result;
        return normalizedName(_byId[a]!.fields.displayName)
            .compareTo(normalizedName(_byId[b]!.fields.displayName));
      });
    _birthdayStack = SmartStack.birthdays.stack(ordered);
    _setRecent(recent);
  }

  final List<ContactCard> _cards;
  final DateTime _today;
  late final Map<String, ContactCard> _byId;
  late final CardStack _birthdayStack;
  final birthdays = <String, UpcomingBirthday>{};
  late List<CardStack> stacks;

  void _setRecent(List<String> recent) {
    stacks = [
      _birthdayStack,
      SmartStack.recent.stack(recent.where(_byId.containsKey)),
    ];
  }

  SmartStacks updated(
    List<ContactCard> cards,
    List<String> recent,
    DateTime now,
  ) {
    if (_cards != cards ||
        _today.day != now.day ||
        _today.month != now.month ||
        _today.year != now.year) {
      return SmartStacks(cards, recent, now);
    }
    _setRecent(recent);
    return this;
  }

  List<ContactCard> cardsFor(CardStack stack) => [
    for (final id in stack.cardIds) ?_byId[id],
  ];

  CardStack? find(String? id) => stacks.where((s) => s.id == id).firstOrNull;
}
