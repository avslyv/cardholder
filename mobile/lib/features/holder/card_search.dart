import 'package:material_ui/material_ui.dart';

import '../../data/cardholder_api.dart';
import '../../data/contact_links.dart';
import '../../ui/shared.dart';
import '../../ui/theme.dart';
import 'card_list.dart';
import 'card_list_options.dart';
import 'contact_services.dart';

class CardSearch extends StatefulWidget {
  const CardSearch({
    super.key,
    required this.cards,
    required this.options,
    required this.onOptionsChanged,
    required this.onOpen,
    required this.onClose,
    required this.onSearchAll,
    this.stack,
    this.starred = const {},
    this.error,
  });

  final List<ContactCard> cards;
  final CardListOptions options;
  final ValueChanged<CardListOptions> onOptionsChanged;
  final ValueChanged<ContactCard> onOpen;
  final VoidCallback onClose;
  final VoidCallback onSearchAll;
  final CardStack? stack;
  final Set<String> starred;
  final String? error;

  @override
  State<CardSearch> createState() => _CardSearchState();
}

class _CardSearchState extends State<CardSearch> {
  final _query = FieldController();
  final _scroll = ScrollController();
  String _text = '';

  @override
  void dispose() {
    _query.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _update(String text) {
    if (_scroll.hasClients) _scroll.jumpTo(0);
    setState(() => _text = text);
  }

  void _searchAll() {
    if (_scroll.hasClients) _scroll.jumpTo(0);
    widget.onSearchAll();
  }

  @override
  Widget build(BuildContext context) {
    final query = _text.trim();
    final search = _CardQuery(query);
    final results = query.isEmpty
        ? widget.cards
        : widget.cards.where(search.matches).toList();
    final gutter = Kit.gutter(MediaQuery.sizeOf(context).width);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) widget.onClose();
      },
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: CustomScrollView(
            controller: _scroll,
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            slivers: [
              PinnedHeaderSliver(
                child: Container(
                  color: Kit.mist,
                  padding: EdgeInsets.fromLTRB(gutter, 14, gutter, 14),
                  child: TextField(
                    key: const Key('card-search'),
                    controller: _query,
                    focusNode: _query.focus,
                    autofocus: true,
                    autocorrect: false,
                    textInputAction: TextInputAction.search,
                    onChanged: _update,
                    decoration: InputDecoration(
                      fillColor: Kit.white,
                      prefixIcon: const Icon(Icons.search_rounded),
                      hintText: MediaQuery.textScalerOf(context).scale(16) > 22
                          ? 'Поиск'
                          : 'Поиск по визиткам',
                      hintStyle: Kit.body.copyWith(color: Kit.secondary),
                      suffixIcon: _text.isEmpty
                          ? null
                          : IconButton(
                              tooltip: 'Очистить поиск',
                              icon: const Icon(Icons.cancel_rounded, size: 20),
                              onPressed: () {
                                _query.clear();
                                _query.focus.requestFocus();
                                _update('');
                              },
                            ),
                    ),
                  ),
                ),
              ),
              if (widget.stack case final stack?)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(gutter + 4, 0, gutter, 8),
                    child: Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      children: [
                        Text(
                          'В стопке «${stack.name}»',
                          style: Kit.small.copyWith(color: Kit.secondary),
                        ),
                        TextButton(
                          onPressed: _searchAll,
                          style: TextButton.styleFrom(
                            textStyle: Kit.small.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          child: const Text('Искать во всех визитках'),
                        ),
                      ],
                    ),
                  ),
                )
              else if (query.isEmpty)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(gutter + 4, 0, gutter + 4, 16),
                    child: Text(
                      'Поиск по всем полям, включая заметки.',
                      style: Kit.small.copyWith(color: Kit.secondary),
                    ),
                  ),
                ),
              if (widget.error case final message?)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(gutter, 0, gutter, 12),
                    child: ErrorNotice(message),
                  ),
                ),
              SliverPadding(
                padding: EdgeInsets.fromLTRB(gutter, 0, gutter, 24),
                sliver: CardList(
                  cards: results,
                  inStack: widget.stack != null,
                  starred: widget.starred,
                  options: widget.options,
                  onOptionsChanged: widget.onOptionsChanged,
                  searching: query.isNotEmpty,
                  subtitle: search.subtitle,
                  highlight: query.isEmpty ? null : search.highlight,
                  onOpen: (card) {
                    _query.focus.unfocus();
                    widget.onOpen(card);
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CardQuery {
  _CardQuery(String text)
    : _words = _normalize(text).split(RegExp(r'\s+')),
      _number = _phoneFormat.hasMatch(text) ? _digits(text) : '';

  final List<String> _words;
  final String _number;
  static final _phoneFormat = RegExp(r'^[+()\d\s.-]+$');

  static String _normalize(String text) =>
      text.toLowerCase().replaceAll('ё', 'е');
  static String _digits(String text) => text.replaceAll(RegExp(r'\D'), '');

  bool _phoneMatch(ContactCard card) =>
      _number.isNotEmpty && _digits(card.fields.phone).contains(_number);

  // Match literals only and render the original spelling, including ё.
  TextSpan? highlight(String value) {
    final normalized = _normalize(value);
    if (normalized.length != value.length) return null;
    final spans = <TextSpan>[];
    var cursor = 0;
    const emphasis = TextStyle(
      color: Kit.accent,
      fontWeight: FontWeight.w600,
      backgroundColor: Kit.accentSoft,
    );
    void mark(int start, int end) {
      if (start > cursor) {
        spans.add(TextSpan(text: value.substring(cursor, start)));
      }
      spans.add(TextSpan(text: value.substring(start, end), style: emphasis));
      cursor = end;
    }

    if (_number.isNotEmpty && _phoneFormat.hasMatch(value)) {
      final start = _digits(value).indexOf(_number);
      if (start < 0) return null;
      final digits = RegExp(r'\d').allMatches(value).toList();
      mark(digits[start].start, digits[start + _number.length - 1].end);
    } else {
      for (final match in _pattern.allMatches(normalized)) {
        mark(match.start, match.end);
      }
    }
    if (spans.isEmpty) return null;
    if (cursor < value.length) {
      spans.add(TextSpan(text: value.substring(cursor)));
    }
    return TextSpan(children: spans);
  }

  late final _pattern = RegExp(
    (_words.toSet().toList()..sort((a, b) => b.length.compareTo(a.length)))
        .map(RegExp.escape)
        .join('|'),
  );

  bool matches(ContactCard card) {
    if (_phoneMatch(card)) return true;
    final f = card.fields;
    final contacts = f.contactLinks.entries
        .map((link) => link.key.describe(link.value, marked: false))
        .join(' ');
    final all = _normalize(
      '${f.fullName} ${f.company} ${f.position} ${f.email} ${f.phone} '
      '${f.url} ${f.address} ${f.birthday} ${Birthday.display(f.birthday)} '
      '$contacts ${f.notes}',
    );
    return _words.every(all.contains);
  }

  CardSubtitle subtitle(ContactCard card) {
    final f = card.fields;
    if (_phoneMatch(card)) return (f.phone, null);
    // Explain hits outside the name and organization shown in the list.
    final shown = _normalize('${f.displayName} ${card.organizationLine}');
    final terms = _words.where((word) => !shown.contains(word)).toList();
    if (terms.isEmpty) return (card.organizationLine, null);
    for (final (label, value, service) in [
      ('', f.email, null),
      ('', f.phone, null),
      ('', f.url, null),
      ('Адрес', f.address, null),
      for (final link in f.contactLinks.entries)
        ('', link.key.describe(link.value), link.key),
      ('Должность', f.position, null),
      ('Заметки', f.notes, null),
    ]) {
      final normalized = _normalize(value);
      for (final term in terms) {
        final index = normalized.indexOf(term);
        if (index == -1) continue;
        final excerpt = _excerpt(value, index);
        final text = label.isEmpty ? excerpt : '$label · $excerpt';
        final marked =
            service != null && service.meta && text.startsWith(service.label);
        return (text, marked ? const MetaFootnote() : null);
      }
    }
    final date = Birthday.display(f.birthday);
    if (terms.any((term) => f.birthday.contains(term) || date.contains(term))) {
      return ('День рождения · $date', null);
    }
    return (card.organizationLine, null);
  }

  String _excerpt(String value, int match) {
    // Keep unrelated lines of a private note out of the results.
    final line = value.lastIndexOf('\n', match) + 1;
    final start = match - line > 24
        ? line +
              value.substring(line, match).characters.skipLast(12).string.length
        : line;
    final end = value.indexOf('\n', match);
    final text = value.substring(start, end == -1 ? null : end).trim();
    final clipped = text.characters.take(60).toString();
    return '${start > line ? '…' : ''}$clipped${clipped.length < text.length ? '…' : ''}';
  }
}
