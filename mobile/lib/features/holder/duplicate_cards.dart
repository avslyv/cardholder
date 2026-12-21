import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:material_ui/material_ui.dart';

import '../../data/cardholder_api.dart';
import '../../data/contact_links.dart';
import '../../ui/shared.dart';
import '../../ui/theme.dart';
import 'card_finish.dart';
import 'card_palette.dart';
import 'card_symbol.dart';
import 'contact_services.dart';
import 'contact_widgets.dart';
import 'duplicate_match.dart';
import 'face_pattern.dart';

typedef MergeCards = Future<void> Function(
  ContactCard,
  ContactCard,
  CardFields,
);

class DuplicateCards extends StatelessWidget {
  const DuplicateCards({super.key, required this.cards, required this.onMerge});

  final ValueListenable<List<ContactCard>> cards;
  final MergeCards onMerge;

  Future<void> _compare(BuildContext context, DuplicatePair pair) async {
    ScaffoldMessenger.of(context).clearSnackBars();
    final merged = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => _Compare(pair: pair, onMerge: onMerge),
      ),
    );
    if (merged == true && context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Визитки объединены')));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: const PageAppBar(title: Text('Поиск дубликатов')),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: Kit.pageWidth + 32),
          child: ValueListenableBuilder(
            valueListenable: cards,
            builder: (context, cards, _) {
              // A large import can have thousands of pairs. Only materialize
              // comparisons as they scroll into view.
              final pairs = findDuplicates(cards).iterator;
              if (!pairs.moveNext()) {
                return const SingleChildScrollView(
                  padding: EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.check_circle_outline_rounded,
                        color: Kit.accent,
                        size: 40,
                      ),
                      SizedBox(height: 12),
                      Text(
                        'Дубликаты не найдены',
                        style: Kit.heading,
                        textAlign: TextAlign.center,
                      ),
                      SizedBox(height: 8),
                      Text(
                        'Нет совпадений по имени, названию компании, телефону или почте.',
                        style: Kit.body,
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                );
              }
              final visible = [pairs.current];
              return ListView.builder(
                padding: const EdgeInsets.all(16),
                itemBuilder: (context, index) {
                  while (visible.length <= index) {
                    if (!pairs.moveNext()) return null;
                    visible.add(pairs.current);
                  }
                  final pair = visible[index];
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Panel(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'Совпадение • ${pair.reasons.join(', ')}',
                            style: Kit.small.copyWith(color: Kit.secondary),
                          ),
                          const SizedBox(height: 10),
                          for (final card in [pair.first, pair.second])
                            _summary(card),
                          const SizedBox(height: 8),
                          OutlinedButton(
                            onPressed: () => _compare(context, pair),
                            child: const Text('Сравнить визитки'),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ),
    ),
  );

  Widget _summary(ContactCard card) {
    final f = card.fields;
    final detail = [
      card.organizationLine,
      f.phone,
      f.email,
    ].where((s) => s.isNotEmpty).join(' · ');
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          ContactAvatar(card),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(f.displayName, style: Kit.action),
                if (detail.isNotEmpty)
                  Text(detail, style: Kit.small.copyWith(color: Kit.secondary)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Compare extends StatefulWidget {
  const _Compare({required this.pair, required this.onMerge});

  final DuplicatePair pair;
  final MergeCards onMerge;

  @override
  State<_Compare> createState() => _CompareState();
}

class _CompareState extends State<_Compare> {
  late final _draft = MergeSelection(widget.pair);
  bool _busy = false;
  String? _error;

  Future<void> _submit() async {
    if (_busy) return;
    final result = _draft.result;
    final error =
        ContactGroup.social.validate(result.socialProfile) ??
        ContactGroup.messenger.validate(result.messenger);
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    final approved = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: const Text('Объединить визитки?'),
        content: Text(
          'Останется одна визитка «${result.displayName}» во всех стопках обеих визиток. Вторая запись и невыбранные данные удалятся. Отменить это действие нельзя.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Объединить'),
          ),
        ],
      ),
    );
    if (!mounted || approved != true) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.onMerge(_draft.keep, _draft.remove, result);
      if (mounted) Navigator.pop(context, true);
    } on ApiFailure catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = error.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final pair = widget.pair;
    final hasPhoto = _draft.keep.photoVersion != null;
    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        appBar: const PageAppBar(title: Text('Сравнение визиток')),
        body: ActionPageBody(
          error: _error,
          action: FilledButton(
            onPressed: _busy ? null : _submit,
            child: _busy
                ? const ProgressGlyph(label: 'Объединяем визитки')
                : const Text('Объединить визитки'),
          ),
          child: AbsorbPointer(
            absorbing: _busy,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('Что сохранить', style: Kit.heading),
                const SizedBox(height: 6),
                Text(
                  pair.first.fields.isCompany
                      ? 'Убедитесь, что это одна компания. Проверьте контактное лицо и выберите нужные данные.'
                      : 'Убедитесь, что это один человек. У коллег может быть общий рабочий номер.',
                  style: Kit.small.copyWith(color: Kit.secondary),
                ),
                const SizedBox(height: 14),
                Panel(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final entry in _draft.choices.entries) ...[
                        if (entry.key != _draft.choices.keys.first)
                          const Divider(height: 22),
                        _label(MergeSelection.fieldLabels[entry.key]!),
                        for (final value in entry.value)
                          _choice(
                            key: ValueKey((entry.key, value)),
                            title: entry.key == 'birthday'
                                ? Birthday.display(value)
                                : value,
                            selected: _draft.selected[entry.key] == value,
                            onTap: () => setState(() {
                              _error = null;
                              if (_draft.selected[entry.key] == value &&
                                  entry.key != _draft.requiredKey) {
                                _draft.selected.remove(entry.key);
                              } else {
                                _draft.selected[entry.key] = value;
                              }
                            }),
                          ),
                      ],
                      if (ContactService.values.any(
                        (s) => s.meta && _draft.choices.containsKey(s.name),
                      ))
                        const MetaFootnote(),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Panel(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (hasPhoto) ...[
                        _label('Фото'),
                        for (final card in [pair.first, pair.second])
                          if (card.photoVersion != null &&
                              (card == pair.first ||
                                  card.photoVersion != pair.first.photoVersion))
                            _choice(
                              leading: ContactAvatar(card),
                              title: card.fields.displayName,
                              selected: _draft.keep == card,
                              onTap: () => setState(() => _draft.keep = card),
                            ),
                        const Divider(height: 22),
                      ],
                      _label('Оформление'),
                      for (final card in [pair.first, pair.second])
                        _choice(
                          leading: _designIcon(card),
                          title: card.fields.displayName,
                          subtitle: [
                            card.fields.design.pattern.label,
                            card.fields.design.finish.label,
                            card.fields.design.showContacts
                                ? 'С телефоном и почтой'
                                : 'Без телефона и почты',
                          ].join(' · '),
                          selected: _draft.style == card,
                          onTap: () => setState(() => _draft.style = card),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _designIcon(ContactCard card) {
    final palette = CardPalette.forCard(card);
    return Container(
      width: 48,
      height: 36,
      decoration: BoxDecoration(
        gradient: palette.gradient,
        borderRadius: BorderRadius.circular(8),
      ),
      clipBehavior: Clip.antiAlias,
      child: CustomPaint(
        painter: FacePattern.design(
          card.fields.design,
          palette.ink,
          sample: true,
        ),
        child: Center(child: card.fields.design.icon.glyph(palette.ink, 20)),
      ),
    );
  }

  Widget _label(String text) => Padding(
    padding: const EdgeInsets.fromLTRB(8, 4, 8, 6),
    child: Text(text, style: Kit.action),
  );

  Widget _choice({
    Key? key,
    Widget? leading,
    required String title,
    String? subtitle,
    required bool selected,
    required VoidCallback onTap,
  }) => Material(
    color: selected ? Kit.accentSoft : Kit.white,
    borderRadius: Kit.control,
    child: ListTile(
      key: key,
      selected: selected,
      selectedColor: Kit.ink,
      shape: const RoundedRectangleBorder(borderRadius: Kit.control),
      contentPadding: const EdgeInsets.symmetric(horizontal: 8),
      leading: leading,
      title: Text(title, style: Kit.body),
      subtitle: subtitle == null ? null : Text(subtitle, style: Kit.small),
      trailing: Icon(
        selected ? Icons.check_circle_rounded : Icons.circle_outlined,
        color: selected ? Kit.accent : Kit.secondary,
      ),
      onTap: onTap,
    ),
  );
}
