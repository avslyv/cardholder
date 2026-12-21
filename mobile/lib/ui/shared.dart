import 'package:material_ui/material_ui.dart';

import 'theme.dart';

class FieldController extends TextEditingController {
  FieldController({super.text});

  final focus = FocusNode();

  @override
  void dispose() {
    focus.dispose();
    super.dispose();
  }
}

/// Keep the entire label readable when the field also has leading or
/// trailing actions. The editable value retains the system text scale.
class FieldLabel extends StatelessWidget {
  const FieldLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => FittedBox(
    fit: BoxFit.scaleDown,
    alignment: AlignmentDirectional.centerStart,
    child: Text(text),
  );
}

bool validateAndFocus(FormState form) {
  final invalid = form.validateGranularly();
  if (invalid.isEmpty) return true;
  final first = invalid.first;
  if (first.widget case TextFormField(controller: FieldController controller)) {
    controller.focus.requestFocus();
  }
  // Wait for the error text to take up space before revealing the field.
  WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!first.mounted) return;
    final field = first.context.findRenderObject();
    final viewport = Scrollable.maybeOf(first.context)?.context
        .findRenderObject();
    if (field is RenderBox && viewport is RenderBox) {
      final top = field.localToGlobal(Offset.zero, ancestor: viewport).dy;
      if (top >= 0 && top + field.size.height <= viewport.size.height) return;
    }
    Scrollable.ensureVisible(
      first.context,
      alignment: .25,
      duration: MediaQuery.disableAnimationsOf(first.context)
          ? Duration.zero
          : const Duration(milliseconds: 180),
    );
  });
  return false;
}

class PageHeading extends StatelessWidget {
  const PageHeading(this.title, {super.key, this.size = 32});

  final String title;
  final double size;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: FittedBox(
      fit: BoxFit.scaleDown,
      alignment: AlignmentDirectional.centerStart,
      child: Text(title, style: Kit.display.copyWith(fontSize: size)),
    ),
  );
}

class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.size = 32});

  static const image = ResizeImage(
    AssetImage('assets/brand/symbol.png'),
    width: 46,
    useLogicalSize: true,
  );
  final double size;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Image(
        image: image,
        height: size,
        width: size,
        filterQuality: FilterQuality.high,
      ),
    );
  }
}

class BrandTitle extends StatelessWidget {
  const BrandTitle({super.key, this.large = false});

  final bool large;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      final stacked = !large && bounds.maxWidth < 124;
      return FittedBox(
        fit: BoxFit.scaleDown,
        child: Flex(
          direction: stacked ? Axis.vertical : Axis.horizontal,
          mainAxisSize: MainAxisSize.min,
          spacing: stacked ? 2 : (large ? 12 : 8),
          children: [
            BrandMark(size: stacked ? 24 : (large ? 46 : 32)),
            Text(
              'Картхолдер',
              style: Kit.title.copyWith(
                color: Kit.ink,
                fontSize: stacked ? 14 : (large ? 27 : 20),
                fontWeight: FontWeight.w600,
                letterSpacing: stacked ? -.25 : -.55,
              ),
            ),
          ],
        ),
      );
    },
  );
}

class Panel extends StatelessWidget {
  const Panel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(24),
    this.radius = Kit.sheet,
  });

  final Widget child;
  final EdgeInsets padding;
  final BorderRadius radius;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Kit.white,
        borderRadius: radius,
        border: Border.all(color: Kit.stroke, width: 0),
      ),
      child: Padding(padding: padding, child: child),
    );
  }
}

/// Keep the back button and actions over the page, with a full-width background.
class PageAppBar extends StatelessWidget implements PreferredSizeWidget {
  const PageAppBar({
    super.key,
    required this.title,
    this.actions,
    this.showBack = true,
    this.contentWidth = Kit.pageWidth,
  });

  final Widget title;
  final List<Widget>? actions;
  final bool showBack;
  final double contentWidth;

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  @override
  Widget build(BuildContext context) {
    final width =
        MediaQuery.sizeOf(context).width -
        MediaQuery.paddingOf(context).horizontal;
    final desktop = width >= Kit.desktopWidth;
    final margin = desktop ? (width - contentWidth) / 2 : 0.0;
    return AppBar(
      automaticallyImplyLeading: showBack,
      leadingWidth: desktop ? margin + kMinInteractiveDimension : null,
      leading: desktop && showBack
          ? Padding(
              padding: EdgeInsetsDirectional.only(start: margin),
              child: const BackButton(),
            )
          : null,
      title: title,
      actions: actions,
      actionsPadding: EdgeInsetsDirectional.only(end: margin),
    );
  }
}

class PageAction extends StatelessWidget {
  const PageAction({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.sizeOf(context).width < Kit.desktopWidth) return child;
    return Center(
      heightFactor: 1,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: Kit.pageWidth / 2),
        child: child,
      ),
    );
  }
}

/// Keep the action in reach, and let it scroll with the content when
/// the keyboard or large text leaves too little room for both.
class ActionPageBody extends StatelessWidget {
  const ActionPageBody({
    super.key,
    required this.child,
    required this.action,
    this.error,
  });

  final Widget child;
  final Widget action;
  final String? error;

  @override
  Widget build(BuildContext context) => SafeArea(
    bottom: false,
    child: LayoutBuilder(
      builder: (context, constraints) {
        final gutter = Kit.gutter(constraints.maxWidth);
        final textHeight = MediaQuery.textScalerOf(context).scale(16);
        final bottom = MediaQuery.paddingOf(context).bottom;
        final pinned =
            constraints.maxHeight - bottom >= 180 + 6 * textHeight &&
            textHeight <= 36;
        final footer = Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (error case final message?) ...[
              ErrorNotice(message),
              const SizedBox(height: 8),
            ],
            PageAction(child: action),
          ],
        );
        return Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: EdgeInsets.fromLTRB(
                  gutter,
                  16,
                  gutter,
                  pinned ? 16 : 16 + bottom,
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: Kit.pageWidth),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        child,
                        if (!pinned) ...[const SizedBox(height: 16), footer],
                      ],
                    ),
                  ),
                ),
              ),
            ),
            if (pinned)
              Container(
                width: double.infinity,
                decoration: const BoxDecoration(
                  color: Kit.white,
                  border: Border(top: BorderSide(color: Kit.stroke, width: 0)),
                ),
                padding: EdgeInsets.fromLTRB(gutter, 12, gutter, 12 + bottom),
                child: Center(
                  child: SizedBox(width: Kit.pageWidth, child: footer),
                ),
              ),
          ],
        );
      },
    ),
  );
}

class ErrorNotice extends StatelessWidget {
  const ErrorNotice(this.message, {super.key});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      child: DecoratedBox(
        decoration: const BoxDecoration(
          color: Kit.accentSoft,
          borderRadius: Kit.control,
        ),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              const Icon(Icons.error_outline, size: 18, color: Kit.accent),
              const SizedBox(width: 8),
              Expanded(
                child: Text(message, style: Kit.small.copyWith(color: Kit.ink)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class ProgressGlyph extends StatelessWidget {
  const ProgressGlyph({super.key, this.color, this.label});

  final Color? color;
  final String? label;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: 18,
    child: CircularProgressIndicator(
      strokeWidth: 2,
      color: color,
      semanticsLabel: label,
    ),
  );
}
