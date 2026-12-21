import 'package:material_ui/material_ui.dart';

import '../../data/cardholder_api.dart';
import '../../data/contact_links.dart';
import '../../data/contact_uri.dart';
import '../../data/vcard_files.dart';
import '../../ui/contact_field.dart';
import '../../ui/shared.dart';
import '../../ui/theme.dart';
import 'card_editor.dart';
import 'card_save_controller.dart';
import 'card_stacks.dart';
import 'stack_controller.dart';
import 'card_palette.dart';
import 'card_qr.dart';
import 'contact_actions.dart';
import 'contact_services.dart';
import 'contact_widgets.dart';
import 'face_pattern.dart';

class CardDetails extends StatefulWidget {
  const CardDetails({
    super.key,
    required this.card,
    required this.stacks,
    required this.onSave,
    required this.onPhoto,
    required this.onDelete,
    this.colleagues = const [],
    this.onOpen,
  });

  final ContactCard card;
  final List<ContactCard> colleagues;
  final ValueChanged<ContactCard>? onOpen;
  // Only cards from the collection have stack membership.
  final StackController? stacks;
  bool get personal => stacks == null;
  final SaveFields onSave;
  final SavePhoto onPhoto;
  final Future<void> Function() onDelete;

  @override
  State<CardDetails> createState() => _CardDetailsState();
}

class _CardDetailsState extends State<CardDetails> {
  ContactCard get _card => widget.card;
  final _identityAnchor = GlobalKey();
  bool _starring = false;
  bool _showName = false;
  bool _showingQr = false;

  bool _trackHeader(ScrollNotification notification) {
    if (notification.depth != 0 || notification.metrics.axis != Axis.vertical) {
      return false;
    }
    final height = _identityAnchor.currentContext?.size?.height;
    if (height != null) {
      final hidden = notification.metrics.pixels >= height;
      if (_showName != hidden) setState(() => _showName = hidden);
    }
    return false;
  }

  Future<void> _toggleFavorite(
    StackController stacks,
    CardStack favorites,
  ) async {
    setState(() => _starring = true);
    try {
      await stacks.toggle(favorites, _card.id);
    } on ApiFailure catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    } finally {
      if (mounted) setState(() => _starring = false);
    }
  }

  bool _deleting = false;
  bool _exporting = false;
  String? _error;

  Future<void> _export() async {
    setState(() {
      _exporting = true;
      _error = null;
    });
    try {
      final saved = await VCardFiles.save(_card.fields);
      if (mounted && saved != null) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Файл VCF сохранён')));
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'Не удалось сохранить файл VCF. Попробуйте ещё раз.',
        );
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _edit() async {
    // Keep the draft based on the snapshot the user opened.
    final original = widget;
    final card = await Navigator.of(context).push<ContactCard>(
      MaterialPageRoute(
        builder: (_) => CardEditor(
          card: original.card,
          personal: original.personal,
          onSave: original.onSave,
          onPhoto: original.onPhoto,
        ),
      ),
    );
    if (mounted && card != null) setState(() => _error = null);
  }

  Future<void> _confirmDelete() async {
    final name = _card.fields.displayName;
    final approved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        scrollable: true,
        title: const Text('Удалить визитку?'),
        content: Text('Восстановить визитку «$name» не получится.'),
        actions: [
          TextButton(
            style: TextButton.styleFrom(foregroundColor: Kit.ink),
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Удалить'),
          ),
        ],
      ),
    );
    if (!mounted || approved != true) return;
    setState(() {
      _deleting = true;
      _error = null;
    });
    try {
      await widget.onDelete();
      if (mounted) Navigator.of(context).pop();
    } on ApiFailure catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _deleting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return PopScope(
      canPop: !_deleting,
      child: Scaffold(
        appBar: PageAppBar(
          title: AnimatedSwitcher(
            duration: reduceMotion
                ? Duration.zero
                : const Duration(milliseconds: 150),
            child: Text(
              _showName
                  ? _card.fields.displayName
                  : widget.personal
                  ? 'Моя визитка'
                  : 'Визитка',
              key: ValueKey(_showName),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          actions: [
            if (widget.stacks case final controller?)
              ValueListenableBuilder(
                valueListenable: controller,
                builder: (_, _, _) {
                  final favorites = controller.favorites;
                  final starred =
                      favorites?.cardIds.contains(_card.id) ?? false;
                  return IconButton(
                    tooltip: starred
                        ? 'Убрать из избранного'
                        : 'Добавить в избранное',
                    onPressed: _starring || _deleting || favorites == null
                        ? null
                        : () => _toggleFavorite(controller, favorites),
                    isSelected: starred,
                    icon: _starring
                        ? const ProgressGlyph(label: 'Обновляем избранное')
                        : Icon(
                            starred
                                ? Icons.star_rounded
                                : Icons.star_outline_rounded,
                            color: starred ? Kit.accent : Kit.ink,
                          ),
                  );
                },
              ),
            IconButton(
              tooltip: 'Показать QR-код',
              onPressed: _deleting || _exporting
                  ? null
                  : () => showCardQr(
                      context,
                      _card,
                      personal: widget.personal,
                      anchor: _identityAnchor,
                      front: _identity(
                        sourceWidth:
                            _identityAnchor.currentContext?.size?.width,
                      ),
                      onFlight: (active) {
                        if (mounted) setState(() => _showingQr = active);
                      },
                    ),
              icon: const Icon(Icons.qr_code_rounded),
            ),
          ],
        ),
        body: NotificationListener<ScrollNotification>(
          onNotification: _trackHeader,
          child: ActionPageBody(
            action: FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: Kit.ink),
              onPressed: _deleting || _exporting ? null : _edit,
              icon: const Icon(Icons.edit_outlined, size: 19),
              label: const Text('Редактировать', textAlign: TextAlign.center),
            ),
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: 1),
              duration: reduceMotion
                  ? Duration.zero
                  : const Duration(milliseconds: 240),
              curve: Curves.easeOutQuad,
              builder: (_, progress, child) => Opacity(
                opacity: progress,
                child: Transform.scale(
                  scale: .97 + .03 * progress,
                  child: child,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _contactPanel(),
                  const SizedBox(height: 12),
                  if (widget.colleagues.isNotEmpty) ...[
                    _colleaguesPanel(),
                    const SizedBox(height: 12),
                  ],
                  _managementPanel(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _date(String label, DateTime? timestamp) {
    final local = timestamp?.toLocal();
    final format = MaterialLocalizations.of(context);
    final value = local == null
        ? 'Нет данных'
        : '${format.formatCompactDate(local)}, '
              '${format.formatTimeOfDay(TimeOfDay.fromDateTime(local), alwaysUse24HourFormat: true)}';
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      spacing: 12,
      children: [
        Text(label, style: Kit.small.copyWith(color: Kit.secondary)),
        Text(value, style: Kit.small),
      ],
    );
  }

  Widget _identity({double? sourceWidth}) {
    final palette = CardPalette.forCard(_card);
    final fields = _card.fields;
    final content = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: palette.ink.withValues(alpha: .8),
            ),
            child: Padding(
              padding: const EdgeInsets.all(2),
              child: ContactAvatar(_card, size: 72),
            ),
          ),
          const SizedBox(height: 10),
          Semantics(
            header: true,
            child: Text(
              fields.displayName,
              style: Kit.title.copyWith(
                fontWeight: FontWeight.w600,
                color: palette.ink,
              ),
              textAlign: TextAlign.center,
            ),
          ),
          if (fields.isCompany)
            Text(
              'Компания',
              style: Kit.small.copyWith(color: palette.ink),
              textAlign: TextAlign.center,
            ),
        ],
      ),
    );
    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      child: DecoratedBox(
        decoration: BoxDecoration(gradient: palette.gradient),
        child: CustomPaint(
          painter: FacePattern.design(fields.design, palette.ink),
          // Keep the original line breaks as the background changes shape.
          child: sourceWidth != null
              ? FittedBox(
                  fit: BoxFit.scaleDown,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: sourceWidth),
                    child: content,
                  ),
                )
              : content,
        ),
      ),
    );
  }

  Widget _serviceField(ContactService service, String value) {
    final uri = contactUri(service, value);
    return ContactField(
      service.label,
      value,
      onTap: uri == null
          ? null
          : () => openContactLink(context, uri, preferApp: true),
      copyLabel: switch (service) {
        ContactService.socialProfile => 'Скопировать профиль',
        ContactService.messenger => 'Скопировать контакт мессенджера',
        _ => 'Скопировать контакт ${service.title}',
      },
    );
  }

  Widget _contactPanel() {
    final fields = _card.fields;
    final email = fields.emailUri;
    final website = fields.websiteUri;
    final links = fields.contactLinks;
    final rows = [
      if (fields.phone.isNotEmpty)
        ContactField('Телефон', fields.phone, copyLabel: 'Скопировать телефон'),
      if (fields.email.isNotEmpty)
        ContactField(
          'Электронная почта',
          fields.email,
          onTap: email == null ? null : () => openContactLink(context, email),
          copyLabel: 'Скопировать почту',
        ),
      if (fields.url.isNotEmpty)
        ContactField(
          'URL',
          fields.url,
          onTap: website == null
              ? null
              : () => openContactLink(context, website),
          copyLabel: 'Скопировать URL',
        ),
      if (fields.address.isNotEmpty)
        ContactField('Адрес', fields.address, copyLabel: 'Скопировать адрес'),
      if (fields.birthday.isNotEmpty)
        ContactField('День рождения', Birthday.display(fields.birthday)),
      for (final link in links.entries) _serviceField(link.key, link.value),
      if (links.keys.any((s) => s.meta)) const MetaFootnote(),
      if (fields.isCompany && fields.fullName.isNotEmpty)
        ContactField('Контактное лицо', fields.fullName),
      if (!fields.isCompany && fields.company.isNotEmpty)
        ContactField('Компания', fields.company),
      if (fields.position.isNotEmpty)
        ContactField('Должность', fields.position),
      if (fields.notes.isNotEmpty) ContactField('Заметки', fields.notes),
    ];
    return Panel(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Opacity(
            key: _identityAnchor,
            opacity: _showingQr ? 0 : 1,
            child: _identity(),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ContactActions(fields),
                if (widget.stacks case final controller?)
                  ValueListenableBuilder(
                    valueListenable: controller,
                    builder: (_, stacks, _) {
                      final names = stacks
                          .where(
                            (s) =>
                                !s.isFavorites && s.cardIds.contains(_card.id),
                          )
                          .map((s) => s.name);
                      return TextButton(
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          foregroundColor: Kit.ink,
                          shape: const RoundedRectangleBorder(
                            borderRadius: Kit.control,
                          ),
                        ),
                        onPressed: _deleting || _starring
                            ? null
                            : () => showStackSheet(
                                context,
                                controller,
                                cardId: _card.id,
                              ),
                        child: Row(
                          children: [
                            Icon(
                              names.isEmpty
                                  ? Icons.create_new_folder_outlined
                                  : Icons.folder_outlined,
                              color: Kit.accent,
                              size: 22,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text('Добавить в стопку'),
                                  if (names.isNotEmpty)
                                    Text(
                                      names.join(', '),
                                      style: Kit.small.copyWith(
                                        color: Kit.secondary,
                                      ),
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                ],
                              ),
                            ),
                            const Icon(
                              Icons.chevron_right_rounded,
                              color: Kit.secondary,
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                const Divider(),
                const SizedBox(height: 12),
                if (rows.isEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Добавьте телефон или почту в редакторе визитки.',
                    style: Kit.small.copyWith(color: Kit.secondary),
                    textAlign: TextAlign.center,
                  ),
                ],
                for (final (index, row) in rows.indexed) ...[
                  if (index > 0) ...[
                    const SizedBox(height: 8),
                    const Divider(),
                    const SizedBox(height: 8),
                  ],
                  row,
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _colleaguesPanel() => Panel(
    padding: const EdgeInsets.fromLTRB(12, 16, 12, 8),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Text(
            _card.fields.isCompany ? 'Сотрудники' : 'Коллеги',
            style: Kit.heading,
          ),
        ),
        for (final person in widget.colleagues)
          Material(
            color: Kit.white,
            child: ListTile(
              shape: const RoundedRectangleBorder(borderRadius: Kit.control),
              contentPadding: const EdgeInsets.symmetric(horizontal: 8),
              leading: ContactAvatar(person),
              title: Text(person.fields.fullName, style: Kit.action),
              subtitle: person.fields.position.isEmpty
                  ? null
                  : Text(
                      person.fields.position,
                      style: Kit.small.copyWith(color: Kit.secondary),
                    ),
              trailing: const Icon(
                Icons.chevron_right_rounded,
                color: Kit.secondary,
              ),
              onTap: _deleting ? null : () => widget.onOpen?.call(person),
            ),
          ),
      ],
    ),
  );

  Widget _managementPanel() => Panel(
    padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _date('Создана', _card.createdAt),
        const SizedBox(height: 6),
        _date('Обновлена', _card.updatedAt),
        if (_error case final error?) ...[
          const SizedBox(height: 12),
          ErrorNotice(error),
        ],
        const SizedBox(height: 14),
        OutlinedButton.icon(
          onPressed: _deleting || _exporting ? null : _export,
          icon: _exporting
              ? const ProgressGlyph(
                  color: Kit.ink,
                  label: 'Экспортируем визитку',
                )
              : const Icon(Icons.file_download_outlined, size: 20),
          label: const Text(
            'Экспортировать в VCF',
            textAlign: TextAlign.center,
          ),
        ),
        const SizedBox(height: 4),
        TextButton.icon(
          onPressed: _deleting || _exporting ? null : _confirmDelete,
          icon: _deleting
              ? const ProgressGlyph(label: 'Удаляем визитку')
              : const Icon(Icons.delete_outline, size: 20),
          label: const Text('Удалить визитку', textAlign: TextAlign.center),
        ),
      ],
    ),
  );
}
