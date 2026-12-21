import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/cardholder_api.dart';
import '../../data/contact_links.dart';
import '../../data/vcard_files.dart';
import '../../data/photo_file.dart';
import 'card_photo.dart';
import 'card_save_controller.dart';
import 'photo_crop.dart';
import '../../ui/shared.dart';
import '../../ui/theme.dart';
import 'card_design_editor.dart';
import 'contact_services.dart';
import 'device_contacts_button.dart';
import 'qr_scanner.dart';
import 'vcard_import.dart';

enum CardImport { vcf, qr }

class CardEditor extends StatefulWidget {
  const CardEditor({
    super.key,
    this.card,
    this.importOnOpen,
    this.initialContacts,
    this.personal = false,
    required this.onSave,
    required this.onPhoto,
  }) : assert(importOnOpen == null || initialContacts == null),
       assert(
         (importOnOpen == null && initialContacts == null) ||
             (card == null && !personal),
       );

  final ContactCard? card;
  final bool personal;
  final CardImport? importOnOpen;
  final List<CardFields>? initialContacts;
  final SaveFields onSave;
  final SavePhoto onPhoto;

  @override
  State<CardEditor> createState() => _CardEditorState();
}

class _CardEditorState extends State<CardEditor> {
  final _form = GlobalKey<FormState>();
  late final _original =
      widget.card?.fields ??
      const CardFields(design: CardDesign(color: '#D9002B'));
  late CardKind _kind = _original.kind;
  bool get _isCompany => _kind == CardKind.company;
  late CardDesign _design = _original.design;
  late final _name = FieldController(text: _original.fullName);
  late final _company = FieldController(text: _original.company);
  late final _position = FieldController(text: _original.position);
  late final _phone = FieldController(text: _original.phone);
  late final _email = FieldController(text: _original.email);
  late final _url = FieldController(text: _original.url);
  late final _address = FieldController(text: _original.address);
  late final _birthday = FieldController(
    text: Birthday.display(_original.birthday),
  );
  final _links = {
    for (final service in ContactService.values) service: FieldController(),
  };
  late final _notes = FieldController(text: _original.notes);
  late final _optional = [_url, _address, _birthday, ..._links.values];
  late final _controllers = [
    _name,
    _company,
    _position,
    _phone,
    _email,
    ..._optional,
    _notes,
  ];
  late final _visible = _optional
      .where((field) => field.text.isNotEmpty)
      .toSet();
  final _removed = <FieldController, String>{};
  late final _saving = CardSaveController(
    widget.card,
    widget.onSave,
    widget.onPhoto,
  );
  ContactCard? get _saved => _saving.confirmed;
  late String _draftId = newCardId();
  Uint8List? _draft;
  bool _removePhoto = false;
  bool _picking = false;
  bool get _photoChanged => _draft != null || _removePhoto;
  bool get _hasPhoto =>
      _draft != null || (!_removePhoto && widget.card?.photoVersion != null);
  ContactCard get _preview => ContactCard(
    id: widget.card?.id ?? 'new',
    fields: _fields,
    photoVersion: _removePhoto ? null : widget.card?.photoVersion,
  );
  bool _dirty = false;
  bool _submitted = false;
  bool get _pending => _saving.pending;
  CardImport? _importing;
  bool get _busy => _pending || _importing != null || _picking;
  String? _importError;
  String? _importNotice;
  bool _scannedNotes = false;
  String? _error;

  void _readLinks(CardFields fields) {
    final values = fields.contactLinks;
    for (final entry in _links.entries) {
      entry.value.text = values[entry.key] ?? '';
    }
  }

  String _encodeLinks(ContactGroup group) => group.encode({
    for (final service in group.services) service: _links[service]!.text,
  });

  CardFields get _fields => CardFields(
    draftId: widget.card == null ? _draftId : null,
    kind: _kind,
    fullName: _name.text,
    company: _company.text,
    position: _position.text,
    phone: _phone.text,
    email: _email.text,
    url: _url.text,
    address: _address.text,
    birthday: Birthday.fromInput(_birthday.text),
    socialProfile: _encodeLinks(ContactGroup.social),
    messenger: _encodeLinks(ContactGroup.messenger),
    notes: _notes.text,
    design: _design,
  );

  void _setDraft(Uint8List? bytes) {
    if (_draft case final old?) MemoryImage(old).evict();
    _draft = bytes;
  }

  @override
  void initState() {
    super.initState();
    _readLinks(_original);
    if (widget.importOnOpen case final source?) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _import(source, closeOnCancel: true);
      });
    } else if (widget.initialContacts case final contacts?) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _reviewContacts(contacts, closeOnCancel: true);
      });
    }
  }

  @override
  void dispose() {
    _setDraft(null);
    for (final field in _controllers) {
      field.dispose();
    }
    super.dispose();
  }

  void _changed([CardDesign? design]) {
    setState(() {
      if (design != null) _design = design;
      _dirty =
          _photoChanged ||
          _saved != null ||
          !mapEquals(_original.toJson(), _fields.toJson());
      _importError = null;
      _importNotice = null;
      _error = null;
    });
  }

  Future<void> _confirmExit() async {
    final discard = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        insetPadding: const EdgeInsets.all(24),
        title: const Text('Выйти без сохранения?'),
        content: Text(_saving.discardMessage),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Не сохранять'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Kit.ink),
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Остаться'),
          ),
        ],
      ),
    );
    if (mounted && discard == true) Navigator.pop(context, _saved);
  }

  Future<void> _import(CardImport source, {bool closeOnCancel = false}) async {
    if (_busy) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _importing = source;
      _importError = null;
      _importNotice = null;
    });
    final List<CardFields>? contacts;
    try {
      if (source == CardImport.qr) {
        final contact = await Navigator.of(context).push<CardFields>(
          MaterialPageRoute(builder: (_) => const QrScanner()),
        );
        contacts = contact == null ? null : [contact];
      } else {
        contacts = await VCardFiles.pick();
      }
    } on VCardTooLarge {
      _importError = 'Размер каждого файла VCF не должен превышать 5 МиБ.';
      return;
    } on FormatException {
      _importError = 'Не удалось прочитать контакты. Проверьте целостность файла VCF и кодировку UTF-8. Ничего не импортировано.';
      return;
    } catch (_) {
      _importError = source == CardImport.qr
          ? 'Не удалось открыть сканер. Попробуйте ещё раз.'
          : 'Не удалось открыть файл. Попробуйте ещё раз.';
      return;
    } finally {
      if (mounted) setState(() => _importing = null);
    }
    if (!mounted) return;
    if (contacts == null) {
      if (closeOnCancel) Navigator.pop(context);
      return;
    }
    await _reviewContacts(
      contacts,
      source: source,
      closeOnCancel: closeOnCancel,
    );
  }

  Future<void> _reviewContacts(
    List<CardFields> contacts, {
    CardImport? source,
    bool closeOnCancel = false,
  }) async {
    final hasDraft =
        _photoChanged ||
        _controllers.any((field) => field.text.trim().isNotEmpty);
    final result = await pickContacts(
      context,
      [
        for (final item in contacts)
          item.withDesign(_design, draftId: newCardId()),
      ],
      hasDraft: hasDraft,
      // The user already chose the entries in the system picker. A VCF
      // can contain the entire address book, so start with no rows checked.
      preselect: source != CardImport.vcf,
      onSave: (fields) => widget.onSave(fields, null),
    );
    if (!mounted) return;
    if (result == null) {
      if (closeOnCancel) Navigator.pop(context);
      return;
    }
    final fields = result.contact;
    if (fields == null) {
      final message = 'Добавлено визиток: ${result.added}';
      if (hasDraft) {
        setState(() {
          _importError = null;
          _importNotice = message;
        });
      } else {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(message)));
        Navigator.pop(context);
      }
      return;
    }
    _setDraft(null);
    _removed.clear();
    _draftId = fields.draftId ?? newCardId();
    _kind = fields.kind;
    _name.text = fields.fullName;
    _company.text = fields.company;
    _position.text = fields.position;
    _phone.text = fields.phone;
    _email.text = fields.email;
    _url.text = fields.url;
    _address.text = fields.address;
    _birthday.text = Birthday.display(fields.birthday);
    _readLinks(fields);
    _notes.text = fields.notes;
    _scannedNotes = source == CardImport.qr && fields.notes.isNotEmpty;
    _visible
      ..clear()
      ..addAll(_optional.where((field) => field.text.isNotEmpty));
    _changed();
    if (source == CardImport.qr) {
      _importNotice = 'Проверьте данные из QR-кода.';
    }
    if (_submitted) _form.currentState!.validate();
  }

  Future<void> _pickBirthday() async {
    FocusScope.of(context).unfocus();
    final now = DateTime.now().toUtc();
    final today = DateTime(now.year, now.month, now.day);
    final current = Birthday.parse(Birthday.fromInput(_birthday.text));
    final chosen = await showDatePicker(
      context: context,
      helpText: 'День рождения',
      initialDate: current != null && !current.isAfter(today) ? current : null,
      firstDate: DateTime(1),
      lastDate: today,
      initialDatePickerMode: current == null
          ? DatePickerMode.year
          : DatePickerMode.day,
    );
    if (mounted && chosen != null) {
      _birthday.text = Birthday.display(Birthday.iso(chosen));
    }
  }

  Future<void> _pickPhoto() async {
    FocusScope.of(context).unfocus();
    setState(() {
      _picking = true;
      _error = null;
    });
    try {
      final image = await PhotoFile.pick();
      if (image == null) return;
      if (!mounted) {
        image.dispose();
        return;
      }
      final bytes = await Navigator.push<Uint8List>(
        context,
        MaterialPageRoute(builder: (_) => PhotoCrop(image)),
      );
      if (mounted && bytes != null) {
        _setDraft(bytes);
        _removePhoto = false;
        _changed();
      }
    } on ApiFailure catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'Не удалось открыть фото. Выберите другой файл.',
        );
      }
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  Widget _photoField() => Row(
    children: [
      ExcludeSemantics(
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: _busy ? null : _pickPhoto,
          child: CardPhoto(
            _preview,
            size: 52,
            draft: _draft,
            fallback: Container(
              width: 52,
              height: 52,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                color: Kit.mist,
              ),
              child: const Icon(
                Icons.add_a_photo_outlined,
                color: Kit.secondary,
              ),
            ),
          ),
        ),
      ),
      const SizedBox(width: 8),
      Flexible(
        child: TextButton(
          onPressed: _busy ? null : _pickPhoto,
          child: Text(
            _hasPhoto ? 'Заменить фото' : 'Добавить фото',
            textAlign: TextAlign.center,
          ),
        ),
      ),
      if (_hasPhoto)
        IconButton(
          tooltip: 'Удалить фото',
          icon: const Icon(Icons.delete_outline_rounded),
          onPressed: _busy
              ? null
              : () {
                  _setDraft(null);
                  _removePhoto = _saving.needsPhotoDelete;
                  _changed();
                },
        ),
    ],
  );

  Future<void> _save() async {
    if (_busy) return;
    setState(() => _submitted = true);
    if (!validateAndFocus(_form.currentState!)) return;
    FocusScope.of(context).unfocus();
    setState(() => _error = null);
    try {
      final card = await _saving.save(
        _fields,
        changePhoto: _photoChanged,
        photo: _draft,
      );
      if (mounted) Navigator.of(context).pop(card);
    } on ApiFailure catch (error) {
      if (mounted) setState(() => _error = error.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.card != null || _saved != null;
    final width = MediaQuery.sizeOf(context).width;
    return PopScope<ContactCard>(
      canPop: !_busy && !_dirty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _dirty && !_busy) _confirmExit();
      },
      child: Scaffold(
        appBar: PageAppBar(
          title: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              widget.personal
                  ? 'Моя визитка'
                  : editing
                  ? 'Редактирование'
                  : 'Новая визитка',
            ),
          ),
        ),
        body: ActionPageBody(
          error: _error,
          action: _saveAction(editing),
          child: _formBody(width),
        ),
      ),
    );
  }

  Widget _designPanel(double width) => Panel(
    padding: EdgeInsets.symmetric(
      horizontal: width < 360 ? 16 : 20,
      vertical: 12,
    ),
    child: IgnorePointer(
      ignoring: _busy,
      child: CardDesignEditor(
        card: _preview,
        draft: _draft,
        onChanged: _changed,
      ),
    ),
  );

  Widget _saveAction(bool editing) => FilledButton(
    onPressed: _busy ? null : _save,
    child: _pending
        ? const ProgressGlyph(label: 'Сохраняем визитку')
        : Text(
            editing
                ? 'Сохранить изменения'
                : widget.personal
                ? 'Создать мою визитку'
                : 'Добавить визитку',
            textAlign: TextAlign.center,
          ),
  );

  Widget _kindOption(CardKind kind, String label, IconData icon) {
    final selected = _kind == kind;
    return Semantics(
      selected: selected,
      inMutuallyExclusiveGroup: true,
      child: TextButton(
        key: Key('card-kind-${kind.name}'),
        style: Kit.segmentStyle(selected)
            .copyWith(textStyle: const WidgetStatePropertyAll(Kit.action)),
        onPressed: _busy
            ? null
            : () {
                if (selected) return;
                FocusScope.of(context).unfocus();
                _kind = kind;
                _changed();
                if (_submitted) _form.currentState!.validate();
              },
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 20, color: selected ? Kit.accent : null),
              const SizedBox(width: 6),
              Text(label),
            ],
          ),
        ),
      ),
    );
  }

  Widget _nameField() => TextFormField(
    key: const Key('card-full-name'),
    controller: _name,
    focusNode: _name.focus,
    enabled: !_busy,
    textCapitalization: TextCapitalization.words,
    keyboardType: TextInputType.name,
    textInputAction: TextInputAction.next,
    decoration: InputDecoration(
      label: FieldLabel(_isCompany ? 'Контактное лицо' : 'Имя и фамилия *'),
      helperText: _isCompany ? null : 'Можно указать только имя.',
      helperMaxLines: 4,
    ),
    validator: (value) => InputRules.name(value, _kind),
  );

  Widget _companyField() => TextFormField(
    key: const Key('card-company'),
    controller: _company,
    focusNode: _company.focus,
    enabled: !_busy,
    textCapitalization: TextCapitalization.sentences,
    textInputAction: TextInputAction.next,
    decoration: InputDecoration(
      label: FieldLabel(_isCompany ? 'Название компании *' : 'Место работы'),
      helperText: _isCompany ? 'Достаточно названия компании.' : null,
      helperMaxLines: 4,
    ),
    validator: (value) => InputRules.company(value, _kind),
  );

  Widget _formBody(double width) {
    final padding = EdgeInsets.symmetric(
      horizontal: width < 360 ? 16 : 20,
      vertical: 16,
    );
    return Form(
      key: _form,
      onChanged: _changed,
      autovalidateMode: _submitted
          ? AutovalidateMode.onUserInteraction
          : AutovalidateMode.disabled,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!widget.personal && widget.card == null && _saved == null) ...[
            _importOptions(),
            const SizedBox(height: 12),
          ],
          if (_scannedNotes) ...[
            Panel(padding: padding, child: _notesField()),
            const SizedBox(height: 12),
          ],
          Panel(padding: padding, child: _identityFields()),
          const SizedBox(height: 12),
          Panel(padding: padding, child: _contactFields()),
          const SizedBox(height: 12),
          _designPanel(width),
          const SizedBox(height: 12),
          Panel(padding: padding, child: _extraFields()),
        ],
      ),
    );
  }

  Widget _identityFields() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Semantics(
        header: true,
        child: const Text('Данные визитки', style: Kit.heading),
      ),
      if (widget.personal) ...[
        const SizedBox(height: 6),
        Text(
          'В QR-код попадут имя, компания, должность, телефон, почта и сайт, если вы их укажете. Набор полей можно изменить при показе.',
          style: Kit.small.copyWith(color: Kit.secondary),
        ),
      ],
      const SizedBox(height: 12),
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        decoration: Kit.segmentTrack,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final options = [
              _kindOption(
                CardKind.person,
                'Человек',
                Icons.person_outline_rounded,
              ),
              _kindOption(CardKind.company, 'Компания', Icons.business_rounded),
            ];
            final text = MediaQuery.textScalerOf(context).scale(16);
            if (constraints.maxWidth < 15 * text) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: options,
              );
            }
            return Row(
              children: [for (final option in options) Expanded(child: option)],
            );
          },
        ),
      ),
      const SizedBox(height: 16),
      if (_isCompany) _companyField() else _nameField(),
      const SizedBox(height: 12),
      if (_isCompany) _nameField() else _companyField(),
      const SizedBox(height: 12),
      TextFormField(
        key: const Key('card-position'),
        controller: _position,
        focusNode: _position.focus,
        enabled: !_busy,
        textCapitalization: TextCapitalization.sentences,
        textInputAction: TextInputAction.next,
        onEditingComplete: _phone.focus.requestFocus,
        decoration: const InputDecoration(label: FieldLabel('Должность')),
        validator: (value) => InputRules.text(value, 120),
      ),
      const SizedBox(height: 12),
      _photoField(),
    ],
  );

  static final _importStyle = OutlinedButton.styleFrom(
    backgroundColor: Kit.white,
    textStyle: Kit.small.copyWith(fontWeight: FontWeight.w600),
    padding: const EdgeInsets.all(10),
  );

  Widget _importOptions() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      LayoutBuilder(
        builder: (context, bounds) {
          final em = MediaQuery.textScalerOf(context).scale(14);
          final sideBySide = bounds.maxWidth >= 24 * em;
          final actions = [
            OutlinedButton.icon(
              style: _importStyle,
              onPressed: _busy ? null : () => _import(CardImport.qr),
              icon: const Icon(Icons.qr_code_scanner_rounded, size: 22),
              // Keep "QR-код" together when the buttons span two lines.
              label: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: sideBySide && bounds.maxWidth < 30 * em
                      ? 7.5 * em
                      : double.infinity,
                ),
                child: const Text(
                  'Сканировать QR-код',
                  textAlign: TextAlign.center,
                ),
              ),
            ),
            OutlinedButton.icon(
              style: _importStyle,
              onPressed: _busy ? null : () => _import(CardImport.vcf),
              icon: _importing == CardImport.vcf
                  ? const ProgressGlyph(color: Kit.ink, label: 'Читаем файл')
                  : const Icon(Icons.file_upload_outlined, size: 22),
              label: const Text(
                'Импортировать из VCF',
                textAlign: TextAlign.center,
              ),
            ),
          ];
          if (!sideBySide) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 8,
              children: actions,
            );
          }
          return IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 10,
              children: [for (final action in actions) Expanded(child: action)],
            ),
          );
        },
      ),
      const SizedBox(height: 8),
      DeviceContactsButton(
        style: _importStyle,
        enabled: !_busy,
        onSelected: _reviewContacts,
        onFile: () => _import(CardImport.vcf),
      ),
      if (_importError case final error?) ...[
        const SizedBox(height: 12),
        ErrorNotice(error),
      ],
      if (_importNotice case final message?) ...[
        const SizedBox(height: 12),
        Semantics(
          liveRegion: true,
          child: Text(message, style: Kit.small, textAlign: TextAlign.center),
        ),
      ],
    ],
  );

  Widget _contactFields() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Semantics(
        header: true,
        child: const Text('Контакты', style: Kit.heading),
      ),
      const SizedBox(height: 12),
      TextFormField(
        key: const Key('card-phone'),
        controller: _phone,
        focusNode: _phone.focus,
        enabled: !_busy,
        keyboardType: TextInputType.phone,
        textInputAction: TextInputAction.next,
        decoration: const InputDecoration(
          label: FieldLabel('Телефон'),
          prefixIcon: Icon(Icons.phone_outlined, size: 20),
        ),
        validator: (value) => InputRules.text(value, 32),
      ),
      const SizedBox(height: 12),
      TextFormField(
        key: const Key('card-email'),
        controller: _email,
        focusNode: _email.focus,
        enabled: !_busy,
        keyboardType: TextInputType.emailAddress,
        autocorrect: false,
        textInputAction: TextInputAction.next,
        onEditingComplete: () => _nextContact(_email),
        decoration: const InputDecoration(
          label: FieldLabel('Электронная почта'),
          prefixIcon: Icon(Icons.mail_outline_rounded, size: 20),
        ),
        validator: (value) => InputRules.email(value, required: false),
      ),
    ],
  );

  // The keyboard's Next action skips photo, design and add/remove buttons.
  // Hardware Tab still reaches every control in the normal focus order.
  void _nextContact(FieldController current) {
    final next = _controllers
        .skip(_controllers.indexOf(current) + 1)
        .where(_visible.contains)
        .firstOrNull;
    if (next == null && _scannedNotes) {
      current.focus.unfocus();
    } else {
      (next ?? _notes).focus.requestFocus();
    }
  }

  Widget _extraFields() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Semantics(
        header: true,
        child: const Text('Дополнительно', style: Kit.heading),
      ),
      const SizedBox(height: 12),
      _optionalField(
        _url,
        'url',
        'URL',
        Icons.link_rounded,
        action: 'Добавить URL',
        keyboard: TextInputType.url,
        hint: 'https://example.com',
        validator: InputRules.url,
      ),
      _optionalField(
        _address,
        'address',
        'Адрес',
        Icons.place_outlined,
        action: 'Добавить адрес',
        keyboard: TextInputType.streetAddress,
      ),
      _optionalField(
        _birthday,
        'birthday',
        'День рождения',
        Icons.calendar_month_outlined,
        action: 'Добавить день рождения',
        keyboard: TextInputType.datetime,
        hint: 'ДД.ММ.ГГГГ',
        validator: (value) =>
            InputRules.birthday(Birthday.fromInput(value ?? '')),
      ),
      for (final group in ContactGroup.values) ..._linkFields(group),
      if (_links.entries.any((e) => e.key.meta && _visible.contains(e.value)))
        const Padding(
          padding: EdgeInsets.only(bottom: 12),
          child: MetaFootnote(),
        ),
      if (!_scannedNotes) _notesField(),
    ],
  );

  Iterable<Widget> _linkFields(ContactGroup group) sync* {
    final social = group == ContactGroup.social;
    final visible = group.services
        .where((s) => _visible.contains(_links[s]))
        .toList();
    for (final service in visible) {
      yield _optionalField(
        _links[service]!,
        service == ContactService.socialProfile
            ? 'social-profile'
            : service.name,
        service.label,
        social
            ? Icons.account_circle_outlined
            : Icons.chat_bubble_outline_rounded,
        hint: service.hint,
        validator: (value) =>
            InputRules.text(value, 512) ??
            (service == visible.last
                ? group.validate(_encodeLinks(group))
                : null),
      );
    }
    final available = group.services
        .where((s) => !visible.contains(s))
        .toList();
    if (available.isEmpty) return;
    yield Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: _addButton(
        social ? 'social-profile' : 'messenger',
        social ? 'Добавить профиль в соцсети' : 'Добавить мессенджер',
        () async {
          FocusScope.of(context).unfocus();
          final service = await pickContactService(context, group, available, {
            for (final s in available)
              if (_removed.containsKey(_links[s])) s,
          });
          if (!mounted || service == null) return;
          final field = _links[service]!;
          _visible.add(field);
          field.text = _removed.remove(field) ?? '';
          _changed();
          field.focus.requestFocus();
        },
      ),
    );
  }

  Widget _notesField() => TextFormField(
    key: const Key('card-notes'),
    controller: _notes,
    focusNode: _notes.focus,
    enabled: !_busy,
    keyboardType: TextInputType.multiline,
    textInputAction: TextInputAction.newline,
    textCapitalization: TextCapitalization.sentences,
    minLines: 3,
    maxLines: 8,
    decoration: const InputDecoration(
      label: FieldLabel('Заметки'),
      alignLabelWithHint: true,
      helperText: 'При экспорте заметки попадут в файл VCF.',
      helperMaxLines: 3,
    ),
    validator: InputRules.notes,
  );

  Widget _optionalField(
    FieldController field,
    String id,
    String label,
    IconData icon, {
    String? action,
    TextInputType keyboard = TextInputType.text,
    String? hint,
    FormFieldValidator<String>? validator,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: action == null || _visible.contains(field)
          ? TextFormField(
              key: Key('card-$id'),
              controller: field,
              focusNode: field.focus,
              enabled: !_busy,
              autocorrect: field == _address,
              keyboardType: keyboard,
              textInputAction: TextInputAction.next,
              onEditingComplete: () => _nextContact(field),
              decoration: InputDecoration(
                label: FieldLabel(label),
                hintText: hint,
                prefixIcon: field == _birthday
                    ? IconButton(
                        tooltip: 'Выбрать дату',
                        onPressed: _busy ? null : _pickBirthday,
                        icon: Icon(icon, size: 20),
                      )
                    : Icon(icon, size: 20),
                suffixIcon: IconButton(
                  tooltip: 'Убрать поле «$label»',
                  onPressed: _busy
                      ? null
                      : () {
                          field.focus.unfocus();
                          if (field.text.isNotEmpty) {
                            _removed[field] = field.text;
                          }
                          field.clear();
                          setState(() => _visible.remove(field));
                        },
                  icon: const Icon(Icons.close_rounded, size: 20),
                ),
              ),
              validator: validator ?? (value) => InputRules.text(value, 512),
            )
          : Row(
              children: [
                Expanded(
                  child: _addButton(id, action, () {
                    setState(() {
                      _removed.remove(field);
                      _visible.add(field);
                    });
                    field.focus.requestFocus();
                  }),
                ),
                if (_removed.containsKey(field))
                  IconButton(
                    tooltip: 'Вернуть поле «$label»',
                    onPressed: _busy
                        ? null
                        : () {
                            field.text = _removed.remove(field)!;
                            _visible.add(field);
                            _changed();
                            field.focus.requestFocus();
                          },
                    icon: const Icon(Icons.undo_rounded),
                  ),
              ],
            ),
    );
  }

  Widget _addButton(String id, String action, VoidCallback onPressed) =>
      TextButton.icon(
        key: Key('add-$id'),
        style: TextButton.styleFrom(
          alignment: Alignment.centerLeft,
          shape: const RoundedRectangleBorder(borderRadius: Kit.control),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          backgroundColor: Kit.fog,
          foregroundColor: Kit.ink,
        ),
        onPressed: _busy ? null : onPressed,
        icon: const Icon(Icons.add_circle_rounded, color: Kit.accent, size: 22),
        label: Text(action),
      );
}
