import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'data/cardholder_api.dart';
import 'data/demo_api.dart';
import 'data/photo_cache.dart';
import 'data/session_store.dart';
import 'data/tutorial_history.dart';

import 'features/auth/auth_screen.dart';
import 'features/holder/card_photo.dart';
import 'features/holder/holder_shell.dart';
import 'features/onboarding/onboarding_screen.dart';
import 'ui/shared.dart';
import 'ui/theme.dart';

class CardholderApp extends StatefulWidget {
  const CardholderApp({
    super.key,
    required this.api,
    required this.store,
    required this.demo,
    this.photoDisk,
  });

  final CardholderApi api;
  final SessionStore store;
  final bool demo;
  final PhotoDisk? Function(String token)? photoDisk;

  @override
  State<CardholderApp> createState() => _CardholderAppState();
}

class _CardholderAppState extends State<CardholderApp> {
  final _navigator = GlobalKey<NavigatorState>();
  final _tutorials = TutorialHistory();
  Session? _session;
  PhotoCache? _photos;

  void _useSession(Session? session) {
    _session = session;
    _photos = session == null
        ? null
        : PhotoCache(
            widget.api,
            session,
            disk: widget.photoDisk?.call(session.token),
            onEvict: (bytes) => MemoryImage(bytes).evict(),
            onExpired: () => _forgetSession(session, expired: true),
          );
  }

  bool _started = false;
  bool _restoring = true;
  bool _expired = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (kIsWeb) {
      // Decode the mark while restoring the tab, before painting the header.
      final binding = WidgetsBinding.instance;
      binding.deferFirstFrame();
      precacheImage(
        BrandMark.image,
        context,
      ).whenComplete(binding.allowFirstFrame);
    }
    _restore();
  }

  Future<void> _restore() async {
    try {
      final session = await widget.store.read();
      if (mounted) setState(() => _useSession(session));
    } on PlatformException {
      // An unavailable keychain must not prevent reaching the sign-in form.
    } finally {
      if (mounted) setState(() => _restoring = false);
    }
  }

  Future<void> _signIn(bool register, String email, String password) async {
    await _ending;
    final session = register
        ? await widget.api.register(email, password)
        : await widget.api.login(email, password);
    try {
      await widget.store.write(session);
    } on PlatformException {
      // Keep this authenticated session alive in memory while the app is open.
    }
    // A stalled preferences read must not block a successful sign-in.
    final showTour =
        register ||
        _isDemoAccount(session) ||
        !await _tutorials
            .restore(_tourKey(session))
            .timeout(const Duration(seconds: 2), onTimeout: () => false);
    if (!mounted) return;
    if (!widget.demo) TextInput.finishAutofillContext();
    setState(() {
      _useSession(session);
      _expired = false;
    });
    if (showTour) _showTour(session);
  }

  bool _isDemoAccount(Session session) =>
      widget.demo && session.email == DemoApi.email;

  String _tourKey(Session session) =>
      '${TutorialHistory.accountKey(session.email, demo: widget.demo)}.onboarding';

  Future<void> _showTour(Session session) async {
    await _navigator.currentState!.push<void>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => const OnboardingScreen(),
      ),
    );
    // Session expiry also closes any open routes.
    if (mounted && _session == session && !_isDemoAccount(session)) {
      _tutorials.markSeen(_tourKey(session));
    }
  }

  Future<void>? _ending;

  Future<void> _forgetSession(Session session, {required bool expired}) {
    if (!mounted || !identical(session, _session)) return Future.value();
    return _ending ??= _endSession(expired);
  }

  Future<void> _endSession(bool expired) async {
    // Hide private routes immediately, even if secure storage is slow.
    final photos = _photos;
    _navigator.currentState?.popUntil((route) => route.isFirst);
    setState(() {
      _useSession(null);
      _expired = expired;
    });
    try {
      await widget.store.clear();
    } on PlatformException {
      // The server session has already ended, even if the keychain is unavailable.
    }
    await photos?.clear();
    _ending = null;
  }

  Future<void> _logout(Session session) async {
    try {
      await widget.api.logout(session);
    } on ApiFailure catch (error) {
      if (!error.sessionExpired) rethrow;
    }
    await _forgetSession(session, expired: false);
  }

  @override
  Widget build(BuildContext context) {
    final session = _session;
    final api = widget.api;
    final demo = widget.demo && api is DemoApi ? api : null;
    return MaterialApp(
      title: 'Картхолдер',
      debugShowCheckedModeBanner: false,
      theme: Kit.theme,
      navigatorKey: _navigator,
      builder: (context, child) =>
          _photos == null ? child! : PhotoScope(cache: _photos!, child: child!),
      locale: const Locale('ru'),
      supportedLocales: const [Locale('ru')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: _restoring
          ? const Scaffold(
              body: Center(
                child: CircularProgressIndicator(
                  semanticsLabel: 'Открытие приложения',
                ),
              ),
            )
          : session == null
          ? AuthScreen(
              onSubmit: _signIn,
              onReset: (email, code, password) async {
                final next = await api.resetPassword(email, code, password);
                if (mounted) setState(() => _expired = false);
                return next;
              },
              sessionExpired: _expired,
              onResetDemo: demo != null && demo.needsReset
                  ? () => setState(demo.resetDamagedData)
                  : null,
              demo: widget.demo,
              savesDemoCards:
                  demo != null && demo.persistence != DemoPersistence.memory,
              demoCredentials: demo == null
                  ? null
                  : (
                      email: DemoApi.email,
                      initialPassword: DemoApi.password,
                      passwordChanged: demo.hasCustomPassword,
                    ),
            )
          : HolderShell(
              key: ValueKey(session.token),
              api: widget.api,
              session: session,
              demo: widget.demo,
              onReplayTour: () => _showTour(session),
              onLogout: () => _logout(session),
              onExpired: () => _forgetSession(session, expired: true),
            ),
    );
  }
}
