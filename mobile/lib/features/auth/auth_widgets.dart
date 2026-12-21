import 'package:material_ui/material_ui.dart';

import '../../data/cardholder_api.dart';
import '../../ui/shared.dart';
import '../../ui/theme.dart';

class AuthLayout extends StatelessWidget {
  const AuthLayout({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final gutter = Kit.gutter(constraints.maxWidth);
          final spacing = constraints.maxHeight < 640 ? 12.0 : 24.0;
          return SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: EdgeInsets.symmetric(
              horizontal: gutter,
              vertical: spacing,
            ),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: (constraints.maxHeight - spacing * 2).clamp(
                  0,
                  double.infinity,
                ),
              ),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 440),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const BrandTitle(large: true),
                      SizedBox(height: spacing),
                      Panel(
                        padding: EdgeInsets.all(
                          constraints.maxWidth < 360 ? 16 : 24,
                        ),
                        child: child,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    ),
  );
}

class EmailField extends StatelessWidget {
  const EmailField({
    super.key,
    required this.fieldKey,
    required this.controller,
    required this.enabled,
  });
  final Key fieldKey;
  final FieldController controller;
  final bool enabled;

  @override
  Widget build(BuildContext context) => TextFormField(
    key: fieldKey,
    controller: controller,
    focusNode: controller.focus,
    enabled: enabled,
    keyboardType: TextInputType.emailAddress,
    autocorrect: false,
    textInputAction: TextInputAction.next,
    autofillHints: const [AutofillHints.email],
    decoration: const InputDecoration(label: FieldLabel('Электронная почта')),
    validator: InputRules.email,
  );
}

class PasswordField extends StatefulWidget {
  const PasswordField({
    super.key,
    required this.fieldKey,
    required this.controller,
    required this.enabled,
    this.label = 'Пароль',
    this.newPassword = false,
    this.confirmation = false,
    this.validator,
    this.nextFocus,
    this.onSubmit,
  });

  final Key fieldKey;
  final FieldController controller;
  final bool enabled;
  final String label;
  final bool newPassword;
  final bool confirmation;
  final FormFieldValidator<String>? validator;
  final FocusNode? nextFocus;
  final VoidCallback? onSubmit;

  @override
  State<PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<PasswordField> {
  bool _obscure = true;

  @override
  Widget build(BuildContext context) => TextFormField(
    key: widget.fieldKey,
    controller: widget.controller,
    focusNode: widget.controller.focus,
    enabled: widget.enabled,
    obscureText: _obscure,
    autocorrect: false,
    enableSuggestions: false,
    autofillHints: [
      widget.newPassword ? AutofillHints.newPassword : AutofillHints.password,
    ],
    decoration: InputDecoration(
      label: FieldLabel(widget.label),
      helperText: widget.newPassword && !widget.confirmation
          ? 'Минимум 8 латинских букв или 4 русские.'
          : null,
      helperMaxLines: 5,
      suffixIcon: IconButton(
        tooltip: _obscure ? 'Показать пароль' : 'Скрыть пароль',
        onPressed: !widget.enabled
            ? null
            : () => setState(() => _obscure = !_obscure),
        icon: Icon(
          _obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined,
        ),
      ),
    ),
    validator: widget.validator ?? InputRules.password,
    textInputAction: widget.onSubmit == null
        ? TextInputAction.next
        : TextInputAction.done,
    // IME Next skips the visibility button. Tab can still reach it.
    onEditingComplete: widget.nextFocus?.requestFocus,
    onFieldSubmitted: (_) => widget.onSubmit?.call(),
  );
}
