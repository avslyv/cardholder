import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:path_provider/path_provider.dart';

import 'photo_cache.dart';

PhotoDisk openPhotoDisk(String session) => FilePhotoDisk(() async {
  final root = await getTemporaryDirectory();
  final key = sha256.convert(utf8.encode(session));
  return Directory('${root.path}/cardholder-photos/$key');
});

/// Keep at most 128 JPEGs (8 MiB). Serialize file operations so a pending
/// write cannot repopulate the directory after sign-out.
class FilePhotoDisk implements PhotoDisk {
  FilePhotoDisk(this._directory);
  final Future<Directory> Function() _directory;
  Directory? _root;
  Future<void> _tail = Future.value();
  List<String>? _keys;

  Future<T?> _run<T>(
    Future<T> Function(Directory dir, List<String> keys) action,
  ) {
    final task = _tail.then<T?>((_) async {
      try {
        final dir = _root ??= await _directory();
        if (_keys == null) {
          final files = await dir.exists()
              ? await dir
                    .list(followLinks: false)
                    .where((file) => file is File)
                    .toList()
              : <FileSystemEntity>[];
          _keys = files.map((file) => file.uri.pathSegments.last).toList();
        }
        return await action(dir, _keys!);
      } catch (_) {
        // A missing, full or OS-evicted cache must never prevent display.
        _keys = null;
        return null;
      }
    });
    _tail = task.then((_) {});
    return task;
  }

  @override
  Future<Uint8List?> read(String key) => _run<Uint8List?>((dir, keys) async {
    if (!keys.remove(key)) return null;
    keys.add(key);
    final file = File('${dir.path}/$key');
    if (await file.length() > 65536) return null;
    return file.readAsBytes();
  });

  @override
  Future<void> put(String key, Uint8List data) => _run((dir, keys) async {
    await dir.create(recursive: true);
    keys.remove(key);
    while (keys.length >= 128) {
      await File('${dir.path}/${keys.removeAt(0)}').delete();
    }
    await File('${dir.path}/$key').writeAsBytes(data);
    keys.add(key);
  });

  @override
  Future<void> retain(Set<String> keep) => _run((dir, keys) async {
    if (keep.isEmpty && await dir.exists()) {
      await dir.delete(recursive: true);
      keys.clear();
      return;
    }
    for (final key in keys.where((k) => !keep.contains(k)).toList()) {
      await File('${dir.path}/$key').delete();
      keys.remove(key);
    }
  });
}
