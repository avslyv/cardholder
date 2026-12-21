import 'package:material_ui/material_ui.dart';

import '../../data/cardholder_api.dart';
import '../../ui/shared.dart';
import '../../ui/theme.dart';
import 'alphabetical_card_list.dart';
import 'card_list_options.dart';
import 'contact_widgets.dart';
import 'card_palette.dart';

typedef CardSubtitle = (String, Widget?);

class CardList extends StatefulWidget {
  const CardList({
    super.key,
    required this.cards,
    required this.options,
    required this.onOptionsChanged,
    this.selectedId,
    required this.onOpen,
    this.onReorder,
    this.panelController,
    this.inStack = false,
    this.starred = const {},
    this.searching = false,
    this.subtitle,
    this.highlight,
  });

  final List<ContactCard> cards;
  final String? selectedId;
  final CardListOptions options;
  final ValueChanged<CardListOptions> onOptionsChanged;
  final ValueChanged<ContactCard> onOpen;
  final ReorderCallback? onReorder;

  /// With a controller the list owns its viewport. Otherwise it is a sliver
  /// inside the surrounding page.
  final ScrollController? panelController;
  final bool inStack;
  final Set<String> starred;
  final bool searching;
  final CardSubtitle Function(ContactCard)? subtitle;
  final TextSpan? Function(String)? highlight;

  @override
  State<CardList> createState() => _CardListState();
}

class _CardListState extends State<CardList> {
  bool _reordering = false;

  bool get _canReorder =>
      widget.onReorder != null &&
      widget.cards.length > 1 &&
      widget.options.order == CardOrder.wallet &&
      widget.options.filterCount == 0;

  @override
  void didUpdateWidget(CardList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_canReorder) _reordering = false;
  }

  @override
  Widget build(BuildContext context) {
    final cards = widget.cards;
    final options = widget.options;
    final visible = options.apply(cards);
    final header = _ListHeader(
      title: widget.searching || options.filterCount > 0
          ? 'Найдено: ${visible.length}'
          : widget.inStack
          ? 'В стопке: ${visible.length}'
          : 'Все визитки',
      resultCount: visible.length,
      pinned: widget.panelController != null,
      cards: cards,
      options: options,
      onChanged: (next) {
        widget.panelController?.jumpTo(0);
        widget.onOptionsChanged(next);
      },
      reordering: _reordering,
      onToggleReorder: _canReorder
          ? () => setState(() => _reordering = !_reordering)
          : null,
    );
    final rows = _rows(visible);
    if (widget.panelController case final controller?) {
      return Panel(
        padding: const EdgeInsets.all(10),
        child: LayoutBuilder(
          builder: (_, bounds) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Leave room for results even when there are many color filters.
              ConstrainedBox(
                constraints: BoxConstraints(maxHeight: bounds.maxHeight * .75),
                child: header,
              ),
              Expanded(
                child: CustomScrollView(
                  key: const PageStorageKey('holder-list-scroll'),
                  controller: controller,
                  physics: const AlwaysScrollableScrollPhysics(),
                  slivers: [rows],
                ),
              ),
            ],
          ),
        ),
      );
    }
    return DecoratedSliver(
      decoration: BoxDecoration(
        color: Kit.white,
        borderRadius: Kit.sheet,
        border: Border.all(color: Kit.stroke, width: 0),
      ),
      sliver: SliverPadding(
        padding: const EdgeInsets.all(10),
        sliver: SliverMainAxisGroup(
          slivers: [
            if (_reordering)
              PinnedHeaderSliver(
                child: Material(color: Kit.white, child: header),
              )
            else
              SliverToBoxAdapter(child: header),
            rows,
          ],
        ),
      ),
    );
  }

  Widget _rows(List<ContactCard> visible) {
    final cards = widget.cards;
    final options = widget.options;
    if (visible.isEmpty) {
      return SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 16),
          child: Column(
            children: [
              const Icon(
                Icons.search_off_rounded,
                color: Kit.secondary,
                size: 36,
              ),
              const SizedBox(height: 12),
              Text(
                cards.isEmpty
                    ? 'Ничего не найдено'
                    : 'Нет визиток с такими фильтрами',
                style: Kit.heading,
                textAlign: TextAlign.center,
              ),
              if (cards.isEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  'Попробуйте имя, название компании или часть номера телефона.',
                  style: Kit.small.copyWith(color: Kit.secondary),
                  textAlign: TextAlign.center,
                ),
              ],
              if (options.filterCount > 0)
                TextButton(
                  onPressed: () =>
                      widget.onOptionsChanged(options.clearFilters()),
                  child: const Text('Сбросить фильтры'),
                ),
            ],
          ),
        ),
      );
    }
    if (_reordering) {
      return SliverReorderableList(
        key: ObjectKey(cards),
        itemCount: cards.length,
        onReorderItem: widget.onReorder!,
        proxyDecorator: (child, index, animation) => DecoratedBox(
          decoration: const BoxDecoration(
            color: Kit.white,
            borderRadius: Kit.control,
            boxShadow: Kit.lowShadow,
          ),
          child: child,
        ),
        itemBuilder: (_, index) => _tile(cards[index], dragIndex: index),
      );
    }
    if (options.order == CardOrder.name) {
      return AlphabeticalCardList(cards: visible, tileBuilder: _tile);
    }
    return SliverList.builder(
      itemCount: visible.length,
      itemBuilder: (_, index) => _tile(visible[index]),
    );
  }

  Widget _tile(ContactCard card, {int? dragIndex}) {
    final active = card.id == widget.selectedId;
    final (detail, footnote) =
        widget.subtitle?.call(card) ?? (card.organizationLine, null);
    final largeText = MediaQuery.textScalerOf(context).scale(16) > 20;
    Text line(String value, int lines) {
      final span = widget.highlight?.call(value);
      if (span == null) {
        return Text(value, maxLines: lines, overflow: TextOverflow.ellipsis);
      }
      return Text.rich(
        span,
        maxLines: lines,
        overflow: TextOverflow.ellipsis,
        semanticsLabel: value,
      );
    }

    final subtitle = detail.isEmpty ? null : line(detail, largeText ? 5 : 2);
    return Material(
      key: ValueKey(card.id),
      color: active ? Kit.accentSoft : Colors.transparent,
      borderRadius: Kit.control,
      child: ListTile(
        titleTextStyle: Kit.action.copyWith(color: Kit.ink, fontSize: 17),
        subtitleTextStyle: Kit.small.copyWith(color: Kit.secondary),
        minVerticalPadding: 10,
        horizontalTitleGap: 10,
        contentPadding: const EdgeInsets.symmetric(horizontal: 8),
        shape: const RoundedRectangleBorder(borderRadius: Kit.control),
        selected: active,
        selectedColor: Kit.ink,
        leading: Container(
          padding: const EdgeInsets.all(2),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: active ? Kit.accent : Colors.transparent,
              width: 1.5,
            ),
          ),
          child: ContactAvatar(card),
        ),
        title: line(card.fields.displayName, largeText ? 3 : 2),
        subtitle: footnote == null
            ? subtitle
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 4,
                children: [?subtitle, footnote],
              ),
        trailing: dragIndex == null
            ? widget.starred.contains(card.id)
                  ? const Icon(
                      Icons.star_rounded,
                      color: Kit.accent,
                      size: 20,
                      semanticLabel: 'В избранном',
                    )
                  : Icon(
                      Icons.chevron_right_rounded,
                      size: 20,
                      color: active ? Kit.accent : Kit.secondary,
                    )
            : ReorderableDragStartListener(
                index: dragIndex,
                child: MouseRegion(
                  cursor: SystemMouseCursors.grab,
                  child: SizedBox.square(
                    dimension: 48,
                    child: Icon(
                      Icons.drag_indicator_rounded,
                      color: active ? Kit.accent : Kit.secondary,
                      semanticLabel: 'Перетащить визитку',
                    ),
                  ),
                ),
              ),
        onTap: dragIndex == null ? () => widget.onOpen(card) : null,
      ),
    );
  }
}

class _ListHeader extends StatefulWidget {
  const _ListHeader({
    required this.title,
    required this.resultCount,
    required this.pinned,
    required this.cards,
    required this.options,
    required this.onChanged,
    required this.reordering,
    required this.onToggleReorder,
  });

  final String title;
  final int resultCount;
  final bool pinned;
  final List<ContactCard> cards;
  bool get hasResults => resultCount > 0;
  final CardListOptions options;
  final ValueChanged<CardListOptions> onChanged;
  final bool reordering;
  final VoidCallback? onToggleReorder;

  @override
  State<_ListHeader> createState() => _ListHeaderState();
}

class _ListHeaderState extends State<_ListHeader> {
  bool _expanded = false;

  @override
  void initState() {
    super.initState();
    if (widget.reordering) _revealHeader();
  }

  @override
  void didUpdateWidget(_ListHeader oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.hasResults &&
        widget.options.order == CardOrder.name &&
        oldWidget.options.order != CardOrder.name) {
      _revealHeader(forIndex: true);
    }
  }

  void _toggle() {
    FocusScope.of(context).unfocus();
    setState(() => _expanded = !_expanded);
    if (_expanded) _revealHeader();
  }

  void _showResults() {
    setState(() => _expanded = false);
    if (widget.pinned) return;
    // On a short screen the header can be far above the last filter. Wait
    // for the panel to collapse before aligning it below the search field.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _expanded) return;
      Scrollable.ensureVisible(
        context,
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 200),
        curve: Curves.easeOutCubic,
      );
    });
  }

  String get _resultsLabel {
    final count = widget.resultCount;
    final noun = switch (count % 100) {
      >= 11 && <= 14 => 'визиток',
      _ when count % 10 == 1 => 'визитку',
      _ when count % 10 >= 2 && count % 10 <= 4 => 'визитки',
      _ => 'визиток',
    };
    return 'Показать $count $noun';
  }

  String _colorLabel(String hex) {
    final palette = CardPalette.fromHex(hex);
    return CardPalette.presets.contains(palette) ? palette.name : hex;
  }

  Widget _colorFilter(String hex) {
    final palette = CardPalette.fromHex(hex);
    final selected = widget.options.colors.contains(hex);
    return IconButton(
      tooltip: _colorLabel(hex),
      isSelected: selected,
      onPressed: () => widget.onChanged(widget.options.toggleColor(hex)),
      icon: Container(
        width: 32,
        height: 32,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: palette.gradient,
          border: palette.outline,
        ),
        child: selected
            ? Icon(Icons.check_rounded, color: palette.ink, size: 21)
            : null,
      ),
    );
  }

  List<String> _availableColors() {
    final colors = {
      ...widget.cards.map(CardPalette.colorOf),
      ...widget.options.colors,
    };
    final shades = {
      for (final hex in colors)
        hex: HSVColor.fromColor(CardPalette.fromHex(hex).base),
    };
    return colors.toList()..sort((a, b) {
      final left = shades[a]!;
      final right = shades[b]!;
      final hue = left.hue.compareTo(right.hue);
      return hue == 0 ? left.value.compareTo(right.value) : hue;
    });
  }

  Widget _appliedFilter(
    String label,
    CardListOptions remaining, {
    Color? swatch,
  }) {
    return Tooltip(
      message: 'Снять фильтр «$label»',
      child: TextButton.icon(
        style: TextButton.styleFrom(
          backgroundColor: Kit.accentSoft,
          foregroundColor: Kit.ink,
          textStyle: Kit.small.copyWith(fontWeight: FontWeight.w500),
          shape: const StadiumBorder(),
          minimumSize: const Size(48, 36),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          iconAlignment: IconAlignment.end,
        ),
        onPressed: () => widget.onChanged(remaining),
        icon: const Icon(Icons.close_rounded, size: 16),
        label: swatch == null
            ? Text(label)
            : Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: swatch,
                      shape: BoxShape.circle,
                      border: Border.all(color: Kit.stroke),
                    ),
                    child: const SizedBox.square(dimension: 16),
                  ),
                  const SizedBox(width: 6),
                  Flexible(child: Text(label)),
                ],
              ),
      ),
    );
  }

  void _revealHeader({bool forIndex = false}) {
    if (widget.pinned) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || (!forIndex && !_expanded && !widget.reordering)) return;
      final header = context.findRenderObject()! as RenderBox;
      final viewport =
          Scrollable.of(context).context.findRenderObject()! as RenderBox;
      final top = header.localToGlobal(Offset.zero, ancestor: viewport).dy;
      final focusList = forIndex && viewport.size.width < 880;
      if (top < (focusList ? 24 : viewport.size.height / 3)) return;
      Scrollable.ensureVisible(
        context,
        alignment: focusList ? 0.04 : 0,
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final options = widget.options;
    final filters = options.filters;
    final sorted = options.order != CardOrder.wallet;
    final direction = options.order == CardOrder.name
        ? (options.ascending ? 'от А до Я' : 'от Я до А')
        : (options.ascending ? 'сначала старые' : 'сначала новые');
    final toolbar = SizedBox(
      width: double.infinity,
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 2,
        children: [
          Semantics(
            header: true,
            liveRegion: true,
            child: Text(
              widget.title,
              style: Kit.heading.copyWith(
                fontSize: MediaQuery.sizeOf(context).width < 350 ? 17 : 20,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          if (widget.reordering)
            TextButton.icon(
              onPressed: widget.onToggleReorder,
              icon: const Icon(Icons.check_rounded, size: 20),
              label: const Text('Готово'),
            )
          else
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (widget.onToggleReorder != null)
                  IconButton(
                    tooltip: 'Изменить порядок визиток',
                    color: Kit.ink,
                    icon: const Icon(Icons.swap_vert_rounded),
                    onPressed: widget.onToggleReorder,
                  ),
                PopupMenuButton<CardOrder>(
                  tooltip: 'Сортировка',
                  icon: Icon(
                    Icons.sort_rounded,
                    color: sorted ? Kit.accent : Kit.ink,
                  ),
                  color: Kit.white,
                  shape: const RoundedRectangleBorder(borderRadius: Kit.card),
                  position: PopupMenuPosition.under,
                  onSelected: (order) =>
                      widget.onChanged(options.sortBy(order)),
                  itemBuilder: (_) => [
                    for (final order in CardOrder.values)
                      CheckedPopupMenuItem(
                        value: order,
                        checked: options.order == order,
                        child: Text(order.label),
                      ),
                  ],
                ),
                Semantics(
                  expanded: _expanded,
                  child: IconButton(
                    tooltip: 'Фильтры',
                    isSelected: _expanded,
                    color: _expanded || options.filterCount > 0
                        ? Kit.accent
                        : Kit.ink,
                    onPressed: _toggle,
                    icon: MediaQuery.withClampedTextScaling(
                      maxScaleFactor: 1.25,
                      child: Badge.count(
                        count: options.filterCount,
                        offset: const Offset(8, -8),
                        isLabelVisible: options.filterCount > 0,
                        child: const Icon(Icons.tune_rounded),
                      ),
                    ),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
    final controls = <Widget>[
      if (widget.reordering)
        Padding(
          padding: const EdgeInsets.only(right: 10, bottom: 8),
          child: Text(
            'Перетащите за значок справа.',
            style: Kit.small.copyWith(color: Kit.secondary),
          ),
        ),
      if (sorted)
        Tooltip(
          message: 'Изменить направление сортировки',
          child: TextButton.icon(
            style: TextButton.styleFrom(
              textStyle: Kit.small,
              padding: const EdgeInsets.symmetric(horizontal: 6),
            ),
            onPressed: () => widget.onChanged(options.reversed()),
            icon: Icon(
              options.ascending
                  ? Icons.arrow_upward_rounded
                  : Icons.arrow_downward_rounded,
              size: 18,
            ),
            label: Text('${options.order.label}, $direction'),
          ),
        ),
      if (!_expanded && options.filterCount > 0)
        SizedBox(
          width: double.infinity,
          child: Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 6,
            children: [
              if (options.kind case final kind?)
                _appliedFilter(
                  kind == CardKind.person ? 'Люди' : 'Компании',
                  options.withKind(null),
                ),
              for (final hex in options.colors)
                _appliedFilter(
                  _colorLabel(hex),
                  options.toggleColor(hex),
                  swatch: CardPalette.fromHex(hex).base,
                ),
              for (final filter in filters)
                _appliedFilter(
                  filter.label,
                  options.withFilters({...filters}..remove(filter)),
                ),
              if (widget.hasResults)
                TextButton(
                  onPressed: () => widget.onChanged(options.clearFilters()),
                  child: const Text('Сбросить'),
                ),
            ],
          ),
        ),
      if (_expanded)
        Padding(
          padding: const EdgeInsets.only(right: 10, top: 6, bottom: 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Тип визитки', style: Kit.action),
              const SizedBox(height: 4),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  for (final kind in CardKind.values)
                    ChoiceChip(
                      label: Text(
                        kind == CardKind.person ? 'Люди' : 'Компании',
                      ),
                      selected: options.kind == kind,
                      side: BorderSide(
                        color: options.kind == kind
                            ? Kit.accentSoft
                            : Kit.stroke,
                      ),
                      selectedColor: Kit.accentSoft,
                      checkmarkColor: Kit.accent,
                      onSelected: (checked) => widget.onChanged(
                        options.withKind(checked ? kind : null),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Text('Заполненные поля', style: Kit.action),
              const SizedBox(height: 4),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  for (final filter in CardFilter.values)
                    FilterChip(
                      label: Text(filter.label),
                      selected: filters.contains(filter),
                      side: BorderSide(
                        color: filters.contains(filter)
                            ? Kit.accentSoft
                            : Kit.stroke,
                      ),
                      selectedColor: Kit.accentSoft,
                      checkmarkColor: Kit.accent,
                      onSelected: (checked) {
                        final next = {...filters};
                        checked ? next.add(filter) : next.remove(filter);
                        widget.onChanged(options.withFilters(next));
                      },
                    ),
                ],
              ),
              if (widget.cards.isNotEmpty || options.colors.isNotEmpty) ...[
                const SizedBox(height: 8),
                const Text('Цвет визитки', style: Kit.action),
                Wrap(
                  children: [
                    for (final hex in _availableColors()) _colorFilter(hex),
                  ],
                ),
              ],
              if (widget.hasResults) ...[
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    style: FilledButton.styleFrom(backgroundColor: Kit.ink),
                    onPressed: _showResults,
                    child: Text(_resultsLabel, textAlign: TextAlign.center),
                  ),
                ),
                if (options.filterCount > 0)
                  Center(
                    child: TextButton(
                      onPressed: () => widget.onChanged(options.clearFilters()),
                      child: const Text('Сбросить'),
                    ),
                  ),
              ],
            ],
          ),
        ),
    ];
    return Padding(
      padding: const EdgeInsets.only(left: 10, bottom: 4),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          toolbar,
          if (widget.pinned && controls.isNotEmpty)
            Flexible(
              child: SingleChildScrollView(
                key: ValueKey(_expanded),
                primary: false,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: controls,
                ),
              ),
            )
          else
            ...controls,
        ],
      ),
    );
  }
}
