import 'package:material_ui/material_ui.dart';

import '../../data/cardholder_api.dart';
import '../../ui/shared.dart';
import '../../ui/theme.dart';
import 'stack_controller.dart';
import 'smart_stacks.dart';

class StackBar extends StatelessWidget {
  const StackBar({
    super.key,
    required this.stacks,
    required this.selected,
    required this.onSelect,
    this.compact = false,
    this.smart = const [],
  });
  final bool compact;
  final List<CardStack> smart;
  final StackController stacks;
  final CardStack? selected;
  final ValueChanged<String?> onSelect;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      final em = MediaQuery.textScalerOf(context).scale(14);
      return _tabs(
        context,
        !compact && bounds.maxWidth >= 22 * em && em <= 20,
        compact && bounds.maxWidth < 136 + em * 5,
      );
    },
  );

  Widget _tabs(BuildContext context, bool segmented, bool tight) {
    final custom = selected != null && !selected!.isFavorites;
    final favorites = stacks.favorites;
    Widget tab(
      String text,
      bool active,
      VoidCallback onTap, {
      IconData? icon,
      bool menu = false,
    }) {
      final color = active ? Kit.white : Kit.graphite;
      final label = Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: Kit.small.copyWith(fontWeight: FontWeight.w600),
      );
      return Semantics(
        selected: active,
        child: TextButton(
          style: segmented
              ? Kit.segmentStyle(active)
              : TextButton.styleFrom(
                  backgroundColor: active ? Kit.ink : Kit.white,
                  foregroundColor: color,
                  minimumSize: const Size(48, 38),
                  padding: EdgeInsets.symmetric(
                    horizontal: compact ? 7 : 12,
                    vertical: 8,
                  ),
                  side: BorderSide(color: active ? Kit.ink : Kit.stroke),
                  shape: const StadiumBorder(),
                ),
          onPressed: onTap,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(
                  icon,
                  size: 18,
                  color: segmented && active ? Kit.accent : null,
                ),
                const SizedBox(width: 5),
              ],
              Flexible(
                // Fit the short menu label. User names may be much longer
                // and should stay readable even when they need an ellipsis.
                child: compact && menu && !custom
                    ? FittedBox(fit: BoxFit.scaleDown, child: label)
                    : label,
              ),
              if (menu) ...[
                const SizedBox(width: 2),
                const Icon(Icons.expand_more_rounded, size: 18),
              ],
            ],
          ),
        ),
      );
    }

    void openMenu() => showStackSheet(
      context,
      stacks,
      selectedId: selected?.id,
      smart: smart,
      onSelect: onSelect,
    );
    final menu = Tooltip(
      message: 'Выбрать или создать стопку',
      child: tab(
        custom
            ? SmartStack.find(selected!.id)?.shortTitle ?? selected!.name
            : 'Стопки',
        custom,
        openMenu,
        menu: true,
      ),
    );
    if (compact) {
      final favorite = selected?.isFavorites == true;
      final tabs = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (tight)
            Tooltip(
              message: 'Все визитки',
              child: Semantics(
                selected: selected == null,
                child: SizedBox(
                  width: 48,
                  child: TextButton(
                    style: Kit.segmentStyle(selected == null),
                    onPressed: () => onSelect(null),
                    child: const FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('Все'),
                    ),
                  ),
                ),
              ),
            )
          else
            tab('Все', selected == null, () => onSelect(null)),
          if (favorites != null)
            Semantics(
              selected: favorite,
              child: IconButton(
                tooltip: favorites.name,
                icon: const Icon(Icons.star_outline_rounded),
                selectedIcon: const Icon(Icons.star_rounded),
                isSelected: favorite,
                style: tight ? Kit.segmentStyle(favorite) : null,
                color: favorite ? Kit.accent : Kit.secondary,
                onPressed: () => onSelect(favorites.id),
              ),
            ),
          if (tight)
            IconButton(
              tooltip: 'Выбрать или создать стопку',
              isSelected: custom,
              style: Kit.segmentStyle(custom),
              onPressed: openMenu,
              icon: Icon(switch (SmartStack.find(selected?.id)) {
                SmartStack.birthdays => Icons.cake_outlined,
                SmartStack.recent => Icons.history_rounded,
                null => Icons.folder_outlined,
              }, semanticLabel: custom ? selected!.name : 'Стопки'),
            )
          else
            Flexible(child: menu),
        ],
      );
      return Align(
        alignment: AlignmentDirectional.centerStart,
        child: tight
            ? DecoratedBox(decoration: Kit.segmentTrack, child: tabs)
            : tabs,
      );
    }
    final all = tab('Все', selected == null, () => onSelect(null));
    final starred = favorites == null
        ? null
        : tab(
            favorites.name,
            selected?.isFavorites == true,
            () => onSelect(favorites.id),
            icon: Icons.star_rounded,
          );
    if (segmented) {
      return Align(
        alignment: AlignmentDirectional.centerStart,
        child: Container(
          constraints: const BoxConstraints(maxWidth: 456),
          decoration: Kit.segmentTrack,
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Row(
            children: [
              Expanded(flex: 2, child: all),
              if (starred != null) Expanded(flex: 4, child: starred),
              Expanded(flex: 4, child: menu),
            ],
          ),
        ),
      );
    }
    return Wrap(
      spacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [all, ?starred, menu],
    );
  }
}

Future<void> showStackSheet(
  BuildContext context,
  StackController stacks, {
  String? cardId,
  List<CardStack> smart = const [],
  String? selectedId,
  ValueChanged<String?>? onSelect,
}) {
  return showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    backgroundColor: Kit.white,
    constraints: const BoxConstraints(maxWidth: 520),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => _StackSheet(
      stacks: stacks,
      cardId: cardId,
      smart: smart,
      selectedId: selectedId,
      onSelect: onSelect,
    ),
  );
}

class _StackSheet extends StatefulWidget {
  const _StackSheet({
    required this.stacks,
    required this.smart,
    this.cardId,
    this.selectedId,
    this.onSelect,
  });
  final StackController stacks;
  final String? cardId;
  final String? selectedId;
  final List<CardStack> smart;
  final ValueChanged<String?>? onSelect;

  @override
  State<_StackSheet> createState() => _StackSheetState();
}

class _StackSheetState extends State<_StackSheet> {
  String? _pending;
  String? _error;
  bool get _busy => _pending != null;

  Future<void> _write(
    CardStack stack,
    Future<void> Function() operation,
  ) async {
    if (_busy) return;
    setState(() {
      _pending = stack.id;
      _error = null;
    });
    try {
      await operation();
    } on ApiFailure catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _pending = null);
    }
  }

  void _select(String? id) {
    widget.onSelect!(id);
    Navigator.of(context).pop();
  }

  Future<void> _edit([CardStack? stack]) async {
    setState(() => _error = null);
    final id = await showDialog<String>(
      context: context,
      builder: (_) => _StackNameDialog(
        stacks: widget.stacks,
        stack: stack,
        cardId: widget.cardId,
      ),
    );
    if (mounted && stack == null && id != null && widget.cardId == null) {
      _select(id);
    }
  }

  Future<void> _delete(CardStack stack) async {
    final approved = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: const Text('Удалить стопку?'),
        content: Text(
          'Стопка «${stack.name}» исчезнет. Все визитки останутся в коллекции.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Удалить'),
          ),
        ],
      ),
    );
    if (mounted && approved == true) {
      await _write(stack, () => widget.stacks.delete(stack.id));
    }
  }

  Widget _item(CardStack stack) {
    final cardId = widget.cardId;
    final selected = cardId == null
        ? stack.id == widget.selectedId
        : stack.cardIds.contains(cardId);
    final smart = SmartStack.find(stack.id);
    final icon = Icon(switch (smart) {
      SmartStack.birthdays => Icons.cake_outlined,
      SmartStack.recent => Icons.history_rounded,
      null => stack.isFavorites ? Icons.star_rounded : Icons.folder_outlined,
    }, color: selected ? Kit.accent : Kit.secondary);
    final title = Text(
      stack.name,
      style: Kit.action,
      maxLines: 3,
      overflow: TextOverflow.ellipsis,
    );
    const progress = ProgressGlyph(label: 'Сохраняем изменения');
    if (cardId != null) {
      return CheckboxListTile(
        value: selected,
        secondary: _pending == stack.id ? progress : icon,
        title: title,
        contentPadding: const EdgeInsets.symmetric(horizontal: 8),
        onChanged: _busy
            ? null
            : (_) => _write(stack, () => widget.stacks.toggle(stack, cardId)),
      );
    }
    Widget? action;
    if (_pending == stack.id) {
      action = const Center(child: progress);
    } else if (!stack.isFavorites && smart == null) {
      action = PopupMenuButton<String>(
        tooltip: 'Действия со стопкой «${stack.name}»',
        enabled: !_busy,
        icon: const Icon(Icons.more_horiz_rounded),
        onSelected: (action) =>
            action == 'rename' ? _edit(stack) : _delete(stack),
        itemBuilder: (_) => const [
          PopupMenuItem(value: 'rename', child: Text('Переименовать')),
          PopupMenuItem(value: 'delete', child: Text('Удалить стопку')),
        ],
      );
    }
    return ListTile(
      leading: icon,
      title: title,
      selected: selected,
      selectedTileColor: Kit.accentSoft,
      shape: const RoundedRectangleBorder(borderRadius: Kit.control),
      contentPadding: const EdgeInsets.only(left: 8),
      onTap: _busy ? null : () => _select(stack.id),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            smart != null && stack.cardIds.isEmpty
                ? '—'
                : '${stack.cardIds.length}',
            style: Kit.small.copyWith(
              color: Kit.secondary,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          SizedBox.square(dimension: kMinInteractiveDimension, child: action),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final picking = widget.cardId != null;
    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * .85,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      picking ? 'Выбор стопок' : 'Стопки',
                      style: Kit.heading,
                    ),
                  ),
                  TextButton(
                    onPressed: _busy ? null : () => Navigator.of(context).pop(),
                    child: const Text('Готово'),
                  ),
                ],
              ),
              if (_error case final message?) ErrorNotice(message),
              Flexible(
                child: ValueListenableBuilder(
                  valueListenable: widget.stacks,
                  builder: (_, stacks, _) => ListView(
                    shrinkWrap: true,
                    children: [
                      if (!picking)
                        ListTile(
                          selected: widget.selectedId == null,
                          selectedTileColor: Kit.accentSoft,
                          shape: const RoundedRectangleBorder(
                            borderRadius: Kit.control,
                          ),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 8,
                          ),
                          leading: const Icon(Icons.wallet_outlined),
                          title: const Text('Все визитки', style: Kit.action),
                          onTap: _busy ? null : () => _select(null),
                        ),
                      for (final stack in stacks.where((s) => s.isFavorites))
                        _item(stack),
                      if (!picking)
                        for (final stack in widget.smart) _item(stack),
                      for (final stack in stacks.where((s) => !s.isFavorites))
                        _item(stack),
                      const Divider(),
                      ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 8,
                        ),
                        leading: const Icon(
                          Icons.create_new_folder_outlined,
                          color: Kit.accent,
                        ),
                        title: Text(
                          'Создать стопку',
                          style: Kit.action.copyWith(color: Kit.accent),
                        ),
                        onTap: _busy ? null : () => _edit(),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StackNameDialog extends StatefulWidget {
  const _StackNameDialog({required this.stacks, this.stack, this.cardId});
  final StackController stacks;
  final CardStack? stack;
  final String? cardId;
  @override
  State<_StackNameDialog> createState() => _StackNameDialogState();
}

class _StackNameDialogState extends State<_StackNameDialog> {
  late final _name = TextEditingController(text: widget.stack?.name);
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy) return;
    final name = _name.text.trim();
    final error = InputRules.stackName(name);
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      var id = widget.stack?.id;
      if (id == null) {
        id = await widget.stacks.create(name, cardId: widget.cardId);
      } else {
        await widget.stacks.rename(id, name);
      }
      if (mounted) Navigator.pop(context, id);
    } on ApiFailure catch (e) {
      if (mounted) {
        setState(() {
          _error = e.message;
          _busy = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
    title: Text(widget.stack == null ? 'Новая стопка' : 'Переименовать стопку'),
    content: TextField(
      key: const Key('stack-name'),
      autofocus: true,
      controller: _name,
      textCapitalization: TextCapitalization.sentences,
      enabled: !_busy,
      decoration: InputDecoration(
        label: const FieldLabel('Название стопки'),
        errorText: _error,
      ),
      onSubmitted: (_) => _save(),
    ),
    actions: [
      TextButton(
        onPressed: _busy ? null : () => Navigator.pop(context),
        child: const Text('Отмена'),
      ),
      FilledButton(
        onPressed: _busy ? null : _save,
        child: _busy
            ? const ProgressGlyph(label: 'Сохраняем стопку')
            : Text(
                widget.stack != null
                    ? 'Сохранить'
                    : widget.cardId != null
                    ? 'Создать и добавить'
                    : 'Создать',
                textAlign: TextAlign.center,
              ),
      ),
    ],
  );
}
