import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/cardholder_api.dart';
import '../../data/demo_api.dart';
import '../../data/wallet_preferences.dart';
import '../../ui/contact_field.dart';
import '../../ui/shared.dart';
import '../../ui/theme.dart';
import '../auth/recovery_screen.dart';
import 'card_palette.dart';
import 'contact_widgets.dart';
import 'face_pattern.dart';
import 'wallet_pocket.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({
    super.key,
    required this.email,
    required this.texture,
    required this.onTexture,
    required this.turnSound,
    required this.onTurnSound,
    required this.personalCard,
    required this.onOpenPersonal,
    required this.onEditPersonal,
    required this.loading,
    required this.onRetry,
    required this.demo,
    required this.persistence,
    required this.onReplayTour,
    required this.onCheckCode,
    required this.onIssueCode,
    required this.onChangePassword,
    required this.onLogout,
  });

  final String email;
  final WalletTexture texture;
  final ValueChanged<WalletTexture> onTexture;
  final bool turnSound;
  final ValueChanged<bool> onTurnSound;
  final ContactCard? personalCard;
  final VoidCallback onOpenPersonal;
  final VoidCallback onEditPersonal;
  final bool loading;
  final VoidCallback? onRetry;
  final bool demo;
  final DemoPersistence persistence;
  final VoidCallback onReplayTour;
  final Future<bool> Function() onCheckCode;
  final IssueCode onIssueCode;
  final ChangePassword onChangePassword;
  final Future<void> Function() onLogout;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  late Future<bool> _status = widget.onCheckCode();
  bool _pending = false;
  String? _error;

  Future<void> _changePassword() async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => RecoveryScreen.change(
          demo: widget.demo,
          onChange: widget.onChangePassword,
        ),
      ),
    );
    if (mounted && changed == true) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Пароль изменён')));
    }
  }

  Future<void> _issueCode(bool replace) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) =>
            RecoveryScreen.issue(replace: replace, onIssue: widget.onIssueCode),
      ),
    );
    if (mounted) _refreshStatus();
  }

  void _refreshStatus() {
    final status = widget.onCheckCode();
    setState(() {
      _status = status;
    });
  }

  Widget _recovery() => FutureBuilder<bool>(
    future: _status,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return Column(
          children: [
            const ErrorNotice('Не удалось проверить, есть ли резервный код.'),
            TextButton(
              onPressed: _refreshStatus,
              child: const Text('Повторить'),
            ),
          ],
        );
      }
      if (snapshot.connectionState != ConnectionState.done) {
        return const Center(
          child: ProgressGlyph(label: 'Проверяем резервный код'),
        );
      }
      final exists = snapshot.requireData;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                exists ? Icons.check_circle_outline_rounded : Icons.key_rounded,
                size: 20,
                color: exists ? Kit.success : Kit.secondary,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  exists ? 'Резервный код создан' : 'Резервного кода пока нет',
                  style: Kit.small.copyWith(fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            exists
                ? 'Если вы потеряли код, создайте новый. Старый перестанет действовать.'
                : 'Если забудете пароль, для входа понадобится код. Сохраните его заранее.',
            style: Kit.small.copyWith(color: Kit.secondary),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: exists ? Kit.mist : Kit.ink,
              foregroundColor: exists ? Kit.ink : Kit.white,
            ),
            onPressed: _pending ? null : () => _issueCode(exists),
            icon: Icon(
              exists ? Icons.refresh_rounded : Icons.add_rounded,
              size: 20,
            ),
            label: Text(
              exists ? 'Пересоздать резервный код' : 'Создать резервный код',
              textAlign: TextAlign.center,
            ),
          ),
        ],
      );
    },
  );

  Widget _myCard() {
    final card = widget.personalCard;
    if (card == null) {
      return Panel(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: widget.loading
            ? const Center(
                child: ProgressGlyph(label: 'Загружаем личную визитку'),
              )
            : widget.onRetry != null
            ? _action(
                Icons.refresh_rounded,
                'Загрузить мою визитку повторно',
                widget.onRetry!,
              )
            : _action(
                Icons.badge_outlined,
                'Создать мою визитку',
                widget.onEditPersonal,
              ),
      );
    }

    final palette = CardPalette.forCard(card);
    final ink = palette.ink;
    return Material(
      color: palette.base,
      borderRadius: Kit.sheet,
      clipBehavior: Clip.antiAlias,
      child: Ink(
        decoration: BoxDecoration(gradient: palette.gradient),
        child: InkWell(
          key: const Key('profile-card'),
          onTap: _pending ? null : widget.onOpenPersonal,
          child: CustomPaint(
            painter: FacePattern.design(card.fields.design, ink),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 12, 16),
              child: Row(
                children: [
                  DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: ink.withValues(alpha: .8),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(2),
                      child: ContactAvatar(card, size: 52),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Моя визитка',
                          style: Kit.small.copyWith(color: ink),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          card.fields.displayName,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: Kit.title.copyWith(
                            color: ink,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (card.organizationLine.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            card.organizationLine,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: Kit.small.copyWith(color: ink),
                          ),
                        ],
                      ],
                    ),
                  ),
                  IconButton.filled(
                    tooltip: 'Редактировать мою визитку',
                    onPressed: _pending ? null : widget.onEditPersonal,
                    style: IconButton.styleFrom(
                      backgroundColor: Kit.white,
                      foregroundColor: Kit.ink,
                    ),
                    icon: const Icon(Icons.edit_outlined, size: 20),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _chooseTexture() async {
    final chosen = await showModalBottomSheet<WalletTexture>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      constraints: const BoxConstraints(maxWidth: 520),
      backgroundColor: Kit.white,
      builder: (context) => SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text('Фактура картхолдера', style: Kit.heading),
                  ),
                  IconButton(
                    tooltip: 'Закрыть',
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              Text(
                'Для всех стопок',
                style: Kit.small.copyWith(color: Kit.secondary),
              ),
              const SizedBox(height: 12),
              for (final texture in WalletTexture.values)
                ListTile(
                  key: ValueKey(texture),
                  selected: texture == widget.texture,
                  selectedTileColor: Kit.accentSoft,
                  selectedColor: Kit.accent,
                  shape: const RoundedRectangleBorder(
                    borderRadius: Kit.control,
                  ),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 10),
                  minVerticalPadding: 8,
                  leading: SizedBox(
                    width: MediaQuery.sizeOf(context).width < 360 ? 74 : 104,
                    height: 44,
                    child: WalletPocket(texture: texture),
                  ),
                  title: Text(texture.label, style: Kit.action),
                  trailing: texture == widget.texture
                      ? const Icon(Icons.check_rounded)
                      : null,
                  onTap: () => Navigator.pop(context, texture),
                ),
            ],
          ),
        ),
      ),
    );
    if (mounted && chosen != null) widget.onTexture(chosen);
  }

  Future<void> _logout() async {
    setState(() {
      _pending = true;
      _error = null;
    });
    try {
      await widget.onLogout();
    } on ApiFailure catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _pending = false);
    }
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final gutter = Kit.gutter(constraints.maxWidth);
      return SingleChildScrollView(
        padding: EdgeInsets.symmetric(horizontal: gutter, vertical: 24),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const PageHeading('Профиль'),
                const SizedBox(height: 16),
                _myCard(),
                const SizedBox(height: 12),
                Material(
                  color: Kit.white,
                  shape: const RoundedRectangleBorder(
                    borderRadius: Kit.sheet,
                    side: BorderSide(color: Kit.stroke, width: 0),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    children: [
                      ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 4,
                        ),
                        leading: SizedBox(
                          width: 58,
                          height: 32,
                          child: WalletPocket(texture: widget.texture),
                        ),
                        title: const Text(
                          'Фактура картхолдера',
                          style: Kit.action,
                        ),
                        subtitle: Text(
                          widget.texture.label,
                          style: Kit.small.copyWith(color: Kit.secondary),
                        ),
                        trailing: const Icon(
                          Icons.chevron_right_rounded,
                          color: Kit.secondary,
                        ),
                        onTap: _pending ? null : _chooseTexture,
                      ),
                      const Divider(height: 1, indent: 16, endIndent: 16),
                      SwitchListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                        ),
                        title: const Text(
                          'Звук перелистывания',
                          style: Kit.action,
                        ),
                        value: widget.turnSound,
                        onChanged: _pending ? null : widget.onTurnSound,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Panel(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                  child: Column(
                    children: [
                      ContactField(
                        'Электронная почта',
                        widget.email,
                        copyLabel: 'Скопировать почту',
                      ),
                      const SizedBox(height: 12),
                      const Divider(),
                      _action(
                        Icons.lock_outline_rounded,
                        'Сменить пароль',
                        _changePassword,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Panel(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Semantics(
                        header: true,
                        child: const Text(
                          'Восстановление пароля',
                          style: Kit.heading,
                        ),
                      ),
                      const SizedBox(height: 8),
                      _recovery(),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Panel(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 4,
                  ),
                  child: Column(
                    children: [
                      _action(
                        Icons.replay_rounded,
                        'Повторить обучение',
                        widget.onReplayTour,
                      ),
                      const Divider(),
                      if (_error case final error?) ErrorNotice(error),
                      _action(
                        Icons.logout_rounded,
                        'Выйти',
                        _logout,
                        logout: true,
                      ),
                    ],
                  ),
                ),
                if (widget.demo)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Row(
                          children: [
                            Icon(
                              Icons.info_outline_rounded,
                              size: 20,
                              color: Kit.secondary,
                            ),
                            SizedBox(width: 8),
                            Expanded(
                              child: Text('Деморежим', style: Kit.action),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(switch (widget.persistence) {
                          DemoPersistence.cardsAndSession => 'Вход сохранится, пока вы не выйдете из аккаунта. Визитки и фото останутся в этом браузере.',
                          DemoPersistence.cards => 'Визитки и фото сохраняются в этом браузере. При следующем открытии войдите снова.',
                          DemoPersistence.memory =>
                            kIsWeb
                                ? 'После обновления страницы придётся войти снова. Изменения сбросятся.'
                                : 'При перезапуске приложения все изменения сбросятся.',
                        }, style: Kit.small.copyWith(color: Kit.secondary)),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
    },
  );

  Widget _action(
    IconData icon,
    String label,
    VoidCallback onTap, {
    bool logout = false,
  }) {
    final color = logout ? Kit.accent : Kit.ink;
    return Material(
      color: Kit.white,
      child: ListTile(
        contentPadding: EdgeInsets.zero,
        minLeadingWidth: 24,
        horizontalTitleGap: 12,
        shape: const RoundedRectangleBorder(borderRadius: Kit.control),
        leading: Icon(icon, size: 22, color: color),
        title: Text(label, style: Kit.action.copyWith(color: color)),
        trailing: logout
            ? (_pending
                  ? const ProgressGlyph(label: 'Выходим из аккаунта')
                  : null)
            : const Icon(Icons.chevron_right_rounded, color: Kit.secondary),
        onTap: _pending ? null : onTap,
      ),
    );
  }
}
