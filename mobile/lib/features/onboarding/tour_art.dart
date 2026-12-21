import 'package:material_ui/material_ui.dart';

import '../../data/cardholder_api.dart';
import '../../ui/theme.dart';
import '../holder/card_face.dart';
import '../holder/card_palette.dart';
import '../holder/face_pattern.dart';

/// Fixed-size illustrations using the same faces as the wallet. The examples
/// have no photo or actions and never enter the signed-in user's collection.
class TourArt extends StatelessWidget {
  const TourArt._(this.layers);
  final List<Widget> layers;

  static const _person = ContactCard(
    id: 'example-person',
    fields: CardFields(
      fullName: 'Алиса Морозова',
      position: 'Арт-директор',
      company: 'Форма',
      email: 'alisa@forma.example',
      design: CardDesign(
        icon: CardSymbol.palette,
        color: '#D9002B',
        pattern: CardPattern.sparkles,
        showContacts: true,
      ),
    ),
  );

  static const _company = ContactCard(
    id: 'example-company',
    fields: CardFields(
      kind: CardKind.company,
      company: 'Студия Маяк',
      design: CardDesign(
        icon: CardSymbol.work,
        color: '#343B4D',
        pattern: CardPattern.waves,
      ),
    ),
  );

  static const add = TourArt._([
    _Face(_company, angle: -.15, offset: Offset(-10, -14), back: true),
    _Face(_person, angle: .045, offset: Offset(6, 12)),
    _Badge(Icons.add_rounded, color: Kit.accent),
  ]);

  static const stacks = TourArt._([
    _Face(_person, angle: -.22, offset: Offset(-20, -14), back: true),
    _Face(
      ContactCard(
        id: 'example-work',
        fields: CardFields(
          design: CardDesign(color: '#A0E5CE', pattern: CardPattern.rings),
        ),
      ),
      angle: .18,
      offset: Offset(22, -9),
      back: true,
    ),
    _Face(_company, angle: -.04, offset: Offset(0, 24)),
    _Badge(Icons.star_rounded, color: Color(0xFFFFBF20)),
  ]);

  static const share = TourArt._([
    _Face(_person, angle: -.1, offset: Offset(-20, -12)),
    Positioned(
      right: 16,
      bottom: 6,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: Kit.white,
          borderRadius: Kit.card,
          boxShadow: Kit.lowShadow,
        ),
        child: Padding(
          padding: EdgeInsets.all(6),
          child: Icon(Icons.qr_code_2_rounded, size: 98, color: Kit.ink),
        ),
      ),
    ),
  ]);

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: MediaQuery.withNoTextScaling(
      child: FittedBox(
        child: SizedBox(
          width: 360,
          height: 236,
          child: Stack(alignment: Alignment.center, children: layers),
        ),
      ),
    ),
  );
}

class _Face extends StatelessWidget {
  const _Face(
    this.card, {
    required this.angle,
    required this.offset,
    this.back = false,
  });
  final ContactCard card;
  final double angle;
  final Offset offset;
  final bool back;

  @override
  Widget build(BuildContext context) => Transform.translate(
    offset: offset,
    child: Transform.rotate(
      angle: angle,
      child: Container(
        width: 264,
        height: 146,
        decoration: const BoxDecoration(
          borderRadius: Kit.card,
          boxShadow: Kit.lowShadow,
        ),
        child: back ? _back() : CardFace(card: card),
      ),
    ),
  );

  Widget _back() {
    final palette = CardPalette.forCard(card);
    return ClipRRect(
      borderRadius: Kit.card,
      child: DecoratedBox(
        decoration: BoxDecoration(gradient: palette.gradient),
        child: CustomPaint(
          painter: FacePattern(card.fields.design.pattern, palette.ink),
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge(this.icon, {required this.color});
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) => Positioned(
    bottom: 12,
    right: 26,
    child: Container(
      padding: const EdgeInsets.all(9),
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        color: Kit.white,
        boxShadow: Kit.lowShadow,
      ),
      child: Icon(icon, size: 40, color: color),
    ),
  );
}
