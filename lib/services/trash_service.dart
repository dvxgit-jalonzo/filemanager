import 'dart:convert';
import 'dart:io';

import 'media_service.dart';

/// One item in the trash.
/// Reports work done so far: [done] of [total] items.
typedef Progress = void Function(int done, int total);

class TrashEntry {
  TrashEntry({
    required this.id,
    required this.name,
    required this.originalPath,
    required this.trashPath,
    required this.deletedAt,
    required this.size,
    required this.isDir,
  });

  final String id;
  final String name;
  final String originalPath;
  final String trashPath;
  final DateTime deletedAt;
  final int size;
  final bool isDir;

  DateTime get expiresAt => deletedAt.add(TrashService.keepFor);
  int get daysLeft => expiresAt.difference(DateTime.now()).inDays.clamp(0, TrashService.keepFor.inDays);

  Map<String, Object> toJson() => {
        'id': id,
        'name': name,
        'original': originalPath,
        'trash': trashPath,
        'deletedAt': deletedAt.millisecondsSinceEpoch,
        'size': size,
        'isDir': isDir,
      };

  static TrashEntry fromJson(Map<String, dynamic> j) => TrashEntry(
        id: j['id'] as String,
        name: j['name'] as String,
        originalPath: j['original'] as String,
        trashPath: j['trash'] as String,
        deletedAt: DateTime.fromMillisecondsSinceEpoch(j['deletedAt'] as int),
        size: (j['size'] as num?)?.toInt() ?? 0,
        isDir: j['isDir'] == true,
      );
}

/// A recycle bin: deleted files are moved into a hidden ".FileManagerTrash"
/// folder on the same storage (a rename, so it is instant), and removed for
/// good after [keepFor]. Works for folders and every file type, from
/// Android 8 on.
class TrashService {
  TrashService._();
  static final instance = TrashService._();

  static const keepFor = Duration(days: 30);
  static const folderName = '.FileManagerTrash';
  static const _indexName = '.index.json';

  /// The storage root that holds [path], e.g. /storage/emulated/0 or
  /// /storage/1234-ABCD.
  static String volumeOf(String path) {
    if (path.startsWith(MediaService.root)) return MediaService.root;
    for (final v in MediaService.instance.volumes) {
      if (path == v.path || path.startsWith('${v.path}/')) return v.path;
    }
    final parts = path.split('/'); // ['', 'storage', 'XXXX-XXXX', ...]
    return parts.length > 2 ? parts.take(3).join('/') : MediaService.root;
  }

  static bool isInTrash(String path) => path.contains('/$folderName/') || path.endsWith('/$folderName');

  Iterable<String> get _volumes => {MediaService.root, ...MediaService.instance.volumes.map((v) => v.path)};

  Directory _dirFor(String volume) => Directory('$volume/$folderName');

  Future<Directory> _ensureDir(String volume) async {
    final dir = _dirFor(volume);
    if (!await dir.exists()) {
      await dir.create(recursive: true);
      // Keep gallery apps from showing what is in here.
      await File('${dir.path}/.nomedia').create();
    }
    return dir;
  }

  Future<List<TrashEntry>> _readIndex(String volume) async {
    final file = File('${_dirFor(volume).path}/$_indexName');
    try {
      if (!await file.exists()) return [];
      final list = jsonDecode(await file.readAsString()) as List;
      return list.map((e) => TrashEntry.fromJson(e as Map<String, dynamic>)).toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> _writeIndex(String volume, List<TrashEntry> entries) async {
    final dir = await _ensureDir(volume);
    final file = File('${dir.path}/$_indexName');
    final tmp = File('${file.path}.tmp');
    await tmp.writeAsString(jsonEncode(entries.map((e) => e.toJson()).toList()));
    await tmp.rename(file.path);
  }

  /// Everything in the trash, newest first. Drops entries whose file is gone.
  Future<List<TrashEntry>> list() async {
    final all = <TrashEntry>[];
    for (final v in _volumes) {
      final entries = await _readIndex(v);
      final alive = entries.where((e) => FileSystemEntity.typeSync(e.trashPath) != FileSystemEntityType.notFound).toList();
      if (alive.length != entries.length) await _writeIndex(v, alive);
      all.addAll(alive);
    }
    all.sort((a, b) => b.deletedAt.compareTo(a.deletedAt));
    return all;
  }

  /// Moves [paths] into the trash. Returns the new entries (for Undo).
  Future<List<TrashEntry>> moveToTrash(Iterable<String> paths, {Progress? onProgress}) async {
    final byVolume = <String, List<TrashEntry>>{};
    final now = DateTime.now();
    final list = paths.toList();
    var n = 0;
    for (final (i, path) in list.indexed) {
      onProgress?.call(i, list.length);
      final type = FileSystemEntity.typeSync(path);
      if (type == FileSystemEntityType.notFound) continue;
      final volume = volumeOf(path);
      final dir = await _ensureDir(volume);
      final name = path.substring(path.lastIndexOf('/') + 1);
      final id = '${now.microsecondsSinceEpoch}_${n++}';
      final target = '${dir.path}/$id';
      final isDir = type == FileSystemEntityType.directory;
      final size = isDir ? 0 : File(path).lengthSync();

      if (isDir) {
        await Directory(path).rename(target);
      } else {
        await File(path).rename(target);
      }
      byVolume.putIfAbsent(volume, () => []).add(TrashEntry(
            id: id,
            name: name,
            originalPath: path,
            trashPath: target,
            deletedAt: now,
            size: size,
            isDir: isDir,
          ));
    }
    final added = <TrashEntry>[];
    for (final MapEntry(key: volume, value: entries) in byVolume.entries) {
      await _writeIndex(volume, [...await _readIndex(volume), ...entries]);
      added.addAll(entries);
    }
    return added;
  }

  /// Puts entries back where they were (with "(1)" if the name is taken).
  /// Returns the restored paths.
  Future<List<String>> restore(Iterable<TrashEntry> entries, {Progress? onProgress}) async {
    final restored = <String>[];
    final ids = <String>{};
    final list = entries.toList();
    for (final (i, e) in list.indexed) {
      onProgress?.call(i, list.length);
      final parent = e.originalPath.substring(0, e.originalPath.lastIndexOf('/'));
      await Directory(parent).create(recursive: true);
      var target = e.originalPath;
      if (FileSystemEntity.typeSync(target) != FileSystemEntityType.notFound) {
        target = _unique(parent, e.name, isDir: e.isDir);
      }
      try {
        if (e.isDir) {
          await Directory(e.trashPath).rename(target);
        } else {
          await File(e.trashPath).rename(target);
        }
        restored.add(target);
        ids.add(e.id);
      } catch (_) {}
    }
    await _forget(ids);
    return restored;
  }

  Future<void> deleteForever(Iterable<TrashEntry> entries, {Progress? onProgress}) async {
    final ids = <String>{};
    final list = entries.toList();
    for (final (i, e) in list.indexed) {
      onProgress?.call(i, list.length);
      try {
        if (e.isDir) {
          await Directory(e.trashPath).delete(recursive: true);
        } else {
          await File(e.trashPath).delete();
        }
      } catch (_) {}
      ids.add(e.id);
    }
    await _forget(ids);
  }

  Future<void> empty() async => deleteForever(await list());

  /// Removes what has been in the trash longer than [keepFor].
  Future<void> purgeExpired() async {
    final now = DateTime.now();
    final expired = (await list()).where((e) => now.isAfter(e.expiresAt));
    if (expired.isNotEmpty) await deleteForever(expired.toList());
  }

  Future<void> _forget(Set<String> ids) async {
    if (ids.isEmpty) return;
    for (final v in _volumes) {
      final entries = await _readIndex(v);
      final kept = entries.where((e) => !ids.contains(e.id)).toList();
      if (kept.length != entries.length) await _writeIndex(v, kept);
    }
  }

  static String _unique(String dir, String name, {required bool isDir}) {
    final dot = name.lastIndexOf('.');
    final base = !isDir && dot > 0 ? name.substring(0, dot) : name;
    final ext = !isDir && dot > 0 ? name.substring(dot) : '';
    var n = 1;
    String target;
    do {
      target = '$dir/$base ($n)$ext';
      n++;
    } while (FileSystemEntity.typeSync(target) != FileSystemEntityType.notFound);
    return target;
  }
}
