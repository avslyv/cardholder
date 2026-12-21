import 'package:material_ui/material_ui.dart';

import '../../data/cardholder_api.dart';
import '../../ui/theme.dart';
import 'card_emoji.dart' if (dart.library.js_interop) 'card_emoji_web.dart';

class _Glyph {
  const _Glyph(this.label, IconData this.icon) : emoji = null;
  const _Glyph.emoji(this.label, String this.emoji) : icon = null;

  final String label;
  final IconData? icon;
  final String? emoji;
}

extension CardSymbolView on CardSymbol {
  _Glyph get _details => switch (this) {
    CardSymbol.badge => const _Glyph('Бейдж', Icons.badge_outlined),
    CardSymbol.smile => const _Glyph(
      'Улыбка',
      Icons.sentiment_satisfied_alt_outlined,
    ),
    CardSymbol.happy => const _Glyph('Смайлик', Icons.emoji_emotions_rounded),
    CardSymbol.heart => const _Glyph('Сердце', Icons.favorite_border_rounded),
    CardSymbol.star => const _Glyph('Звезда', Icons.star_border_rounded),
    CardSymbol.work => const _Glyph('Портфель', Icons.work_outline_rounded),
    CardSymbol.camera => const _Glyph(
      'Фотоаппарат',
      Icons.photo_camera_outlined,
    ),
    CardSymbol.palette => const _Glyph('Краски', Icons.palette_outlined),
    CardSymbol.code => const _Glyph('Код', Icons.code_rounded),
    CardSymbol.music => const _Glyph('Музыка', Icons.music_note_rounded),
    CardSymbol.rocket => const _Glyph('Ракета', Icons.rocket_launch_outlined),
    CardSymbol.bolt => const _Glyph('Молния', Icons.bolt_rounded),
    CardSymbol.diamond => const _Glyph('Бриллиант', Icons.diamond_outlined),
    CardSymbol.fire => const _Glyph(
      'Огонь',
      Icons.local_fire_department_outlined,
    ),
    CardSymbol.trophy => const _Glyph('Кубок', Icons.emoji_events_outlined),
    CardSymbol.sun => const _Glyph('Солнце', Icons.light_mode_outlined),
    CardSymbol.moon => const _Glyph('Луна', Icons.dark_mode_outlined),
    CardSymbol.flower => const _Glyph('Цветок', Icons.local_florist_outlined),
    CardSymbol.leaf => const _Glyph('Лист', Icons.eco_outlined),
    CardSymbol.paw => const _Glyph('Лапка', Icons.pets_rounded),
    CardSymbol.school => const _Glyph('Образование', Icons.school_outlined),
    CardSymbol.book => const _Glyph('Книга', Icons.menu_book_outlined),
    CardSymbol.science => const _Glyph('Колба', Icons.science_outlined),
    CardSymbol.medicine => const _Glyph(
      'Аптечка',
      Icons.medical_services_outlined,
    ),
    CardSymbol.scales => const _Glyph('Весы', Icons.balance_rounded),
    CardSymbol.laptop => const _Glyph('Ноутбук', Icons.laptop_mac_outlined),
    CardSymbol.brush => const _Glyph('Кисть', Icons.brush_outlined),
    CardSymbol.mic => const _Glyph('Микрофон', Icons.mic_rounded),
    CardSymbol.headphones => const _Glyph('Наушники', Icons.headphones_rounded),
    CardSymbol.gamepad => const _Glyph(
      'Геймпад',
      Icons.sports_esports_outlined,
    ),
    CardSymbol.home => const _Glyph('Дом', Icons.home_outlined),
    CardSymbol.car => const _Glyph('Автомобиль', Icons.directions_car_outlined),
    CardSymbol.plane => const _Glyph('Самолёт', Icons.flight_rounded),
    CardSymbol.globe => const _Glyph('Глобус', Icons.public_rounded),
    CardSymbol.pin => const _Glyph('Метка на карте', Icons.place_outlined),
    CardSymbol.coffee => const _Glyph('Кофе', Icons.coffee_outlined),
    CardSymbol.restaurant => const _Glyph('Ресторан', Icons.restaurant_rounded),
    CardSymbol.fitness => const _Glyph('Гантель', Icons.fitness_center_rounded),
    CardSymbol.football => const _Glyph(
      'Футбольный мяч',
      Icons.sports_soccer_outlined,
    ),
    CardSymbol.bike => const _Glyph('Велосипед', Icons.directions_bike_rounded),
    CardSymbol.emojiSmile => const _Glyph.emoji('Добрая улыбка', '😊'),
    CardSymbol.emojiLaugh => const _Glyph.emoji('Смех до слёз', '😂'),
    CardSymbol.emojiLove => const _Glyph.emoji('Влюблённый смайлик', '😍'),
    CardSymbol.emojiCool => const _Glyph.emoji('Смайлик в очках', '😎'),
    CardSymbol.emojiParty => const _Glyph.emoji('Праздничный смайлик', '🥳'),
    CardSymbol.emojiHeart => const _Glyph.emoji('Красное сердце', '❤️'),
    CardSymbol.emojiStar => const _Glyph.emoji('Золотая звезда', '⭐'),
    CardSymbol.emojiFire => const _Glyph.emoji('Пламя', '🔥'),
    CardSymbol.emojiSparkles => const _Glyph.emoji('Блёстки', '✨'),
    CardSymbol.emojiRocket => const _Glyph.emoji('Взлёт ракеты', '🚀'),
    CardSymbol.emojiWave => const _Glyph.emoji('Приветствие', '👋'),
    CardSymbol.emojiLike => const _Glyph.emoji('Класс', '👍'),
    CardSymbol.emojiClap => const _Glyph.emoji('Аплодисменты', '👏'),
    CardSymbol.emojiHandshake => const _Glyph.emoji('Рукопожатие', '🤝'),
    CardSymbol.emojiMuscle => const _Glyph.emoji('Бицепс', '💪'),
    CardSymbol.emojiCat => const _Glyph.emoji('Кот', '🐱'),
    CardSymbol.emojiDog => const _Glyph.emoji('Собака', '🐶'),
    CardSymbol.emojiFox => const _Glyph.emoji('Лиса', '🦊'),
    CardSymbol.emojiPanda => const _Glyph.emoji('Панда', '🐼'),
    CardSymbol.emojiUnicorn => const _Glyph.emoji('Единорог', '🦄'),
    CardSymbol.emojiSun => const _Glyph.emoji('Солнышко', '☀️'),
    CardSymbol.emojiRainbow => const _Glyph.emoji('Радуга', '🌈'),
    CardSymbol.emojiClover => const _Glyph.emoji('Клевер', '🍀'),
    CardSymbol.emojiBlossom => const _Glyph.emoji('Сакура', '🌸'),
    CardSymbol.emojiSunflower => const _Glyph.emoji('Подсолнух', '🌻'),
    CardSymbol.emojiBriefcase => const _Glyph.emoji('Деловой портфель', '💼'),
    CardSymbol.emojiLaptop => const _Glyph.emoji('Компьютер', '💻'),
    CardSymbol.emojiBulb => const _Glyph.emoji('Лампочка', '💡'),
    CardSymbol.emojiTarget => const _Glyph.emoji('Мишень', '🎯'),
    CardSymbol.emojiCrown => const _Glyph.emoji('Корона', '👑'),
    CardSymbol.emojiArt => const _Glyph.emoji('Палитра красок', '🎨'),
    CardSymbol.emojiCamera => const _Glyph.emoji('Камера со вспышкой', '📸'),
    CardSymbol.emojiGuitar => const _Glyph.emoji('Гитара', '🎸'),
    CardSymbol.emojiGame => const _Glyph.emoji('Джойстик', '🎮'),
    CardSymbol.emojiBall => const _Glyph.emoji('Футбольный мяч', '⚽'),
    CardSymbol.emojiCoffee => const _Glyph.emoji('Чашка кофе', '☕'),
    CardSymbol.emojiPizza => const _Glyph.emoji('Пицца', '🍕'),
    CardSymbol.emojiCake => const _Glyph.emoji('Торт', '🎂'),
    CardSymbol.emojiDiamond => const _Glyph.emoji('Драгоценный камень', '💎'),
    CardSymbol.emojiGlobe => const _Glyph.emoji('Земля', '🌍'),
  };

  String get label => _details.label;
  bool get isEmoji => _details.emoji != null;

  Widget glyph(Color color, double size) {
    final details = _details;
    if (details.emoji case final emoji?) {
      return ExcludeSemantics(
        child: Center(
          widthFactor: 1,
          heightFactor: 1,
          child: emojiGlyph(emoji, size),
        ),
      );
    }
    if (this != CardSymbol.happy) {
      return Icon(details.icon, size: size, color: color);
    }
    return Stack(
      alignment: Alignment.center,
      children: [
        SizedBox.square(
          dimension: size * .72,
          child: const DecoratedBox(
            decoration: BoxDecoration(color: Kit.ink, shape: BoxShape.circle),
          ),
        ),
        Icon(details.icon, size: size, color: const Color(0xFFFFBF20)),
      ],
    );
  }
}
