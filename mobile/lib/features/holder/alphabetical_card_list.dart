import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/cardholder_api.dart';
import '../../ui/theme.dart';
import 'card_list_options.dart';

class AlphabeticalCardList extends StatefulWidget {
  const AlphabeticalCardList({
    super.key,
    required this.cards,
    required this.tileBuilder,
  });

  final List<ContactCard> cards;
  final Widget Function(ContactCard) tileBuilder;

  @override
  State<AlphabeticalCardList> createState() => _AlphabeticalCardListState();
}

class _AlphabeticalCardListState extends State<AlphabeticalCardList> {
  final _anchors = <String, GlobalKey>{};
  final _active = ValueNotifier<String?>(null);
  double? _jumpOffset;

  @override
  void didUpdateWidget(AlphabeticalCardList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.cards != oldWidget.cards) _jumpOffset = null;
  }

  @override
  void dispose() {
    _active.dispose();
    super.dispose();
  }

  RenderSliver? _section(String letter) =>
      _anchors[letter]?.currentContext?.findRenderObject() as RenderSliver?;

  // Follow the top row until the final screen, then move the tracking point
  // down through the visible rows at the same speed as the list scrolls up.
  // Short lists may need to fit that transition into even less scroll space.
  double _tailScale(ScrollPosition position, double span) => math.min(
    0.5,
    (position.maxScrollExtent - position.minScrollExtent) / span,
  );

  void _jump(String letter, List<String> letters) {
    final target = _section(letter);
    if (target == null) return;
    _active.value = letter;
    final position = Scrollable.of(context).position;

    void reveal() {
      final first = _section(letters.first)!.constraints.precedingScrollExtent;
      final last = _section(letters.last)!.constraints.precedingScrollExtent;
      final top = RenderAbstractViewport.of(target)
          .getOffsetToReveal(target, 0)
          .offset;
      final distance = last - target.constraints.precedingScrollExtent;
      final tail =
          position.maxScrollExtent -
          distance * _tailScale(position, last - first);
      final offset = math.max(position.minScrollExtent, math.min(top, tail));
      if (position.pixels != offset) position.jumpTo(offset);
      _jumpOffset = position.pixels;
    }

    reveal();
    // Lazy lists refine their extent when variable-height rows are laid out.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          !target.attached ||
          _active.value != letter ||
          position.pixels != _jumpOffset) {
        return;
      }
      reveal();
    });
  }

  void _trackScroll(SliverConstraints constraints, List<String> letters) {
    if (!mounted) return;
    final position = Scrollable.of(context).position;
    if (position.pixels == _jumpOffset) return;
    _jumpOffset = null;
    final first = constraints.precedingScrollExtent;
    final last = _section(letters.last)!.constraints.precedingScrollExtent;
    final scale = _tailScale(position, last - first);
    if (scale == 0) {
      _active.value = letters.first;
      return;
    }
    final top = first + constraints.scrollOffset + constraints.overlap;
    final focus = math.max(top, last - position.extentAfter / scale);
    for (final letter in letters.reversed) {
      final section = _section(letter);
      if (section != null &&
          section.constraints.precedingScrollExtent <= focus + 1) {
        _active.value = letter;
        break;
      }
    }
  }

  Widget _index(SliverConstraints constraints, List<String> letters) {
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _trackScroll(constraints, letters),
    );
    // Reserve room for the pinned search field and the list's bottom padding.
    final bottom =
        constraints.remainingPaintExtent -
        math.max(40.0, constraints.overlap + 8);
    final available = math.max(0.0, bottom - constraints.overlap - 8);
    if (available < 28) return const SliverToBoxAdapter();
    final step = math.min(24.0, available / letters.length);
    final height = step * letters.length;
    // Keep the index near the middle of the viewport, including during a jump.
    final center =
        constraints.remainingPaintExtent -
        (constraints.viewportMainAxisExtent + height) / 2;
    final top = math.max(
      8 + constraints.overlap,
      math.min(center, math.min(bottom - height, widget.cards.length * 24.0)),
    );
    return PinnedHeaderSliver(
      child: Padding(
        padding: EdgeInsets.only(top: top),
        child: _LetterIndex(
          letters: letters,
          step: step,
          active: _active,
          onSelect: (letter) => _jump(letter, letters),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final groups = <String, List<ContactCard>>{};
    for (final card in widget.cards) {
      (groups[CardListOptions.initial(card)] ??= []).add(card);
    }
    _anchors.removeWhere((letter, _) => !groups.containsKey(letter));
    if (groups.length < 2) {
      return SliverList.builder(
        itemCount: widget.cards.length,
        itemBuilder: (_, i) => widget.tileBuilder(widget.cards[i]),
      );
    }
    final letters = groups.keys.toList();
    return SliverCrossAxisGroup(
      slivers: [
        // A sliver exists for each letter even when its rows are offscreen.
        SliverMainAxisGroup(
          slivers: [
            for (final group in groups.entries)
              SliverList.builder(
                key: _anchors.putIfAbsent(group.key, GlobalKey.new),
                itemCount: group.value.length,
                itemBuilder: (_, i) => widget.tileBuilder(group.value[i]),
              ),
          ],
        ),
        SliverConstrainedCrossAxis(
          maxExtent: 28,
          sliver: SliverLayoutBuilder(
            builder: (_, constraints) => _index(constraints, letters),
          ),
        ),
      ],
    );
  }
}

class _LetterIndex extends StatelessWidget {
  const _LetterIndex({
    required this.letters,
    required this.step,
    required this.active,
    required this.onSelect,
  });

  final List<String> letters;
  final double step;
  final ValueNotifier<String?> active;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    void select(Offset global, {bool dragging = false}) {
      final box = context.findRenderObject()! as RenderBox;
      final y = box.globalToLocal(global).dy;
      final index = (y / step).floor().clamp(0, letters.length - 1);
      if (!dragging || active.value != letters[index]) onSelect(letters[index]);
    }

    // On short screens thin out the printed labels but keep each hit region.
    final stride = (14 / step).ceil();
    final diameter = step.clamp(14.0, 20.0);
    Widget marker(int index, int current) {
      final letter = letters[index];
      final selected = index == current;
      final last = letters.length - 1;
      final show =
          selected ||
          ((index - current).abs() >= stride &&
              (index == last ||
                  (index % stride == 0 && last - index >= stride)));
      return Semantics(
        button: true,
        selected: selected,
        excludeSemantics: true,
        label: 'Перейти к разделу $letter',
        onTap: () => onSelect(letter),
        child: SizedBox(
          width: double.infinity,
          height: step,
          child: OverflowBox(
            minWidth: 0,
            minHeight: 0,
            maxHeight: diameter,
            child: Container(
              width: diameter,
              height: diameter,
              alignment: Alignment.center,
              decoration: selected
                  ? const BoxDecoration(
                      shape: BoxShape.circle,
                      color: Kit.accent,
                    )
                  : null,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  show ? letter : (step > 8 ? '·' : ''),
                  style: Kit.caption.copyWith(
                    height: 1,
                    fontWeight: FontWeight.w600,
                    color: selected ? Kit.white : Kit.accent,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        onTapUp: (event) => select(event.globalPosition),
        onVerticalDragStart: (event) => select(event.globalPosition),
        onVerticalDragUpdate: (event) =>
            select(event.globalPosition, dragging: true),
        child: ValueListenableBuilder(
          valueListenable: active,
          builder: (_, current, _) {
            final selected = letters.indexOf(current ?? '');
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < letters.length; i++)
                  marker(i, math.max(0, selected)),
              ],
            );
          },
        ),
      ),
    );
  }
}
