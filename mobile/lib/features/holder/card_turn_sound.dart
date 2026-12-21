import 'dart:math';

import 'package:clock/clock.dart';

import '../../data/card_audio.dart'
    if (dart.library.js_interop) '../../data/card_audio_web.dart';

/// One sound per card, with a shorter stroke for the inertial part of a flick.
class CardTurnSound {
  CardTurnSound({void Function(bool)? onBlockedChanged})
    : _audio = CardAudio(onBlockedChanged: onBlockedChanged) {
    _audio.prepare([
      for (final stroke in ['slide', 'flick'])
        for (var i = 1; i <= _variants; i++) 'assets/sounds/$stroke$i.wav',
    ]).ignore();
  }

  static const _variants = 4;
  final CardAudio _audio;
  final _random = Random();
  late int _variant = _random.nextInt(_variants);
  DateTime? _lastTurn;

  void activate() => _audio.activate();

  void play({
    required int durationMs,
    required double velocity,
    required bool forward,
  }) {
    final now = clock.now();
    final gap = _lastTurn == null
        ? 1000
        : now.difference(_lastTurn!).inMilliseconds;
    if (gap >= 0 && gap < 100) return;
    _lastTurn = now;

    // Avoid identical neighbours. Let the sound slow down with the deck
    // without pitching a long sample up an octave for the fastest turns.
    _variant = 1 + (_variant + _random.nextInt(_variants - 1)) % _variants;
    final quick = durationMs < 260 || gap < 245;
    final stroke = quick ? 'flick' : 'slide';
    final speed = (velocity.abs() / 1800).clamp(0.0, 1.0);
    final pace = quick ? (200 - durationMs) / 800 : (390 - durationMs) / 1300;
    final rate =
        .94 +
        pace.clamp(-.04, .08) +
        .025 * speed +
        (forward ? 0 : .02) +
        _random.nextDouble() * .025;

    // Let closely spaced strokes recede, even if the gesture is forceful.
    final recovery = ((gap - 100) / 340).clamp(0.0, 1.0);
    final volume =
        (.23 + .025 * speed + _random.nextDouble() * .015) *
        (.42 + .58 * recovery);
    _audio.play('assets/sounds/$stroke$_variant.wav', volume, rate).ignore();
  }

  void dispose() => _audio.dispose().ignore();
}
