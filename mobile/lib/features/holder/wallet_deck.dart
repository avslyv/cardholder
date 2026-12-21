import 'dart:math' as math;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/gestures.dart'
    show
        PointerDeviceKind,
        PointerScrollEvent,
        PointerScrollInertiaCancelEvent,
        PointerSignalEvent;
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/cardholder_api.dart';
import '../../data/user_activation_stub.dart'
    if (dart.library.js_interop) '../../data/user_activation_web.dart';
import '../../data/wallet_preferences.dart';
import '../../ui/theme.dart';
import 'card_face.dart';
import 'card_palette.dart';
import 'card_qr.dart';
import 'card_turn_sound.dart';
import 'wallet_pocket.dart';
import 'wallet_scroll.dart';

class WalletDeck extends StatefulWidget {
  const WalletDeck({
    super.key,
    required this.cards,
    required this.index,
    required this.onSelect,
    required this.onReorder,
    required this.onOpen,
    this.onSwipe,
    this.hint,
    this.showHelp = false,
    this.showContacts,
    this.texture = WalletTexture.smooth,
    this.soundEnabled = true,
  });

  final List<ContactCard> cards;
  final int index;
  final ValueChanged<int> onSelect;
  final ReorderCallback? onReorder;
  final bool? showContacts;
  final WalletTexture texture;
  final bool soundEnabled;
  final ValueChanged<ContactCard> onOpen;
  final VoidCallback? onSwipe;
  final String? hint;
  final bool showHelp;

  @override
  State<WalletDeck> createState() => _WalletDeckState();
}

enum _DeckMode { browsing, holding, moving, swapping }

class _WalletDeckState extends State<WalletDeck> with TickerProviderStateMixin {
  late final _position = AnimationController.unbounded(
    vsync: this,
    value: widget.index.toDouble(),
  );
  late final _lift = AnimationController(vsync: this);
  late final _shake = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 280),
  );
  final _moveFocus = FocusNode(skipTraversal: true);
  final _faceAnchor = GlobalKey();
  bool _showingQr = false;
  static const _faceInset = 14.0;
  static const _frontInset = 7.0;
  static const _inset = _faceInset - _frontInset;
  static const _pocketDepth = 44.0;
  static const _frontBottom = 10.0;
  // Lift the whole bottom edge above the highest point of the pocket.
  static const _overlap = WalletPocket.height + _frontBottom - _pocketDepth;
  static const _qrDistance = _overlap + 24;
  static const _swapThreshold = 48.0;
  static const _spring = SpringDescription(
    mass: 1,
    stiffness: 420,
    damping: 34,
  );

  double _drag = 0;
  bool _dragCancelled = false;
  double _verticalSign = 1;
  final _scroll = WalletScroll();
  CardTurnSound? _sound;
  bool _soundBlocked = false;
  ({int target, VoidCallback play})? _pendingSound;
  int _queuedTurns = 0;
  int? _scrollingTo;
  double _samplePosition = 0;
  double _vertical = 0;
  _DeckMode _mode = _DeckMode.browsing;
  int? _target;

  bool get _canReorder => widget.onReorder != null && widget.cards.length > 1;

  bool get _reordering =>
      _mode == _DeckMode.holding || _mode == _DeckMode.moving;

  @override
  void initState() {
    super.initState();
    _syncSound();
    _position.addListener(_soundAtLip);
  }

  void _syncSound() {
    if (widget.soundEnabled && widget.cards.length > 1) {
      _sound ??= CardTurnSound(
        onBlockedChanged: (blocked) => setState(() => _soundBlocked = blocked),
      );
    } else {
      _soundBlocked = false;
      _pendingSound = null;
      _sound?.dispose();
      _sound = null;
    }
  }

  void _cueSound(int next, double velocity) {
    final sound = _sound;
    if (sound == null) return;
    sound.activate();
    final instant = MediaQuery.disableAnimationsOf(context);
    final duration = _scrollingTo == null
        ? _turnDuration(next)
        : _scrollDuration;
    final forward = next > widget.index;
    void play() => sound.play(
      durationMs: instant ? 0 : duration.inMilliseconds,
      velocity: velocity,
      forward: forward,
    );
    if (instant) {
      play();
    } else {
      _pendingSound = (target: next, play: play);
      _soundAtLip();
    }
  }

  // Match the crest of the rustle to the fastest part of the slide. If the
  // finger already moved the card that far, start as soon as it is released.
  void _soundAtLip() {
    final turn = _pendingSound;
    if (turn == null || (_displayPosition - turn.target).abs() > .82) return;
    _pendingSound = null;
    turn.play();
  }

  @override
  void didUpdateWidget(WalletDeck oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncSound();
    final visible = ModalRoute.isCurrentOf(context) != false;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final reset = widget.cards != oldWidget.cards || !visible;
    if (reset) _scroll.reset();
    if (reset || reduceMotion) {
      _pendingSound = null;
      _queuedTurns = 0;
      _scrollingTo = null;
      final keepMoving =
          _mode == _DeckMode.moving &&
          widget.onReorder != null &&
          visible &&
          widget.cards.length > 1 &&
          widget.cards[widget.index].id == oldWidget.cards[oldWidget.index].id;
      if (!keepMoving) _mode = _DeckMode.browsing;
      _target = null;
      _drag = 0;
      _shake.reset();
      _lift.value = keepMoving && !reduceMotion ? 1 : 0;
      _position.value = widget.index.toDouble();
    } else if (widget.index != oldWidget.index) {
      _shake.reset();
      if (widget.index == _scrollingTo) {
        // Each card seats fully before the next one starts moving. Slow down
        // towards the end so the last cards are easy to distinguish.
        _position
            .animateTo(
              widget.index.toDouble(),
              duration: _scrollDuration,
              curve: const Interval(0, .88),
            )
            .then((_) {
              if (!mounted || _scrollingTo == null) return;
              _scrollingTo = null;
              _advanceScroll();
            });
      } else {
        _queuedTurns = 0;
        _scrollingTo = null;
        _turnTo(widget.index);
      }
    }
  }

  @override
  void dispose() {
    _sound?.dispose();
    _scroll.reset();
    _moveFocus.dispose();
    _shake.dispose();
    _lift.dispose();
    _position.dispose();
    super.dispose();
  }

  Duration get _scrollDuration =>
      Duration(milliseconds: 210 - math.min(_queuedTurns.abs(), 3) * 24);

  Duration _turnDuration(int index) {
    final remaining = (_position.value - index).abs().clamp(0.0, 1.0);
    return Duration(milliseconds: (150 + 270 * remaining).round());
  }

  TickerFuture _turnTo(int index) =>
      _position.animateTo(index.toDouble(), duration: _turnDuration(index));

  void _returnCard() {
    _drag = 0;
    final home = widget.index.toDouble();
    if (_position.value != home) {
      _position.animateWith(
        ScrollSpringSimulation(_spring, _position.value, home, 0),
      );
    }
  }

  void _step(int delta, {bool swipe = false, double velocity = 0}) {
    final next = widget.index + delta;
    _drag = 0;
    final pastEnd = next < 0 || next >= widget.cards.length;
    if (delta == 0 || pastEnd) {
      if (swipe) _returnCard();
      if (pastEnd && !_reordering && !MediaQuery.disableAnimationsOf(context)) {
        _shake.forward(from: 0);
      }
      return;
    }
    if (hasUserActivation) HapticFeedback.selectionClick();
    if (_reordering) {
      if (_mode == _DeckMode.holding) _enableArrows();
      widget.onReorder?.call(widget.index, next);
    } else {
      _cueSound(next, velocity);
      if (swipe) widget.onSwipe?.call();
      widget.onSelect(next);
    }
  }

  void _stopScroll() {
    _pendingSound = null;
    _scroll.reset();
    _queuedTurns = 0;
    _scrollingTo = null;
  }

  // During trackpad momentum, advance with the samples. If they stop,
  // the deck and counter stay on the last frame until the idle check.
  double get _displayPosition => _scrollingTo != null && _scroll.trackingGlide
      ? _samplePosition
      : _position.value;

  void _brakeScroll() {
    final target = _scrollingTo;
    final visible = _displayPosition.round();
    _stopScroll();
    if (target == null) return;
    _position.value = visible.toDouble();
    if (visible != target) widget.onSelect(visible);
  }

  void _queueScroll(int turns) {
    if (turns == 0) return;
    final index = _scrollingTo ?? widget.index;
    final limit = WalletScroll.maxTurns;
    final requested = (_queuedTurns + turns).clamp(-limit, limit);
    _queuedTurns = requested.clamp(-index, widget.cards.length - 1 - index);
    if (_scrollingTo != null) return;
    if (_queuedTurns == 0) {
      _step(turns.sign, swipe: true);
    } else {
      _advanceScroll();
    }
  }

  void _advanceScroll() {
    if (_queuedTurns == 0) return;
    final step = MediaQuery.disableAnimationsOf(context)
        ? _queuedTurns
        : _queuedTurns.sign;
    _queuedTurns -= step;
    _scrollingTo = widget.index + step;
    _step(step, swipe: true);
  }

  void _onPointerSignal(PointerSignalEvent event) {
    if (event is PointerScrollInertiaCancelEvent) {
      _brakeScroll();
      return;
    }
    if (event is! PointerScrollEvent || widget.cards.length < 2) return;
    final delta = event.scrollDelta;
    if (delta == Offset.zero) {
      _brakeScroll();
      return;
    }
    if (delta.dy == 0) return;
    // Claim even the inertial tail and attempts past either end, so the list
    // under the wallet doesn't start scrolling halfway through a gesture.
    WidgetsBinding.instance.pointerSignalResolver.register(event, (_) {
      if (_mode != _DeckMode.browsing || _showingQr || _drag != 0) return;
      if (delta.dy.abs() < delta.dx.abs()) return;

      // Even a small reversal brakes the remaining turns.
      if (_queuedTurns * delta.dy < 0) _queuedTurns = 0;
      _samplePosition = _position.value;
      _queueScroll(
        _scroll.add(
          delta.dy,
          event.timeStamp,
          onInterrupted: kIsWeb || event.kind == PointerDeviceKind.trackpad
              ? _brakeScroll
              : null,
        ),
      );
    });
  }

  void _startSwipe(DragStartDetails details) {
    _stopScroll();
    // Native trackpads report content motion, opposite to the scroll delta.
    _verticalSign = details.kind == PointerDeviceKind.trackpad ? -1 : 1;
    _shake.reset();
    _dragCancelled = false;
    _drag = 0;
    _position.stop();
  }

  // Both axes use positive distances and velocities for the next card.
  void _swipeBy(double delta, double extent) {
    _drag += delta;
    if (_reordering || MediaQuery.disableAnimationsOf(context)) return;
    _position.value = (_position.value + delta / extent).clamp(
      math.max(0.0, widget.index - 1.0),
      math.min(widget.cards.length - 1.0, widget.index + 1.0),
    );
  }

  void _cancelSwipe() {
    if (!_reordering && !_position.isAnimating) _returnCard();
  }

  void _settle(double velocity, {bool trackpad = false}) {
    if (_dragCancelled) {
      _returnCard();
      return;
    }
    final movement = _drag.abs() > 34
        ? _drag
        : velocity.abs() > 220
        ? velocity
        : 0;
    if (trackpad && movement != 0) {
      final turns = WalletScroll.turnsFor(_drag.abs(), velocity.abs());
      _queueScroll(movement.sign.toInt() * turns);
    } else {
      _step(movement.sign.toInt(), swipe: true, velocity: velocity);
    }
  }

  void _pickUp({bool held = true}) {
    _stopScroll();
    _shake.reset();
    _position.value = widget.index.toDouble();
    _drag = 0;
    _vertical = 0;
    setState(() => _mode = held ? _DeckMode.holding : _DeckMode.moving);
    _moveFocus.requestFocus();
    if (hasUserActivation) HapticFeedback.lightImpact();
    if (!MediaQuery.disableAnimationsOf(context)) {
      _lift.animateWith(ScrollSpringSimulation(_spring, _lift.value, 1, 0));
    }
  }

  void _moveHeldCard(Offset offset, double width) {
    if (_mode != _DeckMode.holding) return;
    _drag = offset.dx;
    final delta = (-offset.dx / width).clamp(-.24, .24);
    final neighbor = widget.index + delta.sign.toInt();
    final valid = neighbor >= 0 && neighbor < widget.cards.length;
    final target = valid && _drag.abs() > _swapThreshold ? neighbor : null;
    if (target != _target) {
      if (target != null && hasUserActivation) HapticFeedback.selectionClick();
      setState(() => _target = target);
    }
    if (!MediaQuery.disableAnimationsOf(context)) {
      _vertical = offset.dy.clamp(-2.0, 14.0);
      _position.value = widget.index + (valid ? delta : 0.0);
    }
  }

  void _enableArrows() {
    setState(() {
      _mode = _DeckMode.moving;
      _target = null;
      _vertical = 0;
      _position.value = widget.index.toDouble();
    });
  }

  void _finishMove({int? swapWith}) {
    _moveFocus.unfocus();
    setState(() {
      _mode = swapWith == null ? _DeckMode.browsing : _DeckMode.swapping;
      _target = null;
    });
    if (!_lift.isDismissed) {
      _lift.animateWith(ScrollSpringSimulation(_spring, _lift.value, 0, 0));
    }
    if (swapWith == null) {
      _returnCard();
      return;
    }
    // A lateral drag brings the neighbouring card into the current slot.
    void swap() {
      widget.onReorder?.call(swapWith, widget.index);
      setState(() => _mode = _DeckMode.browsing);
      _returnCard();
    }

    if (MediaQuery.disableAnimationsOf(context)) {
      swap();
    } else {
      _turnTo(swapWith).then((_) => swap());
    }
  }

  void _release() {
    if (_mode != _DeckMode.holding) return;
    if (_drag.abs() <= _swapThreshold) {
      _enableArrows();
    } else {
      _finishMove(swapWith: _target);
    }
  }

  KeyEventResult _moveKey(FocusNode node, KeyEvent event) {
    if (!_reordering || event is KeyUpEvent) return KeyEventResult.ignored;
    if (event.logicalKey == LogicalKeyboardKey.arrowLeft) {
      _step(-1);
    } else if (event.logicalKey == LogicalKeyboardKey.arrowRight) {
      _step(1);
    } else if (node.hasPrimaryFocus &&
        event.logicalKey == LogicalKeyboardKey.enter) {
      _finishMove();
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  void _tapCard() {
    _stopScroll();
    if (_reordering) {
      _finishMove();
    } else {
      widget.onOpen(widget.cards[widget.index]);
    }
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final hint = _reordering || widget.hint != null
        ? ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Center(child: _hint()),
          )
        : const SizedBox(width: double.infinity);
    final deck = IgnorePointer(
      ignoring: _mode == _DeckMode.swapping,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              const faceTop = 32.0;
              // Keep the backing flush with the glass rim, without moving
              // the top edge behind the cards.
              final backInset = widget.texture == WalletTexture.glass
                  ? WalletPocket.baseInset
                  : 0.0;
              final width = math.min(constraints.maxWidth, 456.0);
              final faceWidth = math.max(1.0, width - 2 * _faceInset);

              final lines = widget.cards.fold<int>(
                0,
                (count, card) => math.max(
                  count,
                  CardFace.contactLines(card.fields, widget.showContacts),
                ),
              );
              final faceHeight = CardFace.height(
                context,
                faceWidth,
                lines,
                inWallet: true,
              );
              final pocket = SizedBox(
                width: width,
                height: faceTop + faceHeight + _pocketDepth,
                child: GestureDetector(
                  key: const Key('wallet-deck'),
                  behavior: HitTestBehavior.opaque,
                  excludeFromSemantics: true,
                  onTap: _tapCard,
                  onLongPressStart: _canReorder ? (_) => _pickUp() : null,
                  onLongPressMoveUpdate: (event) =>
                      _moveHeldCard(event.offsetFromOrigin, faceWidth),
                  onLongPressEnd: (_) => _release(),
                  onLongPressCancel: () {
                    if (_mode == _DeckMode.holding) _finishMove();
                  },
                  onHorizontalDragStart: _startSwipe,
                  onHorizontalDragUpdate: (event) =>
                      _swipeBy(-event.delta.dx, faceWidth),
                  onHorizontalDragEnd: (event) =>
                      _settle(-event.velocity.pixelsPerSecond.dx),
                  onHorizontalDragCancel: _cancelSwipe,
                  child: Stack(
                    fit: StackFit.expand,
                    clipBehavior: Clip.none,
                    children: [
                      Positioned(
                        left: _frontInset,
                        right: _frontInset,
                        bottom: _frontBottom + backInset,
                        height: 118 - backInset,
                        child: const _PocketBack(),
                      ),
                      // The clip ends inside the opaque pocket, above its
                      // rounded bottom corners. Cards cannot escape underneath.
                      Positioned.fill(
                        bottom: _pocketDepth,
                        child: ClipRect(
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(
                              _faceInset,
                              faceTop,
                              _faceInset,
                              0,
                            ),
                            child: AnimatedBuilder(
                              key: _faceAnchor,
                              animation: Listenable.merge([
                                _position,
                                _lift,
                                _shake,
                              ]),
                              builder: (context, _) =>
                                  _faces(Size(faceWidth, faceHeight)),
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        left: _frontInset,
                        right: _frontInset,
                        bottom: _frontBottom,
                        height: WalletPocket.height,
                        child: IgnorePointer(
                          key: const Key('wallet-lip'),
                          child: RepaintBoundary(child: _pocket(reduceMotion)),
                        ),
                      ),
                    ],
                  ),
                ),
              );
              // Touch drags on the controls still scroll the page. A trackpad
              // can turn cards anywhere over the wallet, including the counter.
              final vertical = widget.cards.length > 1 && !_reordering;
              Widget verticalSwipes(Widget child, {bool controls = false}) =>
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    excludeFromSemantics: true,
                    supportedDevices: controls
                        ? const {PointerDeviceKind.trackpad}
                        : null,
                    onVerticalDragStart: vertical ? _startSwipe : null,
                    onVerticalDragUpdate: vertical
                        ? (event) => _swipeBy(
                            _verticalSign * event.delta.dy,
                            faceHeight - _overlap,
                          )
                        : null,
                    onVerticalDragEnd: vertical
                        ? (event) => _settle(
                            _verticalSign * event.velocity.pixelsPerSecond.dy,
                            trackpad: _verticalSign < 0,
                          )
                        : null,
                    onVerticalDragCancel: vertical ? _cancelSwipe : null,
                    child: child,
                  );
              return Listener(
                onPointerDown: (_) => _brakeScroll(),
                onPointerPanZoomStart: (_) => _brakeScroll(),
                onPointerSignal: _onPointerSignal,
                // Flutter sends dragEnd even for a cancelled, accepted drag.
                onPointerCancel: (_) => _dragCancelled = true,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    verticalSwipes(pocket),
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 26,
                      height: 48,
                      child: Focus(
                        focusNode: _moveFocus,
                        onKeyEvent: _moveKey,
                        child: verticalSwipes(
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            child: _navigation(width - 32),
                          ),
                          controls: true,
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
          if (reduceMotion)
            hint
          else
            AnimatedSize(
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOut,
              alignment: Alignment.topCenter,
              child: hint,
            ),
        ],
      ),
    );
    return TapRegion(
      onTapOutside: _mode == _DeckMode.moving ? (_) => _finishMove() : null,
      child: deck,
    );
  }

  Widget _hint() {
    if (_target case final index?) {
      return Semantics(
        liveRegion: true,
        child: Text(
          'Поменять местами · ${widget.cards[index].fields.displayName}',
          textAlign: TextAlign.center,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: Kit.small.copyWith(color: Kit.accent),
        ),
      );
    }
    if (_reordering) {
      return Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        children: [
          Text(
            'Выберите место стрелками',
            style: Kit.small.copyWith(color: Kit.graphite),
            textAlign: TextAlign.center,
          ),
          TextButton.icon(
            onPressed: _finishMove,
            icon: const Icon(Icons.check_rounded, size: 20),
            label: const Text('Готово'),
          ),
        ],
      );
    }
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 360),
      child: Text(
        widget.hint!,
        style: Kit.small.copyWith(color: Kit.secondary),
        textAlign: TextAlign.center,
      ),
    );
  }

  void _showHelp() {
    _stopScroll();
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        constraints: const BoxConstraints(maxWidth: Kit.pageWidth),
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
        title: const Text('Как управлять стопкой'),
        content: const Text(
          'Листайте вбок или нажимайте стрелки. Проведите по визитке вниз, чтобы увидеть следующую, или вверх, чтобы вернуть предыдущую.\n\n'
          'Наведите курсор на стопку и прокрутите вниз или вверх колёсиком мыши или двумя пальцами на тачпаде. Быстрый взмах перелистнёт несколько визиток. Чтобы остановиться на нужной визитке, снова положите два пальца на тачпад.\n\n'
          'Нажмите на визитку, чтобы открыть её.\n\n'
          'Нажмите значок QR-кода слева от стрелок, чтобы перевернуть визитку и поделиться контактом.\n\n'
          'Удерживайте визитку, затем переместите её стрелками и нажмите «Готово».\n\n'
          'Чтобы поменять соседние визитки местами, удерживайте одну из них и сдвиньте вбок.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Понятно'),
          ),
        ],
      ),
    );
  }

  // The last card stands alone. All earlier cards are fully inside the pocket.
  bool _showsPrevious(int index) =>
      index > 0 && index < widget.cards.length - 1;

  void _showQr() {
    _stopScroll();
    final card = widget.cards[widget.index];
    final hasPrevious = _showsPrevious(widget.index);
    // Finish any ongoing swipe before lifting the selected card.
    _position.value = widget.index.toDouble();
    _shake.reset();
    showCardQr(
      context,
      card,
      anchor: _faceAnchor,
      front: CardFace(card: card, showContacts: widget.showContacts),
      onFlight: (active) {
        if (mounted) setState(() => _showingQr = active);
      },
      pocket: (
        distance: _qrDistance,
        frame: (face, lift) => ClipPath(
          clipBehavior: lift == 1 ? Clip.none : Clip.antiAlias,
          clipper: _PocketClipper(
            inset: _inset,
            hasPrevious: hasPrevious,
            overlap: _overlap - lift * _qrDistance,
          ),
          child: DecoratedBox(decoration: _shadow(22 * lift), child: face),
        ),
      ),
    );
  }

  Widget _navigation(double width) {
    final showHelp = widget.showHelp && !_reordering;
    final unlock = _soundBlocked && !_reordering;
    final both = showHelp && unlock;
    final controls = Row(
      children: [
        if (!_reordering)
          IconButton(
            tooltip: 'Показать QR-код',
            onPressed: _showQr,
            style: IconButton.styleFrom(minimumSize: const Size.square(48)),
            icon: const Icon(Icons.qr_code_rounded, color: Kit.white),
          ),
        // Balance the two trailing buttons without crowding the counter.
        if (both) SizedBox(width: (width - 340).clamp(0, 48)),
        Expanded(child: _controls()),
        if (unlock)
          IconButton(
            tooltip: 'Включить звук перелистывания',
            onPressed: _sound?.activate,
            enableFeedback: false,
            style: IconButton.styleFrom(minimumSize: const Size.square(48)),
            icon: const Icon(Icons.volume_off_rounded, color: Colors.white70),
          ),
        if (showHelp)
          IconButton(
            tooltip: 'Как управлять стопкой',
            onPressed: _showHelp,
            style: IconButton.styleFrom(minimumSize: const Size.square(48)),
            icon: const Icon(Icons.help_outline_rounded, color: Colors.white70),
          )
        else if (!_reordering && !unlock)
          const SizedBox(width: 48),
      ],
    );
    // At 320 logical pixels, shrink the whole row instead of just the count.
    if (both && width < 320) {
      return FittedBox(
        fit: BoxFit.scaleDown,
        child: SizedBox(width: 320, height: 48, child: controls),
      );
    }
    return controls;
  }

  bool get _solidArrows =>
      widget.texture != WalletTexture.smooth &&
      widget.texture != WalletTexture.glass;

  Widget _counter(int index) => Text(
    '${index + 1} из ${widget.cards.length}',
    style: Kit.action.copyWith(
      color: Kit.white,
      fontFeatures: const [FontFeature.tabularFigures()],
    ),
  );

  Widget _controls() => Row(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      if (widget.cards.length > 1)
        _DeckArrow(
          tooltip: _reordering ? 'Переместить влево' : 'Предыдущая визитка',
          moving: _reordering,
          solid: _solidArrows,
          icon: Icons.chevron_left_rounded,
          enabled: widget.index > 0,
          onPressed: () => _step(-1),
        ),
      Flexible(
        child: Container(
          constraints: const BoxConstraints(minWidth: 100),
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Semantics(
            liveRegion: true,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: _scrollingTo == null
                  ? _counter(widget.index)
                  : AnimatedBuilder(
                      animation: _position,
                      builder: (_, _) => _counter(_displayPosition.round()),
                    ),
            ),
          ),
        ),
      ),
      if (widget.cards.length > 1)
        _DeckArrow(
          tooltip: _reordering ? 'Переместить вправо' : 'Следующая визитка',
          moving: _reordering,
          solid: _solidArrows,
          icon: Icons.chevron_right_rounded,
          enabled: widget.index + 1 < widget.cards.length,
          onPressed: () => _step(1),
        ),
    ],
  );

  BoxDecoration _shadow(double elevation) => BoxDecoration(
    borderRadius: Kit.card,
    boxShadow: [
      BoxShadow(
        color: const Color(0x350E1628),
        offset: Offset(0, 3 + elevation * .18),
        blurRadius: 8 + elevation * .25,
      ),
    ],
  );

  // The lower index is always in front. Decreasing the position pulls that
  // same card out of the pocket, including midway through a gesture.
  ({int front, int behind, double progress}) get _turn {
    final position = _displayPosition.clamp(0.0, widget.cards.length - 1.0);
    final front = position.floor();
    return (front: front, behind: position.ceil(), progress: position - front);
  }

  Widget _pocket(bool reduceMotion) {
    if (widget.texture != WalletTexture.glass) {
      return WalletPocket(texture: widget.texture);
    }
    Color tint(int index) => CardPalette.forCard(widget.cards[index]).base;
    if (reduceMotion) {
      return WalletPocket(texture: widget.texture, tint: tint(widget.index));
    }
    return AnimatedBuilder(
      animation: _position,
      builder: (context, _) {
        final turn = _turn;
        final blend = const Interval(
          .48,
          .82,
          curve: Curves.easeInOut,
        ).transform(turn.progress);
        return WalletPocket(
          texture: widget.texture,
          tint: Color.lerp(tint(turn.front), tint(turn.behind), blend)!,
        );
      },
    );
  }

  Widget _face(int index, double tilt) {
    final active = index == widget.index;
    return ExcludeSemantics(
      excluding: !active,
      child: Semantics(
        onLongPress: _canReorder && !_reordering
            ? () => _pickUp(held: false)
            : null,
        customSemanticsActions: !_canReorder
            ? null
            : {
                if (index > 0)
                  const CustomSemanticsAction(
                    label: 'Поменять местами с предыдущей визиткой',
                  ): () =>
                      widget.onReorder?.call(index - 1, index),
                if (index + 1 < widget.cards.length)
                  const CustomSemanticsAction(
                    label: 'Поменять местами со следующей визиткой',
                  ): () =>
                      widget.onReorder?.call(index + 1, index),
              },
        child: CardFace(
          card: widget.cards[index],
          tilt: tilt,
          showContacts: widget.showContacts,
          onOpen: active ? _tapCard : null,
        ),
      ),
    );
  }

  Widget _faces(Size size) {
    final (:front, :behind, :progress) = _turn;
    final moving = front != behind;
    final last = widget.cards.length - 1;
    final lip = WalletPocket.lip(size.width + 2 * _inset);
    final tucked = size.height - _overlap + lip.y - _peek;
    final slide = Curves.easeInOutSine.transform(progress);
    final lean = math.sin(math.pi * progress);
    final lift = (22 - _vertical) * _lift.value;
    final t = _shake.value;
    final shake = 6 * (1 - t) * math.sin(4 * math.pi * t);

    Widget layer(int index, double y, double angle, {bool edge = false}) {
      final card = widget.cards[index];
      final active = index == widget.index;
      final elevation = active ? lift : 0.0;
      final dx = (active ? shake : 0.0) - (index == front ? 4 * lean : 0.0);
      final tilt = (index == front ? 1 : -1) * lean * .7;
      return Transform(
        key: ValueKey(card.id),
        transform: _placement(size.width, dx, y - elevation, angle),
        child: DecoratedBox(
          decoration: _shadow(elevation),
          child: RepaintBoundary(
            child: edge
                ? IgnorePointer(child: CardEdge(card: card))
                : _face(index, tilt),
          ),
        ),
      );
    }

    // Only the two cards crossing the lip need a full face. Neighbours slide
    // into and out of view in the same paint order as the stack.
    final reveal = const Interval(
      .26,
      .92,
      curve: Curves.easeInOut,
    ).transform(progress);
    final sink = const Interval(
      .5,
      .95,
      curve: Curves.easeInOut,
    ).transform(progress);
    Widget next(int index, double depth, {required bool edge}) =>
        layer(index, -10 * depth, -.016 * depth, edge: edge);
    return Stack(
      fit: StackFit.expand,
      clipBehavior: Clip.none,
      children: [
        if (moving && behind < last && reveal > 0)
          next(behind + 1, reveal, edge: true),
        if (front < last) next(front + 1, 1 - slide, edge: !moving),
        if (!_showingQr)
          layer(
            front,
            (tucked + (front + 1 == last ? _sinkDistance : 0)) * slide,
            lip.angle * slide - .024 * lean,
          ),
        if (_showsPrevious(front) && sink < 1)
          layer(
            front - 1,
            tucked + _sinkDistance * sink,
            lip.angle,
            edge: true,
          ),
      ],
    );
  }
}

// Distances above and below the slanted lip, including space for the shadow.
const _peek = 8.0;
const _sinkDistance = _peek + 15;

Matrix4 _placement(double width, double x, double y, double angle) =>
    Matrix4.identity()
      ..translateByDouble(width / 2 + x, y, 0, 1)
      ..rotateZ(angle)
      ..translateByDouble(-width / 2, 0, 0, 1);

class _DeckArrow extends StatelessWidget {
  const _DeckArrow({
    required this.tooltip,
    required this.icon,
    required this.moving,
    required this.solid,
    required this.enabled,
    required this.onPressed,
  });

  final String tooltip;
  final IconData icon;
  final bool moving;
  final bool solid;
  final bool enabled;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => GestureDetector(
    // Give pointer feedback without advertising a disabled button as enabled.
    excludeFromSemantics: true,
    behavior: HitTestBehavior.opaque,
    onTap: !enabled && !moving ? onPressed : null,
    child: IconButton.filled(
      tooltip: tooltip,
      enableFeedback: false,
      onPressed: enabled ? onPressed : null,
      style: IconButton.styleFrom(
        foregroundColor: Kit.white,
        backgroundColor: moving
            ? Kit.accent
            : solid
            ? const Color(0xFF424548)
            : const Color(0x24FFFFFF),
        disabledForegroundColor: const Color(0x80FFFFFF),
        disabledBackgroundColor: solid
            ? const Color(0xFF373A3E)
            : const Color(0x0FFFFFFF),
        tapTargetSize: MaterialTapTargetSize.padded,
        visualDensity: VisualDensity.standard,
      ),
      icon: Icon(icon),
    ),
  );
}

class _PocketBack extends StatelessWidget {
  const _PocketBack();

  @override
  Widget build(BuildContext context) => const DecoratedBox(
    decoration: BoxDecoration(
      color: Kit.ink,
      borderRadius: Kit.sheet,
      boxShadow: Kit.lowShadow,
    ),
  );
}

class _PocketClipper extends CustomClipper<Path> {
  const _PocketClipper({
    required this.inset,
    required this.overlap,
    required this.hasPrevious,
  });
  final bool hasPrevious;
  final double inset;
  final double overlap;

  @override
  Path getClip(Size size) {
    final width = size.width + 2 * inset;
    final pocket = pocketShape(Size(width, WalletPocket.height));
    // The flying face is in the dialog overlay, above the entire deck.
    // Cut out the visible edge in front of it as well as the pocket itself.
    if (hasPrevious) {
      final lip = WalletPocket.lip(width);
      final transform = _placement(size.width, 0, lip.y - _peek, lip.angle);
      final edge = Path()..addRRect(Kit.card.toRRect(Offset.zero & size));
      pocket.addPath(edge.transform(transform.storage), Offset(inset, 0));
    }
    return Path.combine(
      PathOperation.difference,
      Path()..addRect((Offset.zero & size).inflate(32)), // include the shadow
      pocket.shift(Offset(-inset, size.height - overlap)),
    );
  }

  @override
  bool shouldReclip(_PocketClipper old) =>
      old.inset != inset ||
      old.overlap != overlap ||
      old.hasPrevious != hasPrevious;
}
