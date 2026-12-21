import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../data/cardholder_api.dart';
import '../../ui/theme.dart';
import 'card_color_picker.dart';
import 'card_face.dart';
import 'card_finish.dart';
import 'card_palette.dart';
import 'card_symbol.dart';
import 'face_pattern.dart';

class CardDesignEditor extends StatefulWidget {
  const CardDesignEditor({
    super.key,
    required this.card,
    this.draft,
    required this.onChanged,
  });

  final ContactCard card;
  final Uint8List? draft;
  final ValueChanged<CardDesign> onChanged;

  @override
  State<CardDesignEditor> createState() => _CardDesignEditorState();
}

class _CardDesignEditorState extends State<CardDesignEditor> {
  static final _icons = CardSymbol.values.where((s) => !s.isEmoji).toList();
  static final _emoji = CardSymbol.values.where((s) => s.isEmoji).toList();

  bool _expanded = false;
  late bool _showEmoji = _design.icon.isEmoji;
  bool _allIcons = false;
  bool _allPatterns = false;
  CardDesign get _design => widget.card.fields.design;

  Future<void> _pickColor(Color initial) async {
    final color = await showDialog<String>(
      context: context,
      builder: (_) => CardColorPicker(initial),
    );
    if (mounted && color != null) {
      widget.onChanged(_design.copyWith(color: color));
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = CardPalette.forCard(widget.card);
    return Material(
      color: Kit.white,
      borderRadius: Kit.control,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            expanded: _expanded,
            button: true,
            child: InkWell(
              key: const Key('card-design'),
              borderRadius: Kit.control,
              onTap: () {
                FocusScope.of(context).unfocus();
                setState(() => _expanded = !_expanded);
                if (!_expanded) return;
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (!mounted || !_expanded) return;
                  Scrollable.ensureVisible(
                    context,
                    duration: MediaQuery.disableAnimationsOf(context)
                        ? Duration.zero
                        : const Duration(milliseconds: 220),
                    curve: Curves.easeOutCubic,
                  );
                });
              },
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Row(
                  children: [
                    if (!_expanded &&
                        MediaQuery.textScalerOf(context).scale(16) < 24) ...[
                      _thumbnail(palette),
                      const SizedBox(width: 14),
                    ],
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Оформление', style: Kit.heading),
                          if (!_expanded)
                            Text(
                              'Значок, цвет, рисунок и покрытие',
                              style: Kit.small.copyWith(color: Kit.secondary),
                            ),
                        ],
                      ),
                    ),
                    Icon(
                      _expanded
                          ? Icons.expand_less_rounded
                          : Icons.expand_more_rounded,
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (!_expanded) const SizedBox(height: 8),
          SwitchListTile(
            key: const Key('card-show-contacts'),
            contentPadding: EdgeInsets.zero,
            minVerticalPadding: 8,
            title: const Text(
              'Телефон и почта на лицевой стороне',
              style: TextStyle(fontSize: 17, height: 1.2),
            ),
            value: _design.showContacts,
            onChanged: (value) =>
                widget.onChanged(_design.copyWith(showContacts: value)),
          ),
          if (_expanded) ...[
            const SizedBox(height: 8),
            LayoutBuilder(
              builder: (context, constraints) => SizedBox(
                height: CardFace.height(
                  context,
                  constraints.maxWidth,
                  CardFace.contactLines(widget.card.fields),
                ),
                child: CardFace(card: widget.card, draft: widget.draft),
              ),
            ),
            const SizedBox(height: 16),
            const Text('Покрытие', style: Kit.action),
            const SizedBox(height: 8),
            _finishes(palette),
            const SizedBox(height: 6),
            _choices(
              title: _symbolTabs(),
              values: _showEmoji ? _emoji : _icons,
              selected: _design.icon,
              limit: 15,
              expanded: _allIcons,
              toggle: () => setState(() => _allIcons = !_allIcons),
              item: (icon) => _choice(
                label: icon.label,
                selected: _design.icon == icon,
                onTap: () => widget.onChanged(_design.copyWith(icon: icon)),
                child: icon.glyph(Kit.ink, 25),
              ),
            ),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                const Text('Цвет', style: Kit.action),
                TextButton.icon(
                  onPressed: () => _pickColor(palette.base),
                  icon: _colorWheel(palette),
                  label: const Text('Палитра'),
                ),
              ],
            ),
            _grid([
              for (final preset in CardPalette.presets)
                _choice(
                  label: preset.name,
                  selected: preset == palette,
                  onTap: () => widget.onChanged(
                    _design.copyWith(color: CardPalette.hex(preset.base)),
                  ),
                  circle: true,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: preset.gradient,
                      shape: BoxShape.circle,
                    ),
                    child: Center(
                      child: preset == palette
                          ? Icon(
                              Icons.check_rounded,
                              color: preset.ink,
                              size: 20,
                            )
                          : null,
                    ),
                  ),
                ),
            ]),
            _choices(
              title: const Text('Рисунок', style: Kit.action),
              values: CardPattern.values,
              selected: _design.pattern,
              limit: 10,
              expanded: _allPatterns,
              toggle: () => setState(() => _allPatterns = !_allPatterns),
              item: (pattern) => _choice(
                label: pattern.label,
                selected: _design.pattern == pattern,
                onTap: () =>
                    widget.onChanged(_design.copyWith(pattern: pattern)),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: DecoratedBox(
                    decoration: BoxDecoration(gradient: palette.gradient),
                    child: CustomPaint(
                      painter: FacePattern(pattern, palette.ink, sample: true),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _finishes(CardPalette palette) => LayoutBuilder(
    builder: (context, constraints) {
      final scale = MediaQuery.textScalerOf(context).scale(12) / 12;
      final columns = (constraints.maxWidth / (102 * scale)).floor().clamp(
        1,
        3,
      );
      final width = (constraints.maxWidth - 8 * (columns - 1)) / columns;
      return Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final finish in CardFinish.values)
            _finishChoice(finish, width, palette),
        ],
      );
    },
  );

  Widget _finishChoice(CardFinish finish, double width, CardPalette palette) {
    final selected = finish == _design.finish;
    return Semantics(
      button: true,
      selected: selected,
      inMutuallyExclusiveGroup: true,
      child: InkWell(
        key: ValueKey(finish),
        borderRadius: Kit.control,
        onTap: () => widget.onChanged(_design.copyWith(finish: finish)),
        child: Container(
          width: width,
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: selected ? Kit.accentSoft : Kit.fog,
            borderRadius: Kit.control,
            border: Border.all(color: selected ? Kit.accent : Kit.stroke),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                height: 38,
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(9),
                  gradient: palette.gradient,
                ),
                child: CustomPaint(
                  painter: FacePattern(
                    _design.pattern,
                    palette.ink,
                    finish: finish,
                  ),
                  child: selected
                      ? Align(
                          alignment: const Alignment(-.84, 0),
                          child: Icon(
                            Icons.check_circle_rounded,
                            color: palette.ink,
                            size: 20,
                          ),
                        )
                      : null,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                finish.label,
                textAlign: TextAlign.center,
                style: Kit.caption.copyWith(
                  color: selected ? Kit.accent : Kit.ink,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _thumbnail(CardPalette palette) => ClipRRect(
    borderRadius: BorderRadius.circular(9),
    child: DecoratedBox(
      decoration: BoxDecoration(gradient: palette.gradient),
      child: CustomPaint(
        painter: FacePattern.design(_design, palette.ink),
        child: SizedBox(
          width: 70,
          height: 44,
          child: Align(
            alignment: const Alignment(-.62, 0),
            child: _design.icon.glyph(palette.ink, 22),
          ),
        ),
      ),
    ),
  );

  Widget _colorWheel(CardPalette palette) => Container(
    width: 22,
    height: 22,
    decoration: const BoxDecoration(
      shape: BoxShape.circle,
      gradient: SweepGradient(
        colors: [
          Colors.red,
          Colors.orange,
          Colors.yellow,
          Colors.green,
          Colors.blue,
          Colors.purple,
          Colors.red,
        ],
      ),
    ),
    padding: const EdgeInsets.all(4),
    child: DecoratedBox(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: Kit.white),
        color: CardPalette.presets.contains(palette) ? Kit.white : palette.base,
      ),
    ),
  );

  Widget _symbolTabs() {
    Widget tab(String label, bool emoji) {
      final selected = _showEmoji == emoji;
      return Semantics(
        selected: selected,
        inMutuallyExclusiveGroup: true,
        child: TextButton(
          style: Kit.segmentStyle(selected),
          onPressed: () => setState(() => _showEmoji = emoji),
          child: Text(label),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      margin: const EdgeInsets.symmetric(vertical: 6),
      decoration: Kit.segmentTrack,
      child: Wrap(children: [tab('Значки', false), tab('Эмодзи', true)]),
    );
  }

  Widget _choices<T>({
    required Widget title,
    required List<T> values,
    required T selected,
    required int limit,
    required bool expanded,
    required VoidCallback toggle,
    required Widget Function(T) item,
  }) {
    final visible = expanded ? values : values.take(limit).toList();
    // Keep a saved choice from a later row visible in the compact grid.
    if (!expanded && !visible.contains(selected) && values.contains(selected)) {
      visible.last = selected;
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            title,
            Semantics(
              expanded: expanded,
              child: TextButton.icon(
                onPressed: toggle,
                style: MediaQuery.sizeOf(context).width < 360
                    ? TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                      )
                    : null,
                iconAlignment: IconAlignment.end,
                icon: Icon(
                  expanded
                      ? Icons.expand_less_rounded
                      : Icons.expand_more_rounded,
                ),
                label: Text(expanded ? 'Свернуть' : 'Все ${values.length}'),
              ),
            ),
          ],
        ),
        _grid(visible.map(item).toList()),
      ],
    );
  }

  Widget _grid(List<Widget> items) => Column(
    children: [
      for (int i = 0; i < items.length; i += 5)
        Row(
          children: [
            for (final item in items.skip(i).take(5)) Expanded(child: item),
          ],
        ),
    ],
  );

  Widget _choice({
    required String label,
    required bool selected,
    required VoidCallback onTap,
    required Widget child,
    bool circle = false,
  }) => Semantics(
    selected: selected,
    button: true,
    child: Tooltip(
      message: label,
      child: InkWell(
        onTap: onTap,
        borderRadius: Kit.control,
        child: Container(
          height: 48,
          alignment: Alignment.center,
          child: Container(
            width: circle ? 42 : 50,
            height: 42,
            margin: const EdgeInsets.symmetric(horizontal: 2),
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: circle
                  ? null
                  : selected
                  ? Kit.accentSoft
                  : Kit.fog,
              shape: circle ? BoxShape.circle : BoxShape.rectangle,
              borderRadius: circle ? null : BorderRadius.circular(12),
              border: Border.all(
                color: selected ? Kit.ink : Colors.transparent,
                width: 2,
              ),
            ),
            child: child,
          ),
        ),
      ),
    ),
  );
}
