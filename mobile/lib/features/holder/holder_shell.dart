import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:clock/clock.dart';
import 'package:flutter/gestures.dart' show PointerScrollEvent;
import 'package:material_ui/material_ui.dart';

import '../../data/cardholder_api.dart';
import '../../data/demo_api.dart';
import 'vcard_export.dart';
import '../../data/wallet_gestures.dart';
import '../../data/wallet_preferences.dart';
import '../../ui/shared.dart';
import '../../ui/theme.dart';
import 'card_details.dart';
import 'card_editor.dart';
import 'card_list.dart';
import 'card_list_options.dart';
import 'card_search.dart';
import 'card_stacks.dart';
import 'stack_controller.dart';
import 'card_photo.dart';
import 'card_qr.dart';
import 'device_contacts_button.dart';
import 'profile.dart';
import 'wallet_deck.dart';
import 'smart_stacks.dart';
import 'duplicate_cards.dart';
import 'wallet_actions.dart';
import 'wallet_controller.dart';

// Keep the platform back gesture, but cover the wallet immediately on push.
class _CardDetailsRoute extends MaterialPageRoute<void> {
  _CardDetailsRoute({required super.builder});

  @override
  Duration get transitionDuration => Duration.zero;

  @override
  Duration get reverseTransitionDuration => Duration.zero;
}

class HolderShell extends StatefulWidget {
  const HolderShell({
    super.key,
    required this.api,
    required this.session,
    required this.demo,
    required this.onReplayTour,
    required this.onLogout,
    required this.onExpired,
  });

  final CardholderApi api;
  final Session session;
  final bool demo;
  final VoidCallback onReplayTour;
  final Future<void> Function() onLogout;
  final Future<void> Function() onExpired;

  @override
  State<HolderShell> createState() => _HolderShellState();
}

class _HolderShellState extends State<HolderShell> with WidgetsBindingObserver {
  static const _contentWidth = 1040.0;

  late final _walletState = WalletController(
    widget.api,
    widget.session,
    widget.demo,
    widget.onExpired,
  )..addListener(_collectionChanged);
  void _collectionChanged() => setState(_updateShown);
  ValueNotifier<List<ContactCard>> get _cardList => _walletState.contacts;
  ValueNotifier<ContactCard?> get _personal => _walletState.personal;
  StackController get _stacks => _walletState.stacks;
  WalletPreferences get _preferences => _walletState.preferences;
  bool get _ready => _walletState.ready;
  bool get _loading => _walletState.loading;
  String? get _loadError => _walletState.error;
  Future<void> _load() => _walletState.load();
  Future<T> _signedIn<T>(Future<T> Function() action) =>
      _walletState.signedIn(action);
  late final _gestures = WalletGestures(
    widget.session.email,
    demo: widget.demo,
  );
  bool _gesturesRestored = false;
  List<ContactCard> get _cards => _cardList.value;
  String? _stackId;
  Timer? _midnight;
  SmartStacks _smart = SmartStacks(const [], const [], clock.now());
  SmartStack? get _automatic => SmartStack.find(_stackId);
  CardStack? get _activeStack =>
      _smart.find(_stackId) ?? _stacks.find(_stackId);

  void _refreshDay() {
    _midnight?.cancel();
    final now = clock.now();
    _midnight = Timer(
      DateTime(now.year, now.month, now.day + 1).difference(now),
      () {
        _refreshDay();
        setState(_updateShown);
      },
    );
  }

  Set<String> get _starred => _stacks.favorites?.cardIds ?? const {};
  List<ContactCard> _shown = const [];

  // Keep the list instance stable while swiping. The deck resets its animation
  // whenever its card collection changes.
  void _updateShown() {
    _smart = _smart.updated(_cards, _preferences.recent, clock.now());
    final stack = _activeStack;
    if (stack == null) _stackId = null;
    if (stack == null) {
      _shown = _cards;
    } else if (_automatic != null) {
      _shown = _smart.cardsFor(stack);
    } else {
      _shown = _cards.where((card) => stack.cardIds.contains(card.id)).toList();
    }
    if (_shown.isEmpty) _searching = false;
  }

  void _selectStack(String? id) {
    setState(() {
      _stackId = id;
      if (_automatic != null) _selectedId = null;
      _listOptions = _automatic != null
          ? const CardListOptions()
          : _listOptions.clearFilters();
      _updateShown();
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  bool _backgrounded = false;
  CardListOptions _listOptions = const CardListOptions();
  String? _selectedId;
  final _scroll = ScrollController();
  int _tab = 0;
  bool _searching = false;
  bool _started = false;
  bool _exporting = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refreshDay();
    unawaited(_walletState.restore());
    _gestures.restore().then((_) {
      if (mounted) setState(() => _gesturesRestored = true);
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _midnight?.cancel();
    _walletState.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // A notification or a system dialog may cause inactive without hiding us.
    if (state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused) {
      _backgrounded = true;
    } else if (state == AppLifecycleState.resumed && _backgrounded) {
      _backgrounded = false;
      _refreshDay();
      if (_automatic == SmartStack.birthdays) setState(_updateShown);
      _walletState.resume();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _walletState.photos = PhotoScope.of(context);
    if (!_started) {
      _started = true;
      unawaited(_load());
    }
  }

  Future<void> _add({CardImport? importOnOpen, List<CardFields>? contacts}) async {
    if (_cards.isEmpty && (_loading || _loadError != null)) return;
    ScaffoldMessenger.of(context).clearSnackBars();
    String? lastId;
    await Navigator.of(context).push<ContactCard>(
      MaterialPageRoute(
        builder: (_) => CardEditor(
          importOnOpen: importOnOpen,
          initialContacts: contacts,
          onSave: (fields, original) async {
            final card = await _walletState.save(fields, original);
            lastId = card.id;
            return card;
          },
          onPhoto: _walletState.savePhoto,
        ),
      ),
    );
    if (!mounted ||
        lastId == null ||
        !_cards.any((card) => card.id == lastId)) {
      return;
    }
    setState(() {
      _searching = false;
      _stackId = null;
      _selectedId = lastId;
      _updateShown();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _scroll.hasClients) _scroll.jumpTo(0);
    });
  }

  Future<ContactCard> _savePersonal(CardFields fields, ContactCard? original) =>
      _walletState.save(fields, original, profile: true);

  Future<ContactCard> _savePersonalPhoto(
    ContactCard original,
    Uint8List? bytes,
  ) => _walletState.savePhoto(original, bytes, profile: true);

  Future<void> _editPersonal({bool showQr = false}) async {
    final original = _personal.value;
    final card = await Navigator.of(context).push<ContactCard>(
      MaterialPageRoute(
        builder: (_) => CardEditor(
          personal: true,
          card: original,
          onSave: _savePersonal,
          onPhoto: _savePersonalPhoto,
        ),
      ),
    );
    if (!mounted || !showQr || card == null) return;
    final current = _personal.value;
    if (current != null && current.id == card.id) {
      await showPersonalQr(context, current);
    }
  }

  Future<void> _showPersonal() async {
    if (_personal.value == null && _loadError != null) {
      await _load();
      if (!mounted || _loadError != null || _loading) return;
    }
    final card = _personal.value;
    if (card == null) {
      await _editPersonal(showQr: true);
    } else {
      await showPersonalQr(context, card);
    }
  }

  void _openPersonal() {
    Navigator.of(context).push<void>(
      _CardDetailsRoute(
        builder: (_) => ValueListenableBuilder(
          valueListenable: _personal,
          builder: (_, card, _) => card == null
              ? _removedCard()
              : CardDetails(
                  key: ValueKey(card.id),
                  card: card,
                  stacks: null,
                  onSave: _savePersonal,
                  onPhoto: _savePersonalPhoto,
                  onDelete: () => _walletState.delete(card.id, profile: true),
                ),
        ),
      ),
    );
  }

  Future<void> _exportAll() async {
    final snapshot = _cards;
    if (snapshot.isEmpty || _exporting) return;
    setState(() => _exporting = true);
    try {
      await exportContacts(context, snapshot);
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _open(ContactCard card) async {
    ScaffoldMessenger.of(context).clearSnackBars();
    setState(() {
      _selectedId = card.id;
      _preferences.opened(card.id);
      _updateShown();
    });
    await Navigator.of(context).push<void>(
      _CardDetailsRoute(
        builder: (_) => ValueListenableBuilder(
          valueListenable: _cardList,
          builder: (_, cards, _) =>
              _details(cards.where((item) => item.id == card.id).firstOrNull),
        ),
      ),
    );
  }

  Widget _removedCard() => Scaffold(
    appBar: const PageAppBar(title: Text('Визитка')),
    body: const Center(child: Text('Визитка удалена.')),
  );

  Widget _details(ContactCard? card) {
    if (card == null) return _removedCard();

    return CardDetails(
      card: card,
      colleagues: colleaguesOf(card, _cards),
      onOpen: _open,
      stacks: _stacks,
      onSave: _walletState.save,
      onPhoto: _walletState.savePhoto,
      onDelete: () async {
        final index = _shown.indexWhere((item) => item.id == card.id);
        await _walletState.delete(card.id);
        if (!mounted) return;
        setState(
          () => _selectedId = _shown.isEmpty
              ? null
              : _shown[index.clamp(0, _shown.length - 1)].id,
        );
      },
    );
  }

  void _duplicates() {
    ScaffoldMessenger.of(context).clearSnackBars();
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => DuplicateCards(cards: _cardList, onMerge: _merge),
      ),
    );
  }

  Future<void> _merge(
    ContactCard keep,
    ContactCard duplicate,
    CardFields fields,
  ) async {
    await _walletState.merge(keep, duplicate, fields);
    if (mounted) setState(() => _selectedId = keep.id);
  }

  void _closeSearch() => setState(() => _searching = false);

  Widget _searchButton(double width) {
    void open() => setState(() => _searching = true);
    const label = 'Поиск визиток';
    if (width < 760 || MediaQuery.textScalerOf(context).scale(16) > 21) {
      return IconButton(
        tooltip: label,
        onPressed: open,
        icon: const Icon(Icons.search_rounded, size: 26),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Tooltip(
        message: label,
        child: TextButton.icon(
          onPressed: open,
          style: TextButton.styleFrom(
            foregroundColor: Kit.secondary,
            backgroundColor: Kit.mist,
            minimumSize: const Size(188, 40),
            padding: const EdgeInsets.symmetric(horizontal: 14),
            shape: const RoundedRectangleBorder(borderRadius: Kit.control),
          ),
          icon: const Icon(Icons.search_rounded, size: 22),
          label: const Text(label),
        ),
      ),
    );
  }

  void _updateListOptions(CardListOptions options) =>
      setState(() => _listOptions = options);

  void _selectTab(int tab) {
    if (tab == 1) {
      _showPersonal();
      return;
    }
    if (tab == 0 && _tab == 0 && _scroll.hasClients) {
      if (MediaQuery.disableAnimationsOf(context)) {
        _scroll.jumpTo(0);
      } else {
        _scroll.animateTo(
          0,
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOutCubic,
        );
      }
    }
    setState(() {
      _tab = tab;
      _searching = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final canAdd = _cards.isNotEmpty || (!_loading && _loadError == null);
    final width = MediaQuery.sizeOf(context).width;
    final safeWidth = width - MediaQuery.paddingOf(context).horizontal;
    final split = safeWidth >= Kit.desktopWidth;
    final margin = split
        ? math.max(Kit.gutter(safeWidth), (safeWidth - _contentWidth) / 2)
        : 0.0;
    final title =
        width > 560 && MediaQuery.textScalerOf(context).scale(16) <= 21
        ? 'Добавить визитку'
        : null;
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: MediaQuery.sizeOf(context).height < 640 ? 56 : 64,
        centerTitle: false,
        titleSpacing: _searching || split ? 0 : (width < 400 ? 10 : 16),
        leadingWidth: margin + kToolbarHeight,
        leading: _searching
            ? Padding(
                padding: EdgeInsetsDirectional.only(start: margin),
                child: BackButton(onPressed: _closeSearch),
              )
            : null,
        title: _searching
            ? const Text('Поиск')
            : Padding(
                padding: EdgeInsetsDirectional.only(start: margin),
                child: Tooltip(
                  message: _tab == 0
                      ? 'Обновить визитки'
                      : 'Перейти к визиткам',
                  child: TextButton(
                    onPressed: _tab == 0
                        ? (_loading ? null : _load)
                        : () => _selectTab(0),
                    style: TextButton.styleFrom(
                      padding: EdgeInsets.zero,
                      shape: const RoundedRectangleBorder(
                        borderRadius: Kit.control,
                      ),
                    ),
                    child: const BrandTitle(),
                  ),
                ),
              ),
        actionsPadding: EdgeInsetsDirectional.only(
          end: split ? margin : (width < 400 ? 8 : 12),
        ),
        actions: _tab == 0
            ? [
                if (!_searching && _shown.isNotEmpty) _searchButton(width),
                if (!_searching && _cards.isNotEmpty)
                  IconButton(
                    tooltip: 'Сканировать QR-код',
                    onPressed: () => _add(importOnOpen: CardImport.qr),
                    icon: const Icon(Icons.qr_code_scanner_rounded),
                  ),
                const SizedBox(width: 4),
                if (title != null)
                  FilledButton.icon(
                    onPressed: canAdd ? _add : null,
                    icon: const Icon(Icons.add_rounded, size: 20),
                    label: Text(title),
                  )
                else
                  IconButton.filled(
                    tooltip: 'Добавить визитку',
                    onPressed: canAdd ? _add : null,
                    icon: Icon(
                      Icons.add_rounded,
                      color: canAdd ? Kit.white : null,
                    ),
                  ),
              ]
            : const [],
      ),
      bottomNavigationBar: Container(
        color: Kit.white,
        padding: EdgeInsets.symmetric(
          horizontal: split ? (safeWidth - Kit.pageWidth) / 2 : 0,
        ),
        foregroundDecoration: const BoxDecoration(
          border: Border(top: BorderSide(color: Kit.stroke, width: 0)),
        ),
        child: NavigationBar(
          selectedIndex: _tab,
          onDestinationSelected: _selectTab,
          destinations: [
            const NavigationDestination(
              icon: Icon(Icons.wallet_outlined),
              selectedIcon: Icon(Icons.wallet_rounded, color: Kit.accent),
              label: 'Визитки',
            ),
            NavigationDestination(
              key: const Key('my-card-qr'),
              enabled: !_loading || _personal.value != null,
              tooltip: _personal.value == null
                  ? 'Создать мою визитку'
                  : 'Показать мой QR-код',
              icon: const Icon(Icons.qr_code_2_rounded, color: Kit.accent),
              label: 'Мой QR',
            ),
            const NavigationDestination(
              icon: Icon(Icons.person_outline_rounded),
              selectedIcon: Icon(Icons.person_rounded, color: Kit.accent),
              label: 'Профиль',
            ),
          ],
        ),
      ),
      body: SafeArea(
        bottom: false,
        child: _tab == 2
            ? ProfileScreen(
                email: widget.session.email,
                texture: _preferences.texture,
                onTexture: (value) =>
                    setState(() => _preferences.selectTexture(value)),
                turnSound: _preferences.turnSound,
                onTurnSound: (enabled) =>
                    setState(() => _preferences.setTurnSound(enabled)),
                personalCard: _personal.value,
                onOpenPersonal: _openPersonal,
                onEditPersonal: _editPersonal,
                loading: _loading,
                onRetry: _loadError == null ? null : _load,
                onReplayTour: widget.onReplayTour,
                demo: widget.demo,
                persistence: switch (widget.api) {
                  DemoApi api => api.persistence,
                  _ => DemoPersistence.memory,
                },
                onCheckCode: () =>
                    _signedIn(() => widget.api.hasRecoveryCode(widget.session)),
                onIssueCode: (password, replace) => _signedIn(
                  () => widget.api.issueRecoveryCode(
                    widget.session,
                    password,
                    replace: replace,
                  ),
                ),
                onChangePassword: (password, next) => _signedIn(
                  () =>
                      widget.api.changePassword(widget.session, password, next),
                ),
                onLogout: widget.onLogout,
              )
            : _searching
            ? CardSearch(
                cards: _shown,
                stack: _activeStack,
                starred: _starred,
                options: _listOptions,
                onOptionsChanged: _updateListOptions,
                error: _loadError,
                onOpen: _open,
                onClose: _closeSearch,
                onSearchAll: () => setState(() {
                  _stackId = null;
                  _updateShown();
                }),
              )
            : _holderBody(),
      ),
    );
  }

  Widget _holderBody() {
    final selected = _shown.indexWhere((card) => card.id == _selectedId);
    final index = selected == -1 ? 0 : selected;
    return LayoutBuilder(
      builder: (context, constraints) {
        final gutter = Kit.gutter(constraints.maxWidth);
        final split = constraints.maxWidth >= Kit.desktopWidth;
        final short = constraints.maxHeight < 520;
        final header = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                if (short && _stacks.value.isNotEmpty)
                  Expanded(
                    child: StackBar(
                      smart: _smart.stacks,
                      stacks: _stacks,
                      selected: _activeStack,
                      onSelect: _selectStack,
                      compact: true,
                    ),
                  )
                else
                  const Expanded(child: PageHeading('Визитки')),
                if (_cards.isNotEmpty) ...[
                  WalletActions(
                    onExport: _loading || _exporting ? null : _exportAll,
                    onRefresh: _loading ? null : _load,
                    display: _preferences.display,
                    previous: _preferences.previous,
                    onDisplay: (mode) =>
                        setState(() => _preferences.select(mode)),
                    onDuplicates: _duplicates,
                  ),
                ],
              ],
            ),
            if (!short && _stacks.value.isNotEmpty) ...[
              const SizedBox(height: 8),
              StackBar(
                smart: _smart.stacks,
                stacks: _stacks,
                selected: _activeStack,
                onSelect: _selectStack,
              ),
            ],
            if (split || _shown.isEmpty) const SizedBox(height: 16),
            if (_loadError case final error?) ...[
              ErrorNotice(error),
              const SizedBox(height: 8),
              if (_cards.isEmpty)
                Align(
                  alignment: Alignment.centerLeft,
                  child: OutlinedButton(
                    onPressed: _load,
                    child: const Text('Повторить'),
                  ),
                ),
            ],
            if (_loading && _cards.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: LinearProgressIndicator(
                  semanticsLabel: 'Загрузка визиток',
                ),
              ),
            if (_shown.isEmpty && !_loading && _loadError == null)
              _activeStack == null ? _empty() : _emptyStack(_activeStack!),
          ],
        );
        final padding = EdgeInsets.fromLTRB(
          gutter,
          short ? 8 : (split ? 20 : 12),
          gutter,
          24,
        );
        final list = CardList(
          key: ValueKey(_stackId),
          cards: _shown,
          panelController: split ? _scroll : null,
          inStack: _stackId != null,
          starred: _starred,
          selectedId: _shown.isEmpty ? null : _shown[index].id,
          options: _listOptions,
          onOptionsChanged: _updateListOptions,
          onReorder: _automatic == null ? _moveCard : null,
          subtitle: _automatic == SmartStack.birthdays
              ? (card) => (_smart.birthdays[card.id]!.label, null)
              : null,
          onOpen: _open,
        );
        Widget refreshable(Widget child) => RefreshIndicator.adaptive(
          onRefresh: () async {
            if (!_loading) await _load();
          },
          child: child,
        );

        final separateList = split && _shown.isNotEmpty;
        final Widget body;
        if (separateList) {
          body = Padding(
            padding: padding,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                header,
                Expanded(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(flex: 11, child: _desktopWallet(index)),
                      Expanded(flex: 9, child: refreshable(list)),
                    ],
                  ),
                ),
              ],
            ),
          );
        } else {
          body = refreshable(
            CustomScrollView(
              key: const PageStorageKey('holder-scroll'),
              controller: _scroll,
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                SliverPadding(
                  padding: padding,
                  sliver: SliverMainAxisGroup(
                    slivers: [
                      SliverToBoxAdapter(child: header),
                      if (_shown.isNotEmpty) ...[
                        SliverToBoxAdapter(
                          child: Padding(
                            padding: EdgeInsets.only(bottom: short ? 8 : 12),
                            child: _wallet(index),
                          ),
                        ),
                        list,
                      ],
                    ],
                  ),
                ),
              ],
            ),
          );
        }
        final content = Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: _contentWidth + 2 * gutter),
            child: body,
          ),
        );
        if (!separateList) return content;
        // The deck and scrollable controls handle the wheel first.
        // Scrolling over the remaining space moves the contact rows.
        return Listener(
          behavior: HitTestBehavior.opaque,
          onPointerSignal: (event) {
            if (event is! PointerScrollEvent || event.scrollDelta.dy == 0) {
              return;
            }
            WidgetsBinding.instance.pointerSignalResolver.register(event, (_) {
              if (_scroll.hasClients) {
                _scroll.position.pointerScroll(event.scrollDelta.dy);
              }
            });
          },
          child: content,
        );
      },
    );
  }

  // Keep the controls reachable even in a short desktop window.
  Widget _desktopWallet(int index) => Padding(
    padding: const EdgeInsets.only(right: 24),
    child: LayoutBuilder(
      builder: (_, bounds) => FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.topCenter,
        child: SizedBox(width: bounds.maxWidth, child: _wallet(index)),
      ),
    ),
  );

  String? get _walletHint {
    if (_shown.length == 1) return 'Нажмите на визитку, чтобы открыть её.';
    if (!_gesturesRestored) return null;
    final hints = [
      if (!_gestures.knows(WalletGesture.swipe))
        'Листайте вбок, вверх или вниз.',
      if (_automatic == null && !_gestures.knows(WalletGesture.reorder))
        'Удерживайте визитку, затем перемещайте её стрелками.',
    ];
    return hints.isEmpty ? null : hints.join(' ');
  }

  Widget _wallet(int index) => WalletDeck(
    texture: _preferences.texture,
    soundEnabled: _ready && _preferences.turnSound,
    cards: _shown,
    index: index,
    onSelect: (index) => setState(() => _selectedId = _shown[index].id),
    onSwipe: () => _gestures.learn(WalletGesture.swipe),
    showContacts: _ready ? _preferences.display.showContacts : false,
    onReorder: _automatic == null
        ? (from, to) => _moveCard(from, to, inDeck: true)
        : null,
    onOpen: _open,
    hint: _automatic == SmartStack.birthdays && _shown.isNotEmpty
        ? _smart.birthdays[_shown[index].id]!.label
        : _walletHint,
    showHelp:
        _automatic == null &&
        _shown.length > 1 &&
        WalletGesture.values.every(_gestures.knows),
  );

  void _moveCard(int from, int to, {bool inDeck = false}) {
    if (from == to) return;
    if (_stackId != null) {
      from = _cards.indexOf(_shown[from]);
      to = _cards.indexOf(_shown[to]);
    }
    try {
      final id = _walletState.move(from, to);
      if (inDeck) _gestures.learn(WalletGesture.reorder);
      setState(() => _selectedId = id);
    } on ApiFailure catch (error) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.message)));
    }
  }

  Widget _emptyStack(CardStack stack) {
    final (icon, title, description) = switch (_automatic) {
      SmartStack.birthdays => (
        Icons.cake_outlined,
        'Дни рождения не указаны',
        'Добавьте день рождения в редакторе визитки. Ближайшие даты появятся первыми.',
      ),
      SmartStack.recent => (
        Icons.history_rounded,
        'Нет просмотренных визиток',
        'Здесь появятся последние ${WalletPreferences.limit} визиток, которые вы открывали на этом устройстве.',
      ),
      null when stack.isFavorites => (
        Icons.star_outline_rounded,
        'В избранном пока пусто',
        'Откройте визитку и нажмите на звёздочку.',
      ),
      null => (
        Icons.folder_open_rounded,
        'В стопке пока нет визиток',
        'Откройте визитку, нажмите «Добавить в стопку» и выберите «${stack.name}».',
      ),
    };
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: Panel(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: Kit.accent, size: 32),
              const SizedBox(height: 12),
              Text(title, style: Kit.heading, textAlign: TextAlign.center),
              const SizedBox(height: 8),
              Text(
                description,
                style: Kit.body.copyWith(color: Kit.secondary),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              OutlinedButton(
                onPressed: () => _selectStack(null),
                child: const Text('Все визитки'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _empty() => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 480),
      child: Panel(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Center(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: Kit.accentSoft,
                  borderRadius: Kit.card,
                ),
                child: Padding(
                  padding: EdgeInsets.all(14),
                  child: Icon(
                    Icons.wallet_outlined,
                    color: Kit.accent,
                    size: 28,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'У вас пока нет визиток',
              style: Kit.title,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              'Начните с имени человека или названия компании.',
              style: Kit.body.copyWith(fontSize: 16, color: Kit.secondary),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            FilledButton.icon(
              key: const Key('empty-add'),
              onPressed: _add,
              icon: const Icon(Icons.add_rounded),
              label: const Text(
                'Добавить визитку',
                textAlign: TextAlign.center,
              ),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: () => _add(importOnOpen: CardImport.qr),
              icon: const Icon(Icons.qr_code_scanner_rounded, size: 20),
              label: const Text(
                'Сканировать QR-код',
                textAlign: TextAlign.center,
              ),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: () => _add(importOnOpen: CardImport.vcf),
              icon: const Icon(Icons.file_upload_outlined, size: 20),
              label: const Text(
                'Импортировать из VCF',
                textAlign: TextAlign.center,
              ),
            ),
            const SizedBox(height: 10),
            DeviceContactsButton(
              onSelected: (contacts) => _add(contacts: contacts),
              onFile: () => _add(importOnOpen: CardImport.vcf),
            ),
          ],
        ),
      ),
    ),
  );
}
