import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../data/cardholder_api.dart';
import '../../data/photo_cache.dart';

class PhotoScope extends InheritedWidget {
  const PhotoScope({super.key, required this.cache, required super.child});
  final PhotoCache cache;

  static PhotoCache? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<PhotoScope>()?.cache;

  @override
  bool updateShouldNotify(PhotoScope oldWidget) => oldWidget.cache != cache;
}

class CardPhoto extends StatelessWidget {
  const CardPhoto(
    this.card, {
    super.key,
    required this.size,
    required this.fallback,
    this.draft,
  });
  final ContactCard card;
  final double size;
  final Widget fallback;
  final Uint8List? draft;

  Widget _image(Uint8List bytes) => ExcludeSemantics(
    child: ClipOval(
      child: Image.memory(
        bytes,
        width: size,
        height: size,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => fallback,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    if (draft case final data?) return _image(data);
    if (card.photoVersion == null) return fallback;
    final cache = PhotoScope.of(context);
    if (cache == null) return fallback;
    return FutureBuilder<Uint8List>(
      key: ValueKey((card.id, card.photoVersion)),
      future: cache.load(card),
      builder: (_, result) =>
          result.hasData ? _image(result.requireData) : fallback,
    );
  }
}
