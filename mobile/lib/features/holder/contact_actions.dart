import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../data/cardholder_api.dart';
import '../../data/contact_uri.dart';
import '../../ui/theme.dart';

Future<void> openContactLink(
  BuildContext context,
  Uri target, {
  bool preferApp = false,
}) async {
  // Native platforms can ask specifically for an App Link / Universal Link.
  // Web needs one synchronous window.open inside the original tap.
  for (final mode in [
    if (preferApp && !kIsWeb) LaunchMode.externalNonBrowserApplication,
    LaunchMode.externalApplication,
  ]) {
    try {
      if (await launchUrl(target, mode: mode)) return;
    } catch (_) {
      // Android can report a missing handler with ACTIVITY_NOT_FOUND.
    }
    if (!context.mounted) return;
  }
  final message = switch (target.scheme) {
    'tel' => 'Не удалось открыть набор номера. Скопируйте телефон ниже.',
    'mailto' => 'Не удалось открыть почту. Скопируйте адрес.',
    _ when preferApp => 'Не удалось открыть ссылку. Скопируйте контакт.',
    _ => 'Не удалось открыть сайт. Скопируйте ссылку.',
  };
  ScaffoldMessenger.of(context)
    ..removeCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

class ContactActions extends StatelessWidget {
  const ContactActions(this.fields, {super.key});

  final CardFields fields;

  // Preserve free text and extensions for copying. Only pass unambiguous
  // numbers to the dialler, without their visual separators.
  Uri? get _phone {
    final number = fields.phone.replaceAll(RegExp(r'[\s().-]'), '');
    if (!RegExp(r'^\+?[0-9]{3,15}$').hasMatch(number)) return null;
    return Uri(scheme: 'tel', path: number);
  }

  @override
  Widget build(BuildContext context) {
    final actions = [
      if (_phone case final phone?) (Icons.call_rounded, 'Позвонить', phone),
      if (fields.emailUri case final email?)
        (Icons.mail_outline_rounded, 'Написать', email),
      if (fields.websiteUri case final website?)
        (Icons.open_in_new_rounded, 'Сайт', website),
    ];
    if (actions.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: LayoutBuilder(
        builder: (context, bounds) {
          final em = MediaQuery.textScalerOf(context).scale(14);
          final space = (bounds.maxWidth + 8) / actions.length - 8;
          final stacked = space < 6.5 * em;
          final vertical = !stacked && space < 9 * em;
          final style = TextButton.styleFrom(
            backgroundColor: Kit.mist,
            foregroundColor: Kit.ink,
            textStyle: Kit.small.copyWith(fontWeight: FontWeight.w600),
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
            shape: const RoundedRectangleBorder(borderRadius: Kit.control),
          );
          return Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (icon, label, target) in actions)
                SizedBox(
                  width: stacked ? bounds.maxWidth : space,
                  child: TextButton(
                    style: style,
                    onPressed: () => openContactLink(context, target),
                    child: Wrap(
                      direction: vertical ? Axis.vertical : Axis.horizontal,
                      spacing: vertical ? 4 : 8,
                      alignment: WrapAlignment.center,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Icon(icon, size: 20),
                        Text(label, textAlign: TextAlign.center),
                      ],
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
