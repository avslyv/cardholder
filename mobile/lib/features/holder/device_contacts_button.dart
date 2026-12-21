import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/cardholder_api.dart';
import '../../data/device_contacts_stub.dart'
    if (dart.library.js_interop) '../../data/device_contacts_web.dart';
import '../../ui/shared.dart';
import '../../ui/theme.dart';

class DeviceContactsButton extends StatefulWidget {
  const DeviceContactsButton({
    super.key,
    required this.onSelected,
    required this.onFile,
    this.style,
    this.enabled = true,
  });

  final ValueChanged<List<CardFields>> onSelected;
  final VoidCallback onFile;
  final ButtonStyle? style;
  final bool enabled;

  @override
  State<DeviceContactsButton> createState() => _DeviceContactsButtonState();
}

class _DeviceContactsButtonState extends State<DeviceContactsButton> {
  final _pick = deviceContactPicker();
  bool _waiting = false;

  bool get _active =>
      mounted && widget.enabled && ModalRoute.isCurrentOf(context) == true;

  Future<void> _select() async {
    if (_waiting || !widget.enabled) return;
    FocusScope.of(context).unfocus();
    setState(() => _waiting = true);
    final List<CardFields>? contacts;
    try {
      // Open the picker from the tap itself, before navigating to the editor.
      contacts = await _pick!();
    } catch (_) {
      if (_active) await _instructions('Не удалось открыть контакты');
      return;
    } finally {
      if (mounted) setState(() => _waiting = false);
    }
    if (!_active || contacts == null) return;
    if (contacts.isEmpty) {
      await _instructions('В выбранных контактах нет доступных данных');
    } else {
      widget.onSelected(contacts);
    }
  }

  Future<void> _instructions([String title = 'Как перенести контакты']) async {
    final open = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        constraints: const BoxConstraints(maxWidth: 480),
        insetPadding: const EdgeInsets.all(24),
        scrollable: true,
        title: Text(title),
        content: Text(switch (defaultTargetPlatform) {
          TargetPlatform.iOS =>
            'В «Контактах» откройте нужную запись и нажмите «Поделиться контактом». '
                'Выберите поля, нажмите «Готово» и сохраните контакт в приложении «Файлы».\n\n'
                'Для нескольких контактов удерживайте название списка и выберите «Экспортировать».',
          TargetPlatform.macOS =>
            'В «Контактах» выделите нужные записи. В меню «Файл» выберите '
                '«Экспорт» → «Экспорт vCard» и сохраните файл .vcf.',
          TargetPlatform.windows =>
            'Сохраните контакт в формате vCard (.vcf). В классическом Outlook '
                'откройте контакт и выберите «Файл» → «Сохранить как».',
          TargetPlatform.android =>
            'В приложении «Контакты» выберите «Экспорт в файл» и сохраните '
                'контакты в формате VCF. Перед импортом можно выбрать нужные записи.',
          _ =>
            'Экспортируйте записи из адресной книги в файл vCard (.vcf). '
                'Перед импортом можно выбрать нужные контакты.',
        }),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Закрыть'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Выбрать файл VCF'),
          ),
        ],
      ),
    );
    if (mounted && widget.enabled && open == true) widget.onFile();
  }

  @override
  Widget build(BuildContext context) {
    if (_pick == null) {
      return TextButton.icon(
        onPressed: widget.enabled ? _instructions : null,
        icon: const Icon(Icons.contacts_outlined, size: 20),
        label: const Text(
          'Как перенести контакты?',
          textAlign: TextAlign.center,
        ),
      );
    }
    return OutlinedButton.icon(
      style: widget.style,
      onPressed: widget.enabled && !_waiting ? _select : null,
      icon: _waiting
          ? const ProgressGlyph(color: Kit.ink, label: 'Выбор контактов')
          : const Icon(Icons.contacts_outlined, size: 22),
      label: const Text('Выбрать из контактов', textAlign: TextAlign.center),
    );
  }
}
