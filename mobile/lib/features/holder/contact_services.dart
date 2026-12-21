import 'package:material_ui/material_ui.dart';

import '../../data/contact_links.dart';
import '../../ui/theme.dart';

class MetaFootnote extends StatelessWidget {
  const MetaFootnote({super.key, this.color = Kit.secondary});

  final Color color;

  @override
  Widget build(BuildContext context) => Text(
    '* Компания Meta признана экстремистской организацией и запрещена на территории РФ.',
    style: Kit.caption.copyWith(color: color),
  );
}

Future<ContactService?> pickContactService(
  BuildContext context,
  ContactGroup group,
  List<ContactService> available,
  Set<ContactService> removed,
) => showModalBottomSheet<ContactService>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  backgroundColor: Kit.white,
  constraints: const BoxConstraints(maxWidth: 480),
  builder: (context) => SafeArea(
    top: false,
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(8, 12, 8, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              const SizedBox(width: 12),
              Expanded(child: Text(group.title, style: Kit.heading)),
              IconButton(
                tooltip: 'Отмена',
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close_rounded),
              ),
            ],
          ),
          for (final service in available)
            ListTile(
              key: ValueKey(service),
              shape: const RoundedRectangleBorder(borderRadius: Kit.control),
              hoverColor: Kit.mist,
              contentPadding: const EdgeInsets.symmetric(horizontal: 12),
              title: Text(service.pickerLabel, style: Kit.body),
              trailing: Icon(
                removed.contains(service)
                    ? Icons.undo_rounded
                    : Icons.add_circle_rounded,
                color: Kit.accent,
                size: 22,
              ),
              onTap: () => Navigator.pop(context, service),
            ),
          if (available.any((service) => service.meta)) ...[
            const Divider(height: 24, indent: 12, endIndent: 12),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 12),
              child: MetaFootnote(),
            ),
          ],
        ],
      ),
    ),
  ),
);
