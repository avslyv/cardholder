import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

import 'cardholder_api.dart';
import 'vcard.dart';

abstract final class VCardFiles {
  static const maxBytes = 5 * 1024 * 1024;

  // Fold and UTF-8 encode each record before measuring. Never split a contact.
  static Iterable<Uint8List> parts(Iterable<CardFields> contacts) sync* {
    final part = BytesBuilder(copy: false);
    for (final fields in contacts) {
      final record = VCard.encode(fields);
      if (record.length > maxBytes) throw const VCardTooLarge();
      if (part.length + record.length > maxBytes) yield part.takeBytes();
      part.add(record);
    }
    if (part.isNotEmpty) yield part.takeBytes();
  }

  static Future<List<CardFields>?> pick() async {
    final files = await FilePicker.pickFiles(
      dialogTitle: 'Выбрать файлы VCF',
      type: FileType.custom,
      allowedExtensions: const ['vcf'],
    );
    if (files.isEmpty) return null;
    final contacts = <CardFields>[];
    for (final file in files) {
      final bytes = BytesBuilder(copy: false);
      await for (final chunk in file.readAsByteStream()) {
        if (bytes.length + chunk.length > maxBytes) {
          throw const VCardTooLarge();
        }
        bytes.add(chunk);
      }
      contacts.addAll(VCard.decode(bytes.takeBytes()));
    }
    return contacts;
  }

  static Future<Uri?> savePart(Uint8List bytes, int number, int total) =>
      FilePicker.saveFile(
        dialogTitle: 'Сохранить все визитки',
        fileName: total == 1 ? 'Визитки.vcf' : 'Визитки-$number-из-$total.vcf',
        mimeType: 'text/vcard',
        bytes: bytes,
      );

  static Future<Uri?> save(CardFields fields) {
    final safeName = fields.displayName
        .replaceAll(RegExp(r'[/\\:*?"<>|\x00-\x1f]'), '_')
        .replaceFirst(RegExp(r'^[.\s]+'), '')
        .trim();
    final name = safeName.isEmpty
        ? 'contact'
        : String.fromCharCodes(safeName.runes.take(60));
    return FilePicker.saveFile(
      dialogTitle: 'Сохранить визитку',
      fileName: '$name.vcf',
      mimeType: 'text/vcard',
      bytes: VCard.encode(fields),
    );
  }
}

class VCardTooLarge implements Exception {
  const VCardTooLarge();
}
