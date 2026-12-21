import 'package:material_ui/material_ui.dart';

import '../../data/cardholder_api.dart';
import '../../ui/theme.dart';

class CardPalette {
  const CardPalette(this.name, this.base, this.end, this.ink);

  final String name;
  final Color base;
  final Color end;
  final Color ink;

  static const presets = [
    CardPalette('Серебристый', Color(0xFFE6E9F1), Color(0xFFCFD5E3), Kit.ink),
    CardPalette('Красный', Color(0xFFD9002B), Color(0xFFA70026), Kit.white),
    CardPalette('Графитовый', Color(0xFF343B4D), Color(0xFF222939), Kit.white),
    CardPalette('Песочный', Color(0xFFE6DFD7), Color(0xFFCFC4B4), Kit.ink),
    CardPalette('Синий', Color(0xFF2655CC), Color(0xFF193A99), Kit.white),
    CardPalette('Мятный', Color(0xFFA0E5CE), Color(0xFF74CBB6), Kit.ink),
    CardPalette('Зелёный', Color(0xFF106854), Color(0xFF07493F), Kit.white),
    CardPalette('Лавандовый', Color(0xFFCEBFFF), Color(0xFFAF99F6), Kit.ink),
    CardPalette('Розовый', Color(0xFFFFB8D0), Color(0xFFF08FB1), Kit.ink),
    CardPalette('Медовый', Color(0xFFFFD16C), Color(0xFFF7AA46), Kit.ink),
  ];

  static String hex(Color color) =>
      '#${color.toARGB32().toRadixString(16).substring(2).toUpperCase()}';

  static String colorOf(ContactCard card) {
    final hex = card.fields.design.color.toUpperCase();
    if (hex.isEmpty) {
      // Preserve the four original colors for cards created before customization.
      final seed =
          int.tryParse(card.id.substring(card.id.length - 1), radix: 16) ?? 0;
      return CardPalette.hex(presets[seed % 4].base);
    }
    return hex;
  }

  factory CardPalette.forCard(ContactCard card) =>
      CardPalette.fromHex(colorOf(card));

  factory CardPalette.fromHex(String hex) {
    for (final preset in presets) {
      if (CardPalette.hex(preset.base) == hex) return preset;
    }
    final rgb = int.tryParse(hex.substring(1), radix: 16);
    if (rgb == null) return presets.first;
    final base = Color(0xFF000000 | rgb);
    // Shade away from the text luminance to maintain contrast across the face.
    final luminance = base.computeLuminance();
    final dark = luminance < .18;
    return CardPalette(
      'Свой цвет',
      base,
      Color.lerp(base, dark ? Colors.black : Kit.white, .13)!,
      dark
          ? Kit.white
          : luminance < .26
          ? Colors.black
          : Kit.ink,
    );
  }

  Border? get outline =>
      base.computeLuminance() > .85 ? Border.all(color: Kit.stroke) : null;

  LinearGradient get gradient => LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [base, end],
  );
}
