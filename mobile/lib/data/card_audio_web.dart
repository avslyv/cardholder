import 'dart:js_interop';

import 'package:flutter/services.dart';
import 'package:web/web.dart' as web;

import 'user_activation_web.dart';

class CardAudio {
  CardAudio({this.onBlockedChanged});

  final void Function(bool)? onBlockedChanged;
  final _buffers = <String, Future<web.AudioBuffer>>{};
  web.AudioContext? _context;
  Future<void>? _resuming;
  bool _blocked = false;
  late final _unlock = ((web.Event event) {
    if (event.isTrusted) _resume();
  }).toJS;

  Future<void> prepare(List<String> assets) async {
    // Decode before the first turn, without starting an audio output.
    final decoder = web.OfflineAudioContext(1.toJS, 1, 24000);
    for (final asset in assets) {
      _buffers[asset] = rootBundle.load(asset).then((bytes) {
        // decodeAudioData takes ownership of its buffer.
        final data = bytes.buffer.asUint8List().sublist(
          bytes.offsetInBytes,
          bytes.offsetInBytes + bytes.lengthInBytes,
        );
        return decoder.decodeAudioData(data.buffer.toJS).toDart;
      });
    }
    await Future.wait(_buffers.values);
  }

  web.AudioContext _createContext() {
    final context = web.AudioContext();
    // Some browsers start the output asynchronously, even when permitted.
    context.onstatechange = ((web.Event _) {
      if (context.state == 'running') _setBlocked(false);
    }).toJS;
    return context;
  }

  // A reload clears userActivation even on sites allowed to play audio.
  // Only the actual output state tells us whether a click is necessary.
  void activate() {
    try {
      final context = _context ??= _createContext();
      if (context.state == 'running') {
        _setBlocked(false);
      } else if (context.state == 'suspended' && !hasUserActivation) {
        _setBlocked(true);
      } else {
        _resume();
      }
    } catch (_) {
      // The wallet still works when the browser blocks audio.
    }
  }

  void _resume() {
    final context = _context;
    if (context == null) return;
    _resuming = context.resume().toDart;
    _resuming!.ignore();
  }

  void _setBlocked(bool value) {
    if (_blocked == value) return;
    _blocked = value;
    // Capture the first interaction anywhere on the page, including clicks
    // outside the deck. A blocked wheel event must never be replayed.
    for (final type in ['click', 'keydown']) {
      if (value) {
        web.window.addEventListener(type, _unlock, true.toJS);
      } else {
        web.window.removeEventListener(type, _unlock, true.toJS);
      }
    }
    if (_context != null) onBlockedChanged?.call(value);
  }

  Future<void> play(String asset, double volume, double rate) async {
    final sample = _buffers[asset];
    final context = _context;
    if (sample == null || context == null || _blocked) return;
    // Allow a few frames for the first sample and the output to be ready,
    // without waiting for the other seven samples or a later user gesture.
    Future<web.AudioBuffer> ready() async {
      if (context.state != 'running') await _resuming;
      return sample;
    }

    final buffer = await ready().timeout(const Duration(milliseconds: 60));
    if (_context == null || context.state != 'running') return;
    final source = context.createBufferSource()..buffer = buffer;
    source.playbackRate.value = rate;
    final gain = context.createGain();
    gain.gain.value = volume;
    source.connect(gain);
    gain.connect(context.destination);
    source.start();
  }

  Future<void> dispose() async {
    _buffers.clear();
    final context = _context;
    _context = null;
    context?.onstatechange = null;
    _setBlocked(false);
    await context?.close().toDart;
  }
}
