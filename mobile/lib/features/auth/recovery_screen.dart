import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/cardholder_api.dart';
import '../../ui/shared.dart';
import '../../ui/theme.dart';
import 'auth_widgets.dart';

typedef ResetPassword = Future<String> Function(
  String email,
  String code,
  String password,
);

typedef IssueCode = Future<String> Function(String password, bool replace);
typedef ChangePassword = Future<void> Function(
  String password,
  String newPassword,
);

class RecoveryScreen extends StatefulWidget {
  const RecoveryScreen.reset({
    super.key,
    required this.demo,
    required this.email,
    required ResetPassword this.onReset,
  }) : onIssue = null,
       onChange = null,
       replace = false;

  const RecoveryScreen.issue({
    super.key,
    required this.replace,
    required IssueCode this.onIssue,
  }) : email = '',
       demo = false,
       onReset = null,
       onChange = null;

  const RecoveryScreen.change({
    super.key,
    required this.demo,
    required ChangePassword this.onChange,
  }) : email = '',
       onReset = null,
       onIssue = null,
       replace = false;

  final String email;
  final bool demo;
  final bool replace;
  final ResetPassword? onReset;
  final IssueCode? onIssue;
  final ChangePassword? onChange;

  @override
  State<RecoveryScreen> createState() => _RecoveryScreenState();
}

class _RecoveryScreenState extends State<RecoveryScreen> {
  final _form = GlobalKey<FormState>();
  late final _email = FieldController(text: widget.email);
  final _code = FieldController();
  final _current = FieldController();
  final _password = FieldController();
  final _repeat = FieldController();
  late bool _replace = widget.replace;
  bool _pending = false;
  bool _submitted = false;
  String? _error;
  String? _issued;

  bool get _reset => widget.onReset != null;
  bool get _issue => widget.onIssue != null;

  @override
  void dispose() {
    _email.dispose();
    _code.dispose();
    _current.dispose();
    _password.dispose();
    _repeat.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_pending) return;
    setState(() => _submitted = true);
    if (!validateAndFocus(_form.currentState!)) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _pending = true;
      _error = null;
    });
    try {
      if (widget.onChange case final change?) {
        await change(_current.text, _password.text);
        if (!mounted) return;
        TextInput.finishAutofillContext(shouldSave: !widget.demo);
        Navigator.pop(context, true);
        return;
      }
      final code = _reset
          ? await widget.onReset!(
              _email.text.trim(),
              _code.text,
              _password.text,
            )
          : await widget.onIssue!(_current.text, _replace);
      if (!mounted) return;
      TextInput.finishAutofillContext(shouldSave: _reset && !widget.demo);
      _current.clear();
      _password.clear();
      _repeat.clear();
      _code.clear();
      setState(() => _issued = code);
    } on ApiFailure catch (error) {
      if (!mounted) return;
      setState(() {
        // Another device may have created the first code since the profile opened.
        if (_issue && error.status == 409) _replace = true;
        _error = error.message;
      });
    } finally {
      if (mounted) setState(() => _pending = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_pending,
    child: AuthLayout(child: _issued == null ? _fields() : _success(_issued!)),
  );

  Widget _fields() => AutofillGroup(
    onDisposeAction: AutofillContextAction.cancel,
    child: Form(
      key: _form,
      onChanged: () {
        if (_error != null) setState(() => _error = null);
      },
      autovalidateMode: _submitted
          ? AutovalidateMode.onUserInteraction
          : AutovalidateMode.disabled,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PageHeading(
            _issue
                ? 'Резервный код'
                : _reset
                ? 'Новый пароль'
                : 'Смена пароля',
            size: 25,
          ),
          const SizedBox(height: 8),
          if (_replace)
            const ErrorNotice(
              'Сразу после замены старый код перестанет действовать. Сохраните новый код.',
            )
          else
            Text(
              _issue
                  ? 'Подтвердите пароль, чтобы получить одноразовый код для восстановления доступа.'
                  : _reset
                  ? 'Введите почту и сохранённый резервный код. Без кода восстановить доступ не получится.'
                  : 'После смены пароля на других устройствах нужно будет войти заново.',
              style: Kit.body.copyWith(color: Kit.secondary, fontSize: 16),
            ),
          const SizedBox(height: 24),
          if (_reset) ...[
            EmailField(
              fieldKey: const Key('recovery-email'),
              controller: _email,
              enabled: !_pending,
            ),
            const SizedBox(height: 16),
            TextFormField(
              key: const Key('recovery-code'),
              controller: _code,
              focusNode: _code.focus,
              autocorrect: false,
              enableSuggestions: false,
              autofillHints: null,
              textCapitalization: TextCapitalization.characters,
              textInputAction: TextInputAction.next,
              enabled: !_pending,
              decoration: const InputDecoration(
                label: FieldLabel('Резервный код'),
              ),
              validator: InputRules.recoveryCode,
            ),
            const SizedBox(height: 16),
          ] else
            PasswordField(
              fieldKey: _issue
                  ? const Key('recovery-password')
                  : const Key('current-password'),
              controller: _current,
              enabled: !_pending,
              label: 'Текущий пароль',
              nextFocus: _issue ? null : _password.focus,
              onSubmit: _issue ? _submit : null,
            ),
          if (!_issue) ...[
            if (!_reset) const SizedBox(height: 16),
            PasswordField(
              fieldKey: const Key('recovery-password'),
              controller: _password,
              enabled: !_pending,
              label: 'Новый пароль',
              newPassword: true,
              nextFocus: _repeat.focus,
              validator: _reset
                  ? null
                  : (value) =>
                        InputRules.password(value) ??
                        (value == _current.text
                            ? 'Новый пароль должен отличаться от текущего'
                            : null),
            ),
            const SizedBox(height: 16),
            PasswordField(
              fieldKey: const Key('recovery-repeat'),
              controller: _repeat,
              enabled: !_pending,
              label: 'Повторите пароль',
              newPassword: true,
              confirmation: true,
              validator: (value) => value == null || value.isEmpty
                  ? 'Повторите новый пароль'
                  : value != _password.text
                  ? 'Пароли не совпадают'
                  : null,
              onSubmit: _submit,
            ),
          ],
          if (_error case final error?) ...[
            const SizedBox(height: 12),
            ErrorNotice(error),
          ],
          const SizedBox(height: 20),
          FilledButton(
            onPressed: _pending ? null : _submit,
            child: _pending
                ? ProgressGlyph(label: _issue ? 'Создаём код' : 'Меняем пароль')
                : Text(
                    _issue
                        ? (_replace ? 'Пересоздать код' : 'Создать код')
                        : 'Сменить пароль',
                    textAlign: TextAlign.center,
                  ),
          ),
          const SizedBox(height: 4),
          TextButton(
            onPressed: _pending ? null : () => Navigator.pop(context),
            child: Text(
              _reset ? 'Вернуться ко входу' : 'Отмена',
              textAlign: TextAlign.center,
            ),
          ),
        ],
      ),
    ),
  );

  Future<void> _copy(String code) async {
    var message = 'Код скопирован';
    try {
      await Clipboard.setData(ClipboardData(text: code));
    } on PlatformException {
      message = 'Не удалось скопировать. Выделите код вручную.';
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..removeCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Widget _success(String code) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      PageHeading(
        _reset
            ? 'Пароль изменён'
            : _replace
            ? 'Код пересоздан'
            : 'Код создан',
        size: 25,
      ),
      const SizedBox(height: 8),
      Text(
        _reset ? 'Все сеансы завершены. Войдите с новым паролем.' : 'Если забудете пароль, введите этот код на экране восстановления.',
        style: Kit.body.copyWith(color: Kit.secondary, fontSize: 16),
      ),
      const SizedBox(height: 20),
      DecoratedBox(
        decoration: const BoxDecoration(
          color: Kit.fog,
          borderRadius: Kit.control,
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                _reset || _replace ? 'Новый резервный код' : 'Резервный код',
                style: Kit.action,
              ),
              const SizedBox(height: 8),
              SelectableText(
                RegExp('.{1,4}').allMatches(code).map((m) => m[0]).join(' '),
                style: Kit.heading.copyWith(letterSpacing: 1.2),
              ),
              const SizedBox(height: 8),
              Text(
                'Сохраните код в надёжном месте. Мы покажем его только один раз.',
                style: Kit.small.copyWith(color: Kit.secondary),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () => _copy(code),
                icon: const Icon(Icons.copy_rounded, size: 18),
                label: const Text(
                  'Скопировать код',
                  textAlign: TextAlign.center,
                ),
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 20),
      FilledButton(
        onPressed: () =>
            Navigator.pop(context, _reset ? _email.text.trim() : null),
        child: Text(
          _reset ? 'Перейти ко входу' : 'Готово',
          textAlign: TextAlign.center,
        ),
      ),
    ],
  );
}
