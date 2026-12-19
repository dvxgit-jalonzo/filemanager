import 'dart:io';
import 'dart:isolate';

import 'package:archive/archive_io.dart';

import 'package:flutter/foundation.dart';
import 'package:open_filex/open_filex.dart';
import 'package:share_plus/share_plus.dart';

import 'media_service.dart';
import 'settings_service.dart';
import 'trash_service.dart';

/// Ticks whenever files change, so open screens can reload.
class FileEvents extends ChangeNotifier {
  FileEvents._();
  static final instance = FileEvents._();
  void bump() => notifyListeners();
}

/// What a delete did: the trash entries (for Undo) or nothing if the files
/// were removed for good, and how many failed.
class RemoveResult {
  const RemoveResult({this.trashed = const [], this.failed = 0, required this.count});
  final List<TrashEntry> trashed;
  final int failed;
  final int count;
  bool get toTrash => trashed.isNotEmpty;
}

class FileOps {
  static String nameOf(String path) => path.substring(path.lastIndexOf('/') + 1);

  /// [dir]/[name], or "name (1).ext", "name (2).ext"… if that is taken.
  static String uniquePath(String dir, String name) {
    var target = '$dir/$name';
    if (FileSystemEntity.typeSync(target) == FileSystemEntityType.notFound) return target;

    final dot = name.lastIndexOf('.');
    final isFile = dot > 0 && FileSystemEntity.isFileSync('$dir/$name');
    final base = isFile ? name.substring(0, dot) : name;
    final ext = isFile ? name.substring(dot) : '';
    var n = 1;
    do {
      target = '$dir/$base ($n)$ext';
      n++;
    } while (FileSystemEntity.typeSync(target) != FileSystemEntityType.notFound);
    return target;
  }

  static Future<void> copyEntity(String source, String target) async {
    if (await FileSystemEntity.isDirectory(source)) {
      await Directory(target).create(recursive: true);
      await for (final e in Directory(source).list()) {
        await copyEntity(e.path, '$target/${nameOf(e.path)}');
      }
    } else {
      await File(source).copy(target);
    }
  }

  static Future<void> moveEntity(String source, String target) async {
    final type = await FileSystemEntity.type(source);
    try {
      if (type == FileSystemEntityType.directory) {
        await Directory(source).rename(target);
      } else {
        await File(source).rename(target);
      }
    } on FileSystemException {
      // Different volume: copy, then remove the original.
      await copyEntity(source, target);
      await _deleteOne(source);
    }
  }

  static Future<void> _deleteOne(String path) async {
    if (await FileSystemEntity.isDirectory(path)) {
      await Directory(path).delete(recursive: true);
    } else {
      await File(path).delete();
    }
  }

  /// Deletes the way the user chose: to the Trash (default) or for good.
  static Future<RemoveResult> remove(Iterable<String> paths, {Progress? onProgress}) async {
    final list = paths.toList();
    if (!SettingsService.instance.useTrash || list.every(TrashService.isInTrash)) {
      final failed = await deletePermanently(list, onProgress: onProgress);
      return RemoveResult(failed: failed, count: list.length - failed);
    }
    try {
      final trashed = await TrashService.instance.moveToTrash(list, onProgress: onProgress);
      onProgress?.call(list.length, list.length);
      await SettingsService.instance.favoritesMoved({for (final p in list) p: null});
      await changed(list);
      return RemoveResult(trashed: trashed, failed: list.length - trashed.length, count: trashed.length);
    } catch (_) {
      // Trash not possible here (e.g. read-only SD card on old Android).
      final failed = await deletePermanently(list, onProgress: onProgress);
      return RemoveResult(failed: failed, count: list.length - failed);
    }
  }

  /// Puts trashed items back (the Undo of [remove]).
  static Future<void> restore(List<TrashEntry> entries, {Progress? onProgress}) async {
    final restored = await TrashService.instance.restore(entries, onProgress: onProgress);
    onProgress?.call(entries.length, entries.length);
    await changed(restored);
  }

  /// Deletes [paths] for good; returns how many failed.
  static Future<int> deletePermanently(Iterable<String> paths, {Progress? onProgress}) async {
    var failed = 0;
    final gone = <String>[];
    final list = paths.toList();
    for (final (i, p) in list.indexed) {
      onProgress?.call(i, list.length);
      try {
        await _deleteOne(p);
        gone.add(p);
      } catch (_) {
        failed++;
      }
    }
    onProgress?.call(list.length, list.length);
    await SettingsService.instance.favoritesMoved({for (final p in gone) p: null});
    await changed(gone);
    return failed;
  }

  /// Renames and returns the new path. Throws if the name is taken or bad.
  static Future<String> rename(String path, String newName) async {
    final name = newName.trim();
    if (name.isEmpty || name.contains('/')) throw const FormatException('Invalid name');
    final target = '${path.substring(0, path.lastIndexOf('/'))}/$name';
    if (target == path) return path;
    if (FileSystemEntity.typeSync(target) != FileSystemEntityType.notFound) {
      throw const FormatException('A file with that name already exists');
    }
    await moveEntity(path, target);
    await SettingsService.instance.favoritesMoved({path: target});
    await changed([path, target]);
    return target;
  }

  static Future<String> createFolder(String parent, String name) async {
    final clean = name.trim();
    if (clean.isEmpty || clean.contains('/')) throw const FormatException('Invalid name');
    final dir = Directory('$parent/$clean');
    if (await dir.exists()) throw const FormatException('That folder already exists');
    await dir.create();
    FileEvents.instance.bump();
    return dir.path;
  }

  // ── Archives ──

  static const _extractable = ['.zip', '.tar', '.tar.gz', '.tgz', '.tar.bz2', '.tbz', '.tar.xz', '.txz'];

  static bool canExtract(String path) {
    final lower = path.toLowerCase();
    return _extractable.any(lower.endsWith);
  }

  /// Extracts next to the archive, into a folder named after it. Returns the
  /// folder.
  static Future<String> extract(String archive) async {
    final parent = archive.substring(0, archive.lastIndexOf('/'));
    var base = nameOf(archive);
    for (final ext in _extractable) {
      if (base.toLowerCase().endsWith(ext)) {
        base = base.substring(0, base.length - ext.length);
        break;
      }
    }
    final target = uniquePath(parent, base.isEmpty ? 'Extracted' : base);
    await Isolate.run(() async {
      await Directory(target).create(recursive: true);
      await extractFileToDisk(archive, target);
    });
    await changed([target]);
    return target;
  }

  /// Zips [paths] into [destDir] (one item: "name.zip", more: "Archive.zip").
  /// Returns the zip's path.
  static Future<String> compress(List<String> paths, String destDir) async {
    final first = nameOf(paths.first);
    final dot = first.lastIndexOf('.');
    final base = paths.length == 1 ? (dot > 0 && isFileSafe(paths.first) ? first.substring(0, dot) : first) : 'Archive';
    final zipPath = uniquePath(destDir, '$base.zip');
    await Isolate.run(() async {
      final encoder = ZipFileEncoder()..create(zipPath);
      for (final p in paths) {
        if (FileSystemEntity.isDirectorySync(p)) {
          await encoder.addDirectory(Directory(p));
        } else {
          await encoder.addFile(File(p));
        }
      }
      await encoder.close();
    });
    await changed([zipPath]);
    return zipPath;
  }

  static bool isFileSafe(String path) => FileSystemEntity.isFileSync(path);

  /// Most files one share sends; a bigger folder is better sent as a ZIP.
  static const shareLimit = 100;

  /// Shares the files, and the files inside any folders. Returns a message
  /// to show when nothing could be shared, or null when the share sheet opened.
  static Future<String?> share(Iterable<String> paths) async {
    final files = <String>[];
    for (final path in paths) {
      if (FileSystemEntity.isFileSync(path)) {
        files.add(path);
      } else if (FileSystemEntity.isDirectorySync(path)) {
        try {
          await for (final e in Directory(path).list(recursive: true, followLinks: false)) {
            if (e is File && !e.uri.pathSegments.any((s) => s.startsWith('.'))) files.add(e.path);
            if (files.length > shareLimit) break;
          }
        } on FileSystemException {
          // A folder we can't read is skipped.
        }
      }
      if (files.length > shareLimit) {
        return 'Too many files to share at once. Compress to ZIP, then share the ZIP.';
      }
    }
    if (files.isEmpty) return 'Nothing to share: the folder is empty';
    try {
      await SharePlus.instance.share(ShareParams(files: files.map(XFile.new).toList()));
      return null;
    } catch (_) {
      return 'Could not open the share menu';
    }
  }

  /// Opens with another app. Returns an error message, or null if it opened.
  static Future<String?> openExternal(String path) async {
    final result = await OpenFilex.open(path);
    return result.type == ResultType.done ? null : result.message;
  }

  /// Folder size, counted in the background.
  static Future<(int bytes, int files)> folderSize(String path) => compute(_folderSize, path);

  static (int, int) _folderSize(String path) {
    var bytes = 0;
    var files = 0;
    try {
      for (final e in Directory(path).listSync(recursive: true, followLinks: false)) {
        if (e is File) {
          files++;
          try {
            bytes += e.lengthSync();
          } catch (_) {}
        }
      }
    } catch (_) {}
    return (bytes, files);
  }

  /// Refresh MediaStore and tell open screens.
  static Future<void> changed(Iterable<String> paths) async {
    await MediaService.instance.scan(paths);
    FileEvents.instance.bump();
  }
}
