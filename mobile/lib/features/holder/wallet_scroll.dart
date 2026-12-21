import 'dart:async';
import 'dart:math' as math;

/// Converts a stream of browser wheel events into individual card turns.
class WalletScroll {
  static const maxTurns = 6;
  static const _threshold = 12.0;
  Timer? _idle;
  Duration? _lastTime;
  double _travel = 0;
  double _peak = 0;
  double _low = double.infinity;
  double _velocity = 0;
  int _sent = 0;
  int _samples = 0;
  bool _slowing = false;

  bool get trackingGlide => _slowing && _sent > 1;

  // Project a short part of the flick. Limit the bonus so a small, sharp
  // movement (or a single wheel notch) still selects exactly one card.
  static int turnsFor(double distance, double pixelsPerSecond) {
    final projected =
        distance + math.min(distance * .5, pixelsPerSecond * .036);
    return (1 + ((projected - 50) / 200).floor()).clamp(1, maxTurns);
  }

  void reset() {
    _idle?.cancel();
    _lastTime = null;
    _travel = 0;
    _peak = 0;
    _low = double.infinity;
    _velocity = 0;
    _sent = 0;
    _samples = 0;
    _slowing = false;
  }

  int add(double delta, Duration time, {void Function()? onInterrupted}) {
    final amount = delta.abs();
    if (_travel * delta < 0) reset();
    if (_sent > 0) {
      // A new flick can accelerate before the previous glide has ended.
      if (amount <= _peak * .6) _low = math.min(_low, amount);
      if (amount >= math.max(_low + 3, _low * 1.6)) reset();
    }
    final elapsed = _lastTime == null ? null : time - _lastTime!;
    _lastTime = time;
    // Some browsers deliver samples 50–70 ms apart even within one glide.
    final sparse = elapsed == null
        ? amount < _threshold
        : elapsed > const Duration(milliseconds: 24);
    _idle?.cancel();
    _samples++;
    // A browser may simply stop delivering wheel events when fingers
    // return. Distinguish that cutoff from a single tick or a gentle tail.
    _slowing =
        onInterrupted != null && _samples >= 3 && amount > 3 && amount < _peak;
    _idle = Timer(Duration(milliseconds: sparse ? 96 : 48), () {
      if (trackingGlide) onInterrupted?.call();
      reset();
    });

    _peak = math.max(_peak, amount);
    // Keep tracking the inertial tail for a new flick, without letting it
    // accumulate into another turn after the user lifts their fingers.
    if (_sent > 0 && amount <= math.max(3, _peak * .16)) return 0;
    _travel += delta;
    if (elapsed != null && elapsed.inMilliseconds >= 4) {
      _velocity = math.max(
        _velocity,
        amount * 1000000 / elapsed.inMicroseconds,
      );
    }
    if (_travel.abs() < _threshold) return 0;
    final turns = turnsFor(_travel.abs(), _velocity);
    final extra = turns - _sent;
    _sent = turns;
    return extra * delta.sign.toInt();
  }
}
