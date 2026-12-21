import 'package:material_ui/material_ui.dart';

import '../../data/cardholder_api.dart';
import '../../data/contact_links.dart';
import '../../ui/shared.dart';
import '../../ui/theme.dart';
import 'contact_services.dart';

typedef ImportResult = ({CardFields? contact, int added});

Future<ImportResult?> pickContacts(
  BuildContext context,
  List<CardFields> contacts, {
  required bool hasDraft,
  required bool preselect,
  required Future<ContactCard> Function(CardFields) onSave,
}) async {
  final result = contacts.length == 1
      ? (contact: contacts.single, added: 0)
      : await Navigator.of(context).push<ImportResult>(
          MaterialPageRoute(
            builder: (_) => _ContactPicker(
              contacts: contacts,
              preselect: preselect,
              onSave: onSave,
            ),
          ),
        );
  if (!context.mounted || result?.contact == null || !hasDraft) return result;

  final replace = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      scrollable: true,
      title: const Text('Заменить введённые данные?'),
      content: const Text(
        'В форме останутся только данные нового контакта. Фото удалится, оформление сохранится.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Отмена'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Заменить'),
        ),
      ],
    ),
  );
  return replace == true ? result : null;
}

class _ContactPicker extends StatefulWidget {
  const _ContactPicker({
    required this.contacts,
    required this.preselect,
    required this.onSave,
  });

  final List<CardFields> contacts;
  final bool preselect;
  final Future<ContactCard> Function(CardFields) onSave;

  @override
  State<_ContactPicker> createState() => _ContactPickerState();
}

class _ContactPickerState extends State<_ContactPicker> {
  late final _selected = <int>{
    if (widget.preselect) ...widget.contacts.asMap().keys,
  };
  final _saved = <int>{};
  int _batchSize = 0;
  bool _stopping = false;

  bool get _busy => _batchSize > 0;
  int get _available => widget.contacts.length - _saved.length;
  bool get _all => _selected.length == _available;

  void _toggleAll() {
    setState(() {
      if (_all) {
        _selected.clear();
      } else {
        for (var i = 0; i < widget.contacts.length; i++) {
          if (!_saved.contains(i)) _selected.add(i);
        }
      }
    });
  }

  Future<void> _submit() async {
    if (_busy || _selected.isEmpty) return;
    if (_selected.length == 1) {
      Navigator.pop<ImportResult>(context, (
        contact: widget.contacts[_selected.single],
        added: _saved.length,
      ));
      return;
    }
    final invalid = _selected
        .where((i) => InputRules.card(widget.contacts[i]) != null)
        .toList();
    if (invalid.isNotEmpty) {
      final skip = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          scrollable: true,
          title: const Text('Проверьте данные'),
          content: Text(
            'Визиток с ошибками: ${invalid.length}. Можно снять с них отметки '
            'или выбрать одну визитку и исправить её в форме.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Назад'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Снять отметки'),
            ),
          ],
        ),
      );
      if (mounted && skip == true) setState(() => _selected.removeAll(invalid));
      return;
    }

    setState(() => _batchSize = _selected.length);
    // New cards go to the front of the wallet. Preserve the selection order.
    final indices = _selected.toList()..sort();
    for (final index in indices.reversed) {
      if (_stopping) break;
      try {
        await widget.onSave(widget.contacts[index]);
      } on ApiFailure catch (error) {
        if (!mounted || error.sessionExpired) return;
        final name = widget.contacts[index].displayName;
        final message = error.creationUnconfirmed
            ? 'Не удалось проверить, сохранилась ли визитка «$name». '
                  'Продолжите из этого списка. Перед новым импортом проверьте коллекцию.'
            : 'Не удалось добавить визитку «$name». ${error.message}';
        await showDialog<void>(
          context: context,
          builder: (context) => AlertDialog(
            scrollable: true,
            title: const Text('Импорт приостановлен'),
            content: Text(
              _saved.isEmpty
                  ? message
                  : '$message\n\nУже добавлено визиток: ${_saved.length}. '
                        'При продолжении они не добавятся повторно.',
            ),
            actions: [
              FilledButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('К списку'),
              ),
            ],
          ),
        );
        if (!mounted) return;
        break;
      }
      if (!mounted) return;
      setState(() {
        _selected.remove(index);
        _saved.add(index);
      });
    }
    if (_selected.isEmpty) {
      Navigator.pop<ImportResult>(context, (
        contact: null,
        added: _saved.length,
      ));
    } else {
      setState(() {
        _batchSize = 0;
        _stopping = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 600;
    return PopScope<ImportResult>(
      canPop: !_busy,
      child: Scaffold(
        appBar: PageAppBar(
          showBack: !_busy,
          title: const FittedBox(
            fit: BoxFit.scaleDown,
            child: Text('Импорт визиток'),
          ),
        ),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: Kit.pageWidth + 32),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _header(),
                    const SizedBox(height: 8),
                    Flexible(
                      fit: compact ? FlexFit.tight : FlexFit.loose,
                      child: Align(
                        alignment: Alignment.topCenter,
                        heightFactor: 1,
                        child: _list(),
                      ),
                    ),
                    const SizedBox(height: 16),
                    PageAction(child: _action()),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _header() {
    final count = _selected.length;
    if (_busy) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Добавлено ${_batchSize - count} из $_batchSize',
            style: Kit.body,
          ),
          const SizedBox(height: 8),
          LinearProgressIndicator(value: 1 - count / _batchSize),
        ],
      );
    }
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text('Выбрано $count из $_available', style: Kit.body),
        TextButton(
          onPressed: _toggleAll,
          child: Text(_all ? 'Снять выделение' : 'Выбрать все'),
        ),
      ],
    );
  }

  Widget _list() => Material(
    color: Kit.white,
    shape: const RoundedRectangleBorder(
      borderRadius: Kit.sheet,
      side: BorderSide(color: Kit.stroke),
    ),
    clipBehavior: Clip.antiAlias,
    child: ListView.separated(
      shrinkWrap: true,
      itemCount: widget.contacts.length,
      itemBuilder: _tile,
      separatorBuilder: (_, _) => const Divider(indent: 16, endIndent: 16),
    ),
  );

  Widget _action() {
    if (_busy) {
      return OutlinedButton(
        onPressed: _stopping ? null : () => setState(() => _stopping = true),
        child: Text(_stopping ? 'Останавливаем…' : 'Остановить'),
      );
    }
    final count = _selected.length;
    return FilledButton(
      onPressed: count == 0 ? null : _submit,
      child: Text(switch (count) {
        0 => 'Импортировать',
        1 => 'Заполнить форму',
        _ => 'Импортировать ($count)',
      }, textAlign: TextAlign.center),
    );
  }

  Widget _tile(BuildContext context, int index) {
    final contact = widget.contacts[index];
    final saved = _saved.contains(index);
    final links = contact.contactLinks;
    final detail = [
      if (contact.isCompany) ...[
        'Компания',
        contact.fullName,
      ] else
        contact.company,
      contact.position,
      contact.phone,
      contact.email,
      contact.url,
      contact.address,
      Birthday.display(contact.birthday),
      for (final link in links.entries) link.key.describe(link.value),
    ].where((text) => text.isNotEmpty).join(' · ');
    final error = InputRules.card(contact);
    final subtitle = [
      if (saved)
        const Text('Добавлено')
      else ...[
        if (detail.isNotEmpty)
          Text(
            detail,
            style: Kit.small,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
          ),
        if (links.keys.any((s) => s.meta)) const MetaFootnote(),
        if (error != null)
          Text(error, style: Kit.small.copyWith(color: Kit.accent)),
      ],
    ];
    return CheckboxListTile(
      controlAffinity: ListTileControlAffinity.leading,
      activeColor: Kit.accent,
      value: saved || _selected.contains(index),
      onChanged: saved || _busy
          ? null
          : (checked) => setState(() {
              if (checked == true) {
                _selected.add(index);
              } else {
                _selected.remove(index);
              }
            }),
      title: Text(
        contact.displayName.isEmpty ? 'Без имени' : contact.displayName,
        style: Kit.action,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: subtitle.isEmpty
          ? null
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: subtitle,
            ),
    );
  }
}
