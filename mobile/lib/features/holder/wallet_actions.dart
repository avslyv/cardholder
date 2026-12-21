import 'package:material_ui/material_ui.dart';

import '../../data/wallet_preferences.dart';
import '../../ui/theme.dart';

class WalletActions extends StatelessWidget {
  const WalletActions({
    super.key,
    required this.display,
    required this.previous,
    required this.onDisplay,
    required this.onDuplicates,
    required this.onExport,
    required this.onRefresh,
  });

  final ContactDisplay display;
  final ContactDisplay previous;
  final ValueChanged<ContactDisplay> onDisplay;
  final VoidCallback onDuplicates;
  final VoidCallback? onExport;
  final VoidCallback? onRefresh;

  Future<void> _menu(BuildContext context) async {
    await showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      backgroundColor: Kit.white,
      constraints: const BoxConstraints(maxWidth: 520),
      builder: (context) => SafeArea(
        top: false,
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.all(16),
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text('Действия с визитками', style: Kit.heading),
                ),
                IconButton(
                  tooltip: 'Закрыть',
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            for (final (label, icon, action) in [
              ('Поиск дубликатов', Icons.content_copy_rounded, onDuplicates),
              (
                'Экспортировать все визитки в VCF',
                Icons.file_download_outlined,
                onExport,
              ),
              ('Обновить визитки', Icons.refresh_rounded, onRefresh),
            ])
              ListTile(
                leading: Icon(icon),
                title: Text(label, style: Kit.action),
                enabled: action != null,
                onTap: action == null
                    ? null
                    : () {
                        Navigator.pop(context);
                        action();
                      },
              ),
            const Divider(height: 24),
            const Text('Телефон и почта', style: Kit.heading),
            const SizedBox(height: 8),
            Text(
              'Режим меняет только лицевую сторону визиток. Настройки каждой визитки сохранятся.',
              style: Kit.small.copyWith(color: Kit.secondary),
            ),
            const SizedBox(height: 12),
            for (final mode in ContactDisplay.values)
              ListTile(
                shape: const RoundedRectangleBorder(borderRadius: Kit.control),
                leading: Icon(switch (mode) {
                  ContactDisplay.individual => Icons.tune_rounded,
                  ContactDisplay.all => Icons.visibility_outlined,
                  ContactDisplay.hidden => Icons.visibility_off_outlined,
                }),
                title: Text(mode.label, style: Kit.action),
                selected: mode == display,
                selectedColor: Kit.accent,
                selectedTileColor: Kit.accentSoft,
                trailing: mode == display
                    ? const Icon(Icons.check_rounded)
                    : null,
                onTap: () {
                  Navigator.pop(context);
                  onDisplay(mode);
                },
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hidden = display == ContactDisplay.hidden;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          tooltip: hidden
              ? 'Вернуть показ телефона и почты'
              : 'Скрыть телефон и почту',
          color: display == ContactDisplay.individual
              ? Kit.graphite
              : Kit.accent,
          icon: Icon(
            hidden ? Icons.visibility_off_outlined : Icons.visibility_outlined,
          ),
          onPressed: () => onDisplay(hidden ? previous : ContactDisplay.hidden),
        ),
        IconButton(
          tooltip: 'Действия с визитками',
          icon: const Icon(Icons.more_horiz_rounded),
          onPressed: () => _menu(context),
        ),
      ],
    );
  }
}
