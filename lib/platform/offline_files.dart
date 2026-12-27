import 'dart:io';

import 'package:path_provider/path_provider.dart';

/// Where the offline copies live: one text per name.
abstract class OfflineFiles {
  Future<String?> read(String name);
  Future<void> write(String name, String text);
  Future<Iterable<String>> names();
  Future<void> delete(String name);
  Future<void> clear();
}

class MemoryOfflineFiles implements OfflineFiles {
  final values = <String, String>{};

  @override
  Future<String?> read(String name) async => values[name];

  @override
  Future<void> write(String name, String text) async => values[name] = text;

  @override
  Future<Iterable<String>> names() async => [...values.keys];

  @override
  Future<void> delete(String name) async => values.remove(name);

  @override
  Future<void> clear() async => values.clear();
}

/// Files in the app's own folder, which other apps cannot read.
class PhoneOfflineFiles implements OfflineFiles {
  PhoneOfflineFiles({Future<Directory> Function()? parent})
    : _parent = parent ?? getApplicationSupportDirectory;

  final Future<Directory> Function() _parent;
  late final _folder = _parent().then((d) => Directory('${d.path}/offline'));

  static const _ending = '.json';

  Future<File> _file(String name) async =>
      File('${(await _folder).path}/${Uri.encodeComponent(name)}$_ending');

  @override
  Future<String?> read(String name) async {
    final file = await _file(name);
    return await file.exists() ? file.readAsString() : null;
  }

  /// Written beside and moved over, so a kill half way leaves the old one.
  @override
  Future<void> write(String name, String text) async {
    final file = await _file(name);
    await file.parent.create(recursive: true);
    final beside = File('${file.path}.new');
    await beside.writeAsString(text, flush: true);
    await beside.rename(file.path);
  }

  @override
  Future<Iterable<String>> names() async {
    final folder = await _folder;
    if (!await folder.exists()) return const [];
    return [
      await for (final file in folder.list())
        if (file.path.endsWith(_ending))
          Uri.decodeComponent(
            file.uri.pathSegments.last.replaceAll(_ending, ''),
          ),
    ];
  }

  @override
  Future<void> delete(String name) async {
    final file = await _file(name);
    if (await file.exists()) await file.delete();
  }

  @override
  Future<void> clear() async {
    final folder = await _folder;
    if (await folder.exists()) await folder.delete(recursive: true);
  }
}
