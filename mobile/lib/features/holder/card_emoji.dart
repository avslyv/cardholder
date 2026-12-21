import 'package:flutter/widgets.dart';

Widget emojiGlyph(String emoji, double size) => SizedBox.square(
  dimension: size,
  child: FittedBox(
    child: Text(
      emoji,
      textScaler: TextScaler.noScaling,
      style: TextStyle(
        inherit: false,
        fontFamily: 'Apple Color Emoji',
        fontFamilyFallback: const ['Noto Color Emoji', 'Segoe UI Emoji'],
        fontSize: size,
        height: 1,
      ),
    ),
  ),
);
