import 'package:material_ui/material_ui.dart';

import '../../data/cardholder_api.dart';
import '../../ui/theme.dart';
import 'card_palette.dart';
import 'card_photo.dart';

class ContactAvatar extends StatelessWidget {
  const ContactAvatar(this.card, {super.key, this.size = 40});

  final ContactCard card;
  final double size;

  static final _quotedName = RegExp(r'''[«"„“‘']([^»"“”’']+)[»"“”’']''');
  static final _companyPrefix = RegExp(
    r'^(?:ооо|ао|пао|ип|кофейня|веломастерская|студия|ветклиника|'
    r'мастерская|фонд|сервис|кинотеатр|бюро)\s+',
    caseSensitive: false,
  );
  static final _letterOrDigit = RegExp(r'[\p{L}\p{Nd}]', unicode: true);

  static String? _firstInitial(String name) =>
      name.characters.where(_letterOrDigit.hasMatch).firstOrNull;

  String get _initials {
    final name = card.fields.displayName.trim();
    if (card.fields.isCompany) {
      final brand =
          _quotedName.firstMatch(name)?[1] ??
          name.replaceFirst(_companyPrefix, '');
      return (_firstInitial(brand) ?? _firstInitial(name) ?? '?').toUpperCase();
    }
    return name
        .split(RegExp(r'\s+'))
        .where((word) => word.isNotEmpty)
        .take(2)
        .map((word) => word.characters.first.toUpperCase())
        .join();
  }

  @override
  Widget build(BuildContext context) {
    final palette = CardPalette.forCard(card);
    return CardPhoto(
      card,
      size: size,
      fallback: ExcludeSemantics(
        child: Container(
          width: size,
          height: size,
          alignment: Alignment.center,
          padding: EdgeInsets.all(size * .12),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: palette.gradient,
            border: palette.outline,
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              _initials,
              style: Kit.heading.copyWith(
                fontSize: size * .36,
                color: palette.ink,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
