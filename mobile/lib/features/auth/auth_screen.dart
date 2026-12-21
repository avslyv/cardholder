import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/cardholder_api.dart';
import '../../ui/contact_field.dart';
import '../../ui/shared.dart';
import '../../ui/theme.dart';
import 'auth_widgets.dart';
import 'recovery_screen.dart';

typedef DemoCredentials = ({
  String email,
  String initialPassword,
  bool passwordChanged,
});

class AuthScreen extends StatefulWidget {
  const AuthScreen({
    super.key,
    required this.onSubmit,
    required this.onReset,
    required this.demo,
    this.savesDemoCards = false,
    this.demoCredentials,
    this.sessionExpired = false,
    this.onResetDemo,
  });

  final Future<void> Function(bool register, String email, String password)
  onSubmit;
  final DemoCredentials? demoCredentials;
  final ResetPassword onReset;
  final bool demo;
  final bool savesDemoCards;
  final bool sessionExpired;
  final VoidCallback? onResetDemo;

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  var _form = GlobalKey<FormState>();
  final _email = FieldController();
  final _password = FieldController();
  bool _register = false;
  bool _submitted = false;
  bool _pending = false;
  bool _openingDemo = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _confirmReset() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: const Text('Сбросить повреждённые данные демо?'),
        content: const Text(
          'Аккаунты, которые удалось прочитать, сохранятся. Если повреждён весь файл, все местные изменения будут потеряны. Отменить сброс нельзя.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Сбросить'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    try {
      widget.onResetDemo?.call();
      _resetForm(register: false);
    } on ApiFailure catch (failure) {
      setState(() => _error = failure.message);
    }
  }

  void _resetForm({required bool register}) {
    FocusScope.of(context).unfocus();
    _password.clear();
    setState(() {
      _submitted = false;
      _form = GlobalKey<FormState>();
      _register = register;
      _error = null;
    });
  }

  Future<void> _submit({DemoCredentials? demo}) async {
    if (_pending) return;
    if (demo == null) {
      setState(() => _submitted = true);
      if (!validateAndFocus(_form.currentState!)) return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _pending = true;
      _openingDemo = demo != null;
      _error = null;
    });
    try {
      if (demo != null) {
        await widget.onSubmit(false, demo.email, demo.initialPassword);
      } else {
        await widget.onSubmit(_register, _email.text.trim(), _password.text);
      }
    } on ApiFailure catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _pending = false);
    }
  }

  Future<void> _recover() async {
    _resetForm(register: false);
    final email = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => RecoveryScreen.reset(
          email: _email.text.trim(),
          onReset: widget.onReset,
          demo: widget.demo,
        ),
      ),
    );
    if (mounted && email != null) {
      _email.text = email;
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_register,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop && _register && !_pending) _resetForm(register: false);
    },
    child: AuthLayout(key: ValueKey(_register), child: _fields()),
  );

  Widget _fields() => AutofillGroup(
    child: Form(
      key: _form,
      onChanged: () {
        if (_error != null) setState(() => _error = null);
      },
      autovalidateMode: _submitted
          ? AutovalidateMode.onUserInteraction
          : AutovalidateMode.disabled,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PageHeading(
            _register ? 'Регистрация' : 'Вход',
            size: _register ? 25 : 30,
          ),
          if (_register) ...[
            const SizedBox(height: 8),
            Text(
              'После регистрации создайте резервный код в профиле. Он пригодится, если забудете пароль.',
              style: Kit.body.copyWith(color: Kit.secondary, fontSize: 16),
            ),
          ],
          if (widget.onResetDemo != null && !_register) ...[
            const ErrorNotice(
              'Часть данных демо не удалось прочитать. Доступные аккаунты можно использовать.',
            ),
            TextButton(
              onPressed: _pending ? null : _confirmReset,
              child: const Text('Сбросить повреждённые данные'),
            ),
          ],
          if (widget.sessionExpired && !_register) ...[
            const SizedBox(height: 16),
            const ErrorNotice('Срок сеанса истёк. Войдите снова.'),
          ],
          const SizedBox(height: 20),
          EmailField(
            fieldKey: const Key('auth-email'),
            controller: _email,
            enabled: !_pending,
          ),
          const SizedBox(height: 16),
          PasswordField(
            fieldKey: const Key('auth-password'),
            controller: _password,
            enabled: !_pending,
            newPassword: _register,
            onSubmit: _submit,
          ),
          if (!_register)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                style: TextButton.styleFrom(
                  foregroundColor: Kit.accent,
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  textStyle: Kit.small.copyWith(fontWeight: FontWeight.w500),
                ),
                onPressed: _pending ? null : _recover,
                child: const Text('Забыли пароль?'),
              ),
            ),
          if (_error case final error?) ...[
            const SizedBox(height: 12),
            ErrorNotice(error),
          ],
          SizedBox(height: _register || _error != null ? 20 : 4),
          FilledButton(
            onPressed: _pending ? null : _submit,
            child: _pending && !_openingDemo
                ? ProgressGlyph(label: _register ? 'Создаём аккаунт' : 'Входим')
                : Text(
                    _register ? 'Создать аккаунт' : 'Войти',
                    textAlign: TextAlign.center,
                  ),
          ),
          const SizedBox(height: 4),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: Kit.graphite),
            onPressed: _pending ? null : () => _resetForm(register: !_register),
            child: Text(
              _register ? 'У меня есть аккаунт' : 'Зарегистрироваться',
              textAlign: TextAlign.center,
            ),
          ),
          if (widget.demoCredentials case final credentials?
              when !_register) ...[
            const SizedBox(height: 8),
            const Divider(),
            const SizedBox(height: 16),
            if (!credentials.passwordChanged) ...[
              OutlinedButton.icon(
                onPressed: _pending ? null : () => _submit(demo: credentials),
                icon: _pending && _openingDemo
                    ? const ProgressGlyph(label: 'Открываем демо')
                    : const Icon(Icons.play_arrow_rounded, size: 22),
                label: const Text('Войти в демо', textAlign: TextAlign.center),
              ),
              const SizedBox(height: 10),
            ],
            Text(
              !kIsWeb
                  ? 'При перезапуске изменения в демо сбросятся.'
                  : widget.savesDemoCards
                  ? 'Визитки и фото сохраняются в этом браузере.'
                  : 'После обновления страницы изменения сбросятся.',
              style: Kit.small.copyWith(color: Kit.secondary),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 14),
            _DemoCredentials(credentials),
          ],
        ],
      ),
    ),
  );
}

class _DemoCredentials extends StatelessWidget {
  const _DemoCredentials(this.credentials);

  final DemoCredentials credentials;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(14, 12, 8, 6),
    decoration: const BoxDecoration(color: Kit.fog, borderRadius: Kit.control),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Тестовый аккаунт',
          style: Kit.small.copyWith(fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 4),
        TooltipTheme(
          data: TooltipTheme.of(context).copyWith(preferBelow: false),
          child: ContactField(
            'Почта',
            credentials.email,
            copyLabel: 'Скопировать почту',
            compact: true,
          ),
        ),
        const Divider(),
        if (credentials.passwordChanged)
          Padding(
            padding: const EdgeInsets.fromLTRB(0, 8, 6, 6),
            child: Text(
              'Начальный пароль ${credentials.initialPassword} больше не действует. '
              'Для входа в демо введите новый пароль.',
              style: Kit.small.copyWith(color: Kit.secondary),
            ),
          )
        else
          ContactField(
            'Пароль',
            credentials.initialPassword,
            copyLabel: 'Скопировать пароль',
            compact: true,
          ),
      ],
    ),
  );
}
