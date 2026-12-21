import 'dart:math' as math;

import 'package:flutter/rendering.dart' show RenderAbstractViewport;
import 'package:material_ui/material_ui.dart';
import 'package:qr/qr.dart';

import '../../data/cardholder_api.dart';
import '../../data/contact_links.dart';
import '../../data/contact_qr.dart';
import '../../data/demo_seed.dart';
import '../../ui/shared.dart';
import '../../ui/theme.dart';
import 'card_palette.dart';
import 'card_symbol.dart';
import 'contact_services.dart';
import 'contact_widgets.dart';
import 'face_pattern.dart';

const _liftEnd = .32;
const _lift = Interval(0, _liftEnd, curve: Curves.easeInOut);
const _turn = Interval(_liftEnd, 1);

typedef QrPocket = ({
  double distance,
  Widget Function(Widget face, double lift) frame,
});

const _margin = EdgeInsets.all(16);
const _expand = Interval(0, .62, curve: Curves.easeInOut);
const _headerTurn = Interval(.28, 1, curve: Curves.easeInOut);

/// Open directly over the current tab, even when the wallet is empty.
Future<void> showPersonalQr(BuildContext context, ContactCard card) =>
    showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Закрыть QR-код',
      barrierColor: Kit.ink,
      transitionDuration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 150),
      pageBuilder: (_, _, _) =>
          SafeArea(child: Center(child: _QrBack(card, personal: true))),
    );

/// Lift the wallet card or expand the contact header before turning it over.
Future<void> showCardQr(
  BuildContext context,
  ContactCard card, {
  required GlobalKey anchor,
  required Widget front,
  required ValueChanged<bool> onFlight,
  QrPocket? pocket,
  bool personal = false,
}) {
  final reduced = MediaQuery.disableAnimationsOf(context);
  final route = RawDialogRoute<void>(
    barrierDismissible: true,
    barrierLabel: 'Закрыть QR-код',
    barrierColor: reduced ? Kit.ink : Colors.transparent,
    transitionDuration: reduced
        ? Duration.zero
        : Duration(milliseconds: pocket == null ? 560 : 580),
    pageBuilder: (_, _, _) => _QrBack(card, personal: personal),
    transitionBuilder: (context, animation, _, child) {
      final dialog = SafeArea(child: Center(child: child));
      if (reduced) return dialog;
      final screen = Offset.zero & MediaQuery.sizeOf(context);
      // Re-read the source on the way back in case the screen rotated.
      final box = anchor.currentContext?.findRenderObject();
      final origin = _globalRect(box);
      final bounds = pocket == null
          ? _globalRect(RenderAbstractViewport.maybeOf(box)) ?? screen
          : screen;
      if (origin == null || !bounds.overlaps(origin)) {
        // The header can be scrolled away, or the wallet replaced on resize.
        return FadeTransition(opacity: animation, child: _shaded(1, dialog));
      }

      final progress = pocket == null
          ? animation.value
          : _turn.transform(animation.value);
      final turn = (pocket == null ? _headerTurn : Curves.easeInOut).transform(
        progress,
      );
      final back = turn >= .5;
      final Offset offset;
      final Widget face;
      final expand = pocket == null ? _expand.transform(progress) : 0.0;
      if (pocket == null) {
        final center = MediaQuery.paddingOf(context).deflateRect(screen).center;
        offset = (origin.center - center) * (1 - expand);
        face = _headerFace(origin.size, expand, back, front, child);
      } else {
        // A short desktop window scales the entire wallet down. Keep the
        // original layout and scale the face, pocket cutout and lift together.
        final size = (box as RenderBox).size;
        final scale = origin.width / size.width;
        final lift = _lift.transform(animation.value);
        final start = origin.center - screen.center;
        // Stay high as the near corner swings forward over the sloped lip.
        final y =
            (start.dy - pocket.distance * lift * scale) * (1 - turn * turn);
        offset = Offset(
          start.dx * (1 - turn),
          y - 28 * math.sin(math.pi * turn),
        );
        face = back
            ? dialog
            : Transform.scale(
                scale: scale,
                child: _frontAtSize(size, pocket.frame(front, lift)),
              );
      }

      // Swap sides edge-on. The code is never drawn mirrored.
      final angle = math.pi * (back ? turn - 1 : turn);
      final flip = IgnorePointer(
        ignoring: !animation.isCompleted,
        child: ExcludeSemantics(
          excluding: !animation.isCompleted,
          child: Transform.translate(
            offset: offset,
            child: Transform(
              alignment: Alignment.center,
              transform: Matrix4.identity()
                ..setEntry(3, 2, pocket == null ? .00065 : .0012)
                ..rotateY(angle)
                ..scaleByDouble(1, pocket != null && back ? turn : 1, 1, 1),
              child: face,
            ),
          ),
        ),
      );
      final shade = Interval(
        0,
        pocket == null ? .52 : .32,
        curve: Curves.easeOut,
      ).transform(progress);
      // A scrolled header starts partly behind the app bar.
      if (pocket == null && bounds.intersect(origin) != origin) {
        return _shaded(
          shade,
          ClipRect(
            clipper: _HeaderClipper(Rect.lerp(bounds, screen, expand)!),
            child: flip,
          ),
        );
      }
      return _shaded(shade, flip);
    },
  );
  final closed = Navigator.of(context, rootNavigator: true).push(route);
  if (!reduced) {
    onFlight(true);
    // Keep the source hidden until the reverse transition has finished.
    route.animation!.addStatusListener((status) {
      if (status == AnimationStatus.dismissed) onFlight(false);
    });
  }
  return closed;
}

Rect? _globalRect(RenderObject? object) {
  if (object is! RenderBox || !object.attached || !object.hasSize) return null;
  return Rect.fromPoints(
    object.localToGlobal(Offset.zero),
    object.localToGlobal(object.size.bottomRight(Offset.zero)),
  );
}

class _HeaderClipper extends CustomClipper<Rect> {
  const _HeaderClipper(this.bounds);
  final Rect bounds;

  @override
  Rect getClip(Size size) => bounds;

  @override
  bool shouldReclip(_HeaderClipper oldClipper) => bounds != oldClipper.bounds;
}

Widget _shaded(double opacity, Widget child) => Stack(
  fit: StackFit.expand,
  children: [
    IgnorePointer(
      child: ColoredBox(color: Kit.ink.withValues(alpha: opacity)),
    ),
    child,
  ],
);

Widget _frontAtSize(Size size, Widget front) => OverflowBox(
  minWidth: size.width,
  maxWidth: size.width,
  minHeight: size.height,
  maxHeight: size.height,
  child: Material(type: MaterialType.transparency, child: front),
);

// Lay out the real QR view even on the first frame. Its height depends on
// the name, selected fields, text scale and the available scrolling space.
Widget _headerFace(
  Size start,
  double expand,
  bool back,
  Widget front,
  Widget qr,
) => SafeArea(
  child: Center(
    child: Stack(
      clipBehavior: Clip.none,
      children: [
        Opacity(opacity: back ? 1 : 0, child: qr),
        if (!back)
          Positioned.fill(
            child: LayoutBuilder(
              builder: (_, constraints) {
                final target = constraints.deflate(_margin).biggest;
                final size = Size.lerp(start, target, expand)!;
                return _frontAtSize(
                  size,
                  ClipRRect(
                    borderRadius: BorderRadius.vertical(
                      bottom: Kit.sheet.bottomLeft * expand,
                    ),
                    child: front,
                  ),
                );
              },
            ),
          ),
      ],
    ),
  ),
);

extension on QrField {
  String get label => switch (this) {
    QrField.phone => 'Телефон',
    QrField.email => 'Почта',
    QrField.company => 'Компания',
    QrField.representative => 'Контактное лицо',
    QrField.position => 'Должность',
    QrField.url => 'Сайт',
    QrField.address => 'Адрес',
    QrField.birthday => 'День рождения',
    QrField.notes => 'Заметки',
    _ => service!.label,
  };
}

class _QrBack extends StatefulWidget {
  const _QrBack(this.card, {required this.personal});
  final ContactCard card;
  final bool personal;

  @override
  State<_QrBack> createState() => _QrBackState();
}

class _QrBackState extends State<_QrBack> {
  CardFields get fields => widget.card.fields;
  late final _links = fields.contactLinks;
  late final _available = QrField.values
      .where((field) => field.value(fields, _links).isNotEmpty)
      .toList();
  late Set<QrField> _selected = {
    QrField.phone,
    QrField.email,
    if (widget.personal) ...[
      QrField.company,
      QrField.representative,
      QrField.position,
      QrField.url,
      if (DemoSeed.hasProjectNote(widget.card)) QrField.notes,
    ],
  }.intersection(_available.toSet());
  late QrImage? _image = contactQrImage(fields, _selected);

  Future<void> _chooseFields() async {
    final draft = {..._selected};
    final result = await showModalBottomSheet<Set<QrField>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Kit.white,
      constraints: const BoxConstraints(maxWidth: 480),
      builder: (context) => SafeArea(
        top: false,
        child: StatefulBuilder(
          builder: (context, update) => Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 12, 12, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Expanded(
                            child: Text('Поля QR-кода', style: Kit.heading),
                          ),
                          IconButton(
                            tooltip: 'Отмена',
                            onPressed: () => Navigator.pop(context),
                            icon: const Icon(Icons.close_rounded),
                          ),
                        ],
                      ),
                      Text(
                        fields.isCompany
                            ? 'Название компании всегда в коде.'
                            : 'Имя всегда в коде.',
                        style: Kit.small.copyWith(color: Kit.secondary),
                      ),
                      const SizedBox(height: 12),
                      for (final field in _available)
                        SwitchListTile(
                          key: ValueKey(field),
                          contentPadding: EdgeInsets.zero,
                          title: Text(field.label, style: Kit.action),
                          subtitle: Text(
                            field == QrField.birthday
                                ? Birthday.display(fields.birthday)
                                : field.value(fields, _links),
                            maxLines: field == QrField.notes ? null : 3,
                            overflow: field == QrField.notes
                                ? TextOverflow.visible
                                : TextOverflow.ellipsis,
                            style: Kit.small.copyWith(color: Kit.secondary),
                          ),
                          value: draft.contains(field),
                          onChanged: (enabled) => update(() {
                            if (enabled) {
                              draft.add(field);
                            } else {
                              draft.remove(field);
                            }
                          }),
                        ),
                      if (_links.keys.any((s) => s.meta)) const MetaFootnote(),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                child: FilledButton(
                  onPressed: () => Navigator.pop(context, draft),
                  child: const Text('Применить'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (!mounted || result == null) return;
    setState(() {
      _selected = result;
      _image = contactQrImage(fields, result);
    });
  }

  Widget _header(Color ink) {
    final subtitle = [
      if (widget.personal && _selected.contains(QrField.position))
        fields.position,
      if (widget.personal && _selected.contains(QrField.company))
        fields.company,
    ].join(' · ');
    return Row(
      children: [
        if (widget.personal && widget.card.photoVersion != null)
          ContactAvatar(widget.card, size: 44)
        else
          fields.design.icon.glyph(ink, 24),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                fields.displayName,
                style: Kit.heading.copyWith(
                  color: ink,
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (subtitle.isNotEmpty)
                Text(
                  subtitle,
                  style: Kit.small.copyWith(color: ink),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
            ],
          ),
        ),
        IconButton(
          tooltip: 'Закрыть QR-код',
          color: ink,
          onPressed: () => Navigator.pop(context),
          icon: const Icon(Icons.close_rounded),
        ),
      ],
    );
  }

  Widget _code(QrImage image) {
    final maxSize = math.max(180.0, MediaQuery.sizeOf(context).height - 64);
    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxSize),
        child: AspectRatio(
          aspectRatio: 1,
          child: Semantics(
            image: true,
            label: 'QR-код визитки ${fields.displayName}',
            child: RepaintBoundary(
              child: CustomPaint(
                key: const Key('contact-qr'),
                painter: _QrPainter(image),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = CardPalette.forCard(widget.card);
    final image = _image;
    final ink = palette.ink;
    final summary = _selected.isEmpty
        ? (fields.isCompany ? 'Только название компании' : 'Только имя')
        : [
            fields.isCompany ? 'Название' : 'Имя',
            for (final field in _available)
              if (_selected.contains(field)) field.label,
          ].join(' · ');

    return SingleChildScrollView(
      padding: _margin,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: Material(
          borderRadius: Kit.sheet,
          clipBehavior: Clip.antiAlias,
          color: palette.base,
          child: DecoratedBox(
            decoration: BoxDecoration(gradient: palette.gradient),
            child: CustomPaint(
              painter: FacePattern.design(fields.design, ink),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _header(ink),
                    const SizedBox(height: 12),
                    if (image != null)
                      _code(image)
                    else
                      const ErrorNotice(
                        'Слишком много данных для QR-кода. Выберите меньше полей.',
                      ),
                    const SizedBox(height: 16),
                    Text(
                      summary,
                      textAlign: TextAlign.center,
                      style: Kit.small.copyWith(
                        color: ink,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    if (_selected.any(
                      (field) => field.service?.meta == true,
                    )) ...[
                      const SizedBox(height: 8),
                      MetaFootnote(color: ink),
                    ],
                    if (_available.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: Kit.white,
                          foregroundColor: Kit.ink,
                        ),
                        onPressed: _chooseFields,
                        icon: const Icon(Icons.tune_rounded, size: 20),
                        label: const Text(
                          'Выбрать поля',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _QrPainter extends CustomPainter {
  const _QrPainter(this.image);
  final QrImage image;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRRect(
      Kit.card.toRRect(Offset.zero & size),
      Paint()..color = Kit.white,
    );
    // Four clear modules on all sides. Hard edges avoid seams between squares.
    final unit = size.shortestSide / (image.moduleCount + 8);
    final ink = Paint()
      ..color = Colors.black
      ..isAntiAlias = false;
    for (var row = 0; row < image.moduleCount; row++) {
      for (var col = 0; col < image.moduleCount; col++) {
        if (image.isDark(row, col)) {
          canvas.drawRect(
            Rect.fromLTRB(
              (col + 4) * unit,
              (row + 4) * unit,
              (col + 5) * unit,
              (row + 5) * unit,
            ),
            ink,
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(_QrPainter oldDelegate) => oldDelegate.image != image;
}
