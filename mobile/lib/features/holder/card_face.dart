import 'dart:math' as math;
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../data/cardholder_api.dart';
import '../../ui/theme.dart';
import 'card_palette.dart';
import 'card_photo.dart';
import 'card_symbol.dart';
import 'face_pattern.dart';

BoxDecoration _surface(CardPalette palette) => BoxDecoration(
  gradient: palette.gradient,
  borderRadius: Kit.card,
  border:
      palette.outline ?? Border.all(color: Colors.white.withValues(alpha: .30)),
);

/// Paint the same artwork at full size without loading a hidden portrait or
/// exposing the neighbouring contact's text and actions.
class CardEdge extends StatelessWidget {
  const CardEdge({super.key, required this.card});

  final ContactCard card;

  @override
  Widget build(BuildContext context) {
    final palette = CardPalette.forCard(card);
    return ClipRRect(
      borderRadius: Kit.card,
      child: DecoratedBox(
        decoration: _surface(palette),
        child: CustomPaint(
          painter: FacePattern.design(card.fields.design, palette.ink),
        ),
      ),
    );
  }
}

class CardFace extends StatelessWidget {
  const CardFace({
    super.key,
    required this.card,
    this.onOpen,
    this.draft,
    this.showContacts,
    this.tilt = 0,
  });

  final ContactCard card;
  final Uint8List? draft;
  final bool? showContacts;
  final double tilt;
  final VoidCallback? onOpen;

  static int contactLines(CardFields fields, [bool? showContacts]) =>
      !(showContacts ?? fields.design.showContacts)
      ? 0
      : (fields.phone.isNotEmpty ? 1 : 0) + (fields.email.isNotEmpty ? 1 : 0);

  static int _nameLines(BuildContext context) =>
      MediaQuery.textScalerOf(context).scale(16) > 20 ? 2 : 1;

  // Cards in a deck share one height, including during a swipe. Leave the
  // bottom clear for the sloped pocket, even with enlarged system text.
  static double height(
    BuildContext context,
    double width,
    int lines, {
    bool inWallet = false,
  }) {
    final compact = width < 310;
    final scaler = MediaQuery.textScalerOf(context);
    final content =
        (compact ? 38 : 46) +
        scaler.scale(compact ? 18 : 22) *
            Kit.heading.height! *
            _nameLines(context) +
        scaler.scale(14) * Kit.small.height! * (1 + lines) +
        (lines == 0 ? 0 : 10);
    final natural = inWallet
        ? ((width + 28) * .52).clamp(140.0, 228.0)
        : (width * .5).clamp(128.0, 200.0);
    return math.max(natural, content.ceilToDouble() + (inWallet ? 64 : 20));
  }

  @override
  Widget build(BuildContext context) {
    final palette = CardPalette.forCard(card);
    final fields = card.fields;
    final text = palette.ink;
    final secondary = Kit.small.copyWith(color: text);
    return Material(
      color: palette.base,
      borderRadius: Kit.card,
      clipBehavior: Clip.antiAlias,
      child: Semantics(
        button: onOpen != null,
        child: InkWell(
          onTap: onOpen,
          highlightColor: palette.ink.withValues(alpha: .08),
          splashFactory: NoSplash.splashFactory,
          child: Ink(
            decoration: _surface(palette),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final compact = constraints.maxWidth < 310;
                return CustomPaint(
                  painter: FacePattern.design(fields.design, text, tilt: tilt),
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      compact ? 14 : 20,
                      compact ? 12 : 16,
                      12,
                      0,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          height: compact ? 26 : 30,
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              fields.design.icon.glyph(text, compact ? 18 : 22),
                              const Spacer(),
                              CardPhoto(
                                card,
                                draft: draft,
                                size: compact ? 26 : 30,
                                fallback: const SizedBox.shrink(),
                              ),
                            ],
                          ),
                        ),
                        Text(
                          fields.displayName.isEmpty
                              ? (fields.isCompany
                                    ? 'Название компании'
                                    : 'Имя и фамилия')
                              : fields.displayName,
                          maxLines: _nameLines(context),
                          overflow: TextOverflow.ellipsis,
                          style: Kit.heading.copyWith(
                            color: text,
                            fontSize: compact ? 18 : 22,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (card.organizationLine.isNotEmpty)
                          Text(
                            card.organizationLine,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: secondary,
                          ),
                        if (contactLines(fields, showContacts) > 0) ...[
                          const SizedBox(height: 10),
                          if (fields.phone.isNotEmpty)
                            _contact(
                              Icons.phone_outlined,
                              fields.phone,
                              secondary,
                            ),
                          if (fields.email.isNotEmpty)
                            _contact(
                              Icons.mail_outline_rounded,
                              fields.email,
                              secondary,
                            ),
                        ],
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _contact(IconData icon, String value, TextStyle style) => Row(
    children: [
      Icon(icon, size: 15, color: style.color),
      const SizedBox(width: 6),
      Expanded(
        child: Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: style,
        ),
      ),
    ],
  );
}
