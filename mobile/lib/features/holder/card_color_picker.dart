import 'package:material_ui/material_ui.dart';

import '../../ui/theme.dart';
import 'card_palette.dart';

class CardColorPicker extends StatefulWidget {
  const CardColorPicker(this.initial, {super.key});

  final Color initial;

  @override
  State<CardColorPicker> createState() => _CardColorPickerState();
}

class _CardColorPickerState extends State<CardColorPicker> {
  late HSVColor _hsv = HSVColor.fromColor(widget.initial);
  late final _hex = TextEditingController(
    text: CardPalette.hex(widget.initial),
  );
  static final _valid = RegExp(r'^#?[0-9a-fA-F]{6}$');

  @override
  void dispose() {
    _hex.dispose();
    super.dispose();
  }

  void _pick(HSVColor next) {
    setState(() {
      _hsv = next;
      _hex.text = CardPalette.hex(next.toColor());
    });
  }

  void _type(String value) {
    setState(() {
      if (_valid.hasMatch(value)) {
        final rgb = int.parse(value.replaceFirst('#', ''), radix: 16);
        _hsv = HSVColor.fromColor(Color(0xFF000000 | rgb));
      }
    });
  }

  void _confirm() {
    if (_valid.hasMatch(_hex.text)) {
      Navigator.pop(context, CardPalette.hex(_hsv.toColor()));
    }
  }

  @override
  Widget build(BuildContext context) {
    final valid = _valid.hasMatch(_hex.text);
    final hue = HSVColor.fromAHSV(1, _hsv.hue, 1, 1).toColor();
    final color = _hsv.toColor();
    return AlertDialog(
      scrollable: true,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      title: const Text('Свой цвет'),
      content: SizedBox(
        width: 320,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _Spectrum(
              key: const Key('color-square'),
              height: 164,
              x: _hsv.saturation,
              y: 1 - _hsv.value,
              color: color,
              gradient: LinearGradient(colors: [Kit.white, hue]),
              onPick: (x, y) => _pick(_hsv.withSaturation(x).withValue(1 - y)),
            ),
            _Spectrum(
              key: const Key('color-hue'),
              height: 48,
              x: _hsv.hue / 360,
              color: hue,
              gradient: LinearGradient(
                colors: [
                  for (int i = 0; i <= 6; i++)
                    HSVColor.fromAHSV(1, i * 60, 1, 1).toColor(),
                ],
              ),
              onPick: (x, _) => _pick(_hsv.withHue(x * 360)),
            ),
            const SizedBox(height: 8),
            TextField(
              key: const Key('color-hex'),
              controller: _hex,
              onChanged: _type,
              onSubmitted: (_) => _confirm(),
              autocorrect: false,
              enableSuggestions: false,
              textCapitalization: TextCapitalization.characters,
              decoration: InputDecoration(
                labelText: 'Код цвета',
                hintText: '#D9002B',
                errorText: valid
                    ? null
                    : 'Введите 6 знаков от 0 до 9 и от A до F',
                prefixIcon: Center(
                  widthFactor: 1,
                  child: Container(
                    width: 26,
                    height: 26,
                    decoration: BoxDecoration(
                      color: color,
                      shape: BoxShape.circle,
                      border: Border.all(color: Kit.stroke),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Отмена'),
        ),
        FilledButton(
          onPressed: valid ? _confirm : null,
          child: const Text('Выбрать'),
        ),
      ],
    );
  }
}

class _Spectrum extends StatelessWidget {
  const _Spectrum({
    super.key,
    required this.height,
    required this.x,
    this.y,
    required this.color,
    required this.gradient,
    required this.onPick,
  });

  final double height;
  final double x;
  final double? y;
  final Color color;
  final LinearGradient gradient;
  final void Function(double, double) onPick;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: height,
    child: LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        void pick(Offset point) => onPick(
          (point.dx / width).clamp(0, 1),
          (point.dy / height).clamp(0, 1),
        );
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (event) => pick(event.localPosition),
          onPanUpdate: (event) => pick(event.localPosition),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                top: y == null ? 16 : 0,
                bottom: y == null ? 16 : 0,
                child: Container(
                  decoration: BoxDecoration(
                    gradient: gradient,
                    borderRadius: Kit.control,
                  ),
                  foregroundDecoration: y == null
                      ? null
                      : const BoxDecoration(
                          borderRadius: Kit.control,
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [Colors.transparent, Colors.black],
                          ),
                        ),
                ),
              ),
              Positioned(
                left: width * x - 10,
                top: height * (y ?? .5) - 10,
                child: Container(
                  height: 20,
                  width: 20,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: color,
                    border: Border.all(color: Kit.white, width: 3),
                    boxShadow: const [
                      BoxShadow(color: Colors.black45, blurRadius: 4),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    ),
  );
}
