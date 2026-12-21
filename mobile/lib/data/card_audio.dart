import 'package:flutter/services.dart';

class CardAudio {
  CardAudio({void Function(bool)? onBlockedChanged});

  static const _channel = OptionalMethodChannel('kartholder/card_audio');
  // When the layout switches between phone and desktop the new deck can
  // mount in the same frame, just before the old deck is disposed.
  static int _clients = 0;

  Future<void> prepare(List<String> assets) async {
    if (++_clients == 1) await _channel.invokeMethod<void>('prepare', assets);
  }

  void activate() {}

  Future<void> play(String asset, double volume, double rate) =>
      _channel.invokeMethod<void>('play', {
        'asset': asset,
        'volume': volume,
        'rate': rate,
      });

  Future<void> dispose() async {
    if (--_clients == 0) await _channel.invokeMethod<void>('dispose');
  }
}
