import 'package:material_ui/material_ui.dart';

import '../../ui/shared.dart';
import '../../ui/theme.dart';
import 'tour_art.dart';

const _steps = [
  (
    title: 'Добавьте визитку',
    body:
        'Нажмите «+» и введите имя человека или название компании. '
        'Здесь же можно перенести контакты из адресной книги.',
    art: TourArt.add,
  ),
  (
    title: 'Стопки и избранное',
    body:
        'Откройте визитку и нажмите «Добавить в стопку». '
        'Чтобы сохранить её в избранном, нажмите звёздочку.',
    art: TourArt.stacks,
  ),
  (
    title: 'Обмен по QR-коду',
    body:
        'Нажмите значок QR-кода под визиткой и выберите, чем поделиться. '
        'Чтобы принять визитку, нажмите «Сканировать QR-код».',
    art: TourArt.share,
  ),
];

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _pages = PageController();
  int _index = 0;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _goTo(int page) {
    if (MediaQuery.disableAnimationsOf(context)) {
      _pages.jumpToPage(page);
    } else {
      _pages.animateToPage(
        page,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOutCubic,
      );
    }
  }

  void _close() {
    if (ModalRoute.isCurrentOf(context) == true) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final wide = size.width >= 560 && size.height >= 540;
    final short = size.height < 500;
    return PopScope(
      canPop: _index == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _index > 0) _goTo(_index - 1);
      },
      child: Scaffold(
        backgroundColor: wide ? Kit.mist : Kit.white,
        body: SafeArea(
          minimum: wide ? const EdgeInsets.all(24) : EdgeInsets.zero,
          child: Center(
            child: Container(
              constraints: BoxConstraints(
                maxWidth: short ? 800 : 500,
                maxHeight: 800,
              ),
              decoration: BoxDecoration(
                color: Kit.white,
                borderRadius: wide ? Kit.sheet : null,
              ),
              padding: EdgeInsets.symmetric(vertical: short ? 4 : 16),
              child: Column(
                children: [
                  _header(),
                  Expanded(
                    child: PageView.builder(
                      controller: _pages,
                      itemCount: _steps.length,
                      onPageChanged: (index) => setState(() => _index = index),
                      itemBuilder: (_, index) => _Slide(index),
                    ),
                  ),
                  const SizedBox(height: 8),
                  _progress(),
                  SizedBox(height: short ? 8 : 24),
                  _actions(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  bool get _last => _index == _steps.length - 1;

  Widget _header() => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 20),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        if (MediaQuery.textScalerOf(context).scale(16) > 22)
          const BrandMark()
        else
          const Flexible(child: BrandTitle()),
        const SizedBox(width: 8),
        Expanded(
          child: Align(
            alignment: Alignment.centerRight,
            child: _last
                ? IconButton(
                    tooltip: 'Закрыть',
                    onPressed: _close,
                    icon: const Icon(Icons.close_rounded),
                  )
                : TextButton(
                    onPressed: _close,
                    style: TextButton.styleFrom(foregroundColor: Kit.secondary),
                    child: const Text('Пропустить'),
                  ),
          ),
        ),
      ],
    ),
  );

  Widget _actions() => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 24),
    child: Row(
      children: [
        if (_index > 0) ...[
          IconButton.outlined(
            tooltip: 'Назад',
            onPressed: () => _goTo(_index - 1),
            style: IconButton.styleFrom(
              minimumSize: const Size.square(52),
              shape: const RoundedRectangleBorder(borderRadius: Kit.control),
              side: const BorderSide(color: Kit.stroke),
            ),
            icon: const Icon(Icons.arrow_back_rounded),
          ),
          const SizedBox(width: 12),
        ],
        Expanded(
          child: FilledButton(
            onPressed: _last ? _close : () => _goTo(_index + 1),
            child: Text(_last ? 'Готово' : 'Далее'),
          ),
        ),
      ],
    ),
  );

  Widget _progress() => Semantics(
    liveRegion: true,
    label: 'Шаг ${_index + 1} из ${_steps.length}',
    child: Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var i = 0; i < _steps.length; i++)
          AnimatedContainer(
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : const Duration(milliseconds: 200),
            margin: const EdgeInsets.symmetric(horizontal: 4),
            width: _index == i ? 28 : 8,
            height: 8,
            decoration: BoxDecoration(
              color: _index == i ? Kit.accent : Kit.stroke,
              borderRadius: Kit.control,
            ),
          ),
      ],
    ),
  );
}

class _Slide extends StatelessWidget {
  const _Slide(this.index);
  final int index;

  @override
  Widget build(BuildContext context) {
    final step = _steps[index];
    return LayoutBuilder(
      builder: (context, constraints) {
        final horizontal = constraints.maxWidth > 500;
        final align = horizontal ? TextAlign.start : TextAlign.center;
        final copy = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text(
                step.title,
                textAlign: align,
                style: Kit.display.copyWith(
                  fontSize: constraints.maxWidth < 360 || horizontal ? 21 : 24,
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              step.body,
              textAlign: align,
              style: Kit.body.copyWith(color: Kit.secondary),
            ),
          ],
        );
        return SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: 24,
                vertical: horizontal ? 8 : 16,
              ),
              child: horizontal
                  ? Row(
                      children: [
                        Expanded(flex: 2, child: step.art),
                        const SizedBox(width: 24),
                        Expanded(flex: 3, child: copy),
                      ],
                    )
                  : Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        SizedBox(
                          height: (constraints.maxHeight * .48).clamp(100, 260),
                          child: step.art,
                        ),
                        const SizedBox(height: 24),
                        copy,
                      ],
                    ),
            ),
          ),
        );
      },
    );
  }
}
