import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'theme.dart';

class ContactField extends StatelessWidget {
  const ContactField(
    this.label,
    this.value, {
    super.key,
    this.copyLabel,
    this.onTap,
    this.compact = false,
  });

  final String label;
  final String value;
  final String? copyLabel;
  final VoidCallback? onTap;
  final bool compact;

  Future<void> _copy(BuildContext context) async {
    var message = 'Скопировано';
    try {
      await Clipboard.setData(ClipboardData(text: value));
    } on PlatformException {
      message = 'Не удалось скопировать. Выделите текст вручную.';
    }
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
      ..removeCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message), duration: const Duration(seconds: 2)),
      );
  }

  Widget _content(BuildContext context, BoxConstraints constraints) {
    final title = Text(label, style: Kit.small.copyWith(color: Kit.secondary));
    final style = compact ? Kit.small : Kit.body;
    final text = SelectableText(
      value,
      onTap: onTap,
      style: onTap == null
          ? style
          : style.copyWith(
              color: Kit.accent,
              decoration: TextDecoration.underline,
              decorationColor: Kit.accent,
            ),
    );
    if (compact) {
      final em = MediaQuery.textScalerOf(context).scale(Kit.small.fontSize!);
      // Switch both credentials to stacked labels at the same width.
      if (constraints.maxWidth >= 16 * em) {
        return Row(
          children: [
            SizedBox(width: 4.5 * em, child: title),
            Expanded(child: text),
          ],
        );
      }
    }
    return Container(
      constraints: const BoxConstraints(minHeight: 48),
      padding: EdgeInsets.symmetric(vertical: compact ? 6 : 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          title,
          SizedBox(height: compact ? 2 : 4),
          text,
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: onTap == null
            ? MergeSemantics(child: LayoutBuilder(builder: _content))
            : Semantics(
                link: true,
                label: '$label, $value',
                onTap: onTap,
                excludeSemantics: true,
                child: InkWell(
                  borderRadius: Kit.control,
                  onTap: onTap,
                  child: LayoutBuilder(builder: _content),
                ),
              ),
      ),
      if (copyLabel case final tooltip?) ...[
        const SizedBox(width: 8),
        IconButton(
          tooltip: tooltip,
          onPressed: () => _copy(context),
          icon: const Icon(Icons.copy_rounded, size: 20),
          color: Kit.ink,
          style: IconButton.styleFrom(backgroundColor: Kit.mist),
        ),
      ],
    ],
  );
}
