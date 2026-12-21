import 'package:material_ui/material_ui.dart';

import '../../data/cardholder_api.dart';
import '../../data/vcard_files.dart';

/// Export exactly the snapshot the user confirmed. Each file has its own user
/// gesture, including in browsers that block automatic multiple downloads.
Future<void> exportContacts(
  BuildContext context,
  List<ContactCard> snapshot,
) async {
  int saved = 0;
  try {
    final parts = VCardFiles.parts(snapshot.map((c) => c.fields)).toList();
    for (final (index, bytes) in parts.indexed) {
      if (!context.mounted) return;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          scrollable: true,
          title: Text(
            index == 0
                ? 'Сохранить все визитки в VCF?'
                : 'Сохранить следующую часть?',
          ),
          content: Text(
            [
              if (index == 0)
                'Количество контактов — ${snapshot.length}. В файл попадут заметки и контакты, скрытые фильтрами или выбранной стопкой. Личная визитка останется в приложении.',
              if (parts.length > 1)
                'Часть ${index + 1} из ${parts.length}. Каждый файл занимает до 5 МиБ. Для переноса всей коллекции сохраните все части.',
            ].join('\n\n'),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Отмена'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Сохранить VCF'),
            ),
          ],
        ),
      );
      if (!context.mounted || confirmed != true) break;
      if (await VCardFiles.savePart(bytes, index + 1, parts.length) == null) {
        break;
      }
      saved++;
    }
    if (!context.mounted || saved == 0) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          parts.length == 1
              ? 'Файл VCF сохранён'
              : 'Сохранено частей VCF — $saved из ${parts.length}.',
        ),
      ),
    );
  } catch (_) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          saved == 0
              ? 'Не удалось сохранить файл VCF. Попробуйте ещё раз.'
              : 'Сохранено частей VCF — $saved. Следующую часть сохранить не удалось.',
        ),
      ),
    );
  }
}
