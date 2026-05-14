import 'dart:io';

enum ClipboardAction { copy, cut }

class ClipboardItem {
  final List<FileSystemEntity> entities;
  final ClipboardAction action;

  ClipboardItem({required this.entities, required this.action});
}

class ClipboardService {
  static final ClipboardService instance = ClipboardService._();
  ClipboardService._();

  ClipboardItem? _item;

  bool get hasItem => _item != null;
  ClipboardItem? get item => _item;

  void copy(List<FileSystemEntity> entities) {
    _item = ClipboardItem(entities: entities, action: ClipboardAction.copy);
  }

  void cut(List<FileSystemEntity> entities) {
    _item = ClipboardItem(entities: entities, action: ClipboardAction.cut);
  }

  void clear() => _item = null;

  Future<PasteResult> paste(String destinationPath) async {
    if (_item == null) return PasteResult(success: false, message: 'Nothing to paste');

    final results = <String>[];
    final errors = <String>[];

    for (final entity in _item!.entities) {
      final name = entity.path.split('/').last;
      final destPath = _resolveDestPath(destinationPath, name, entity);

      try {
        if (_item!.action == ClipboardAction.copy) {
          await _copyEntity(entity, destPath);
          results.add(name);
        } else {
          await entity.rename(destPath);
          results.add(name);
        }
      } catch (e) {
        errors.add('$name: $e');
      }
    }

    // Clear clipboard after cut
    if (_item!.action == ClipboardAction.cut && errors.isEmpty) {
      clear();
    }

    if (errors.isEmpty) {
      return PasteResult(
        success: true,
        message: '${results.length} item(s) ${_item?.action == ClipboardAction.copy ? "copied" : "moved"}',
      );
    } else {
      return PasteResult(
        success: false,
        message: '${errors.length} error(s): ${errors.first}',
      );
    }
  }

  String _resolveDestPath(String destDir, String name, FileSystemEntity entity) {
    var targetPath = '$destDir/$name';
    var counter = 1;

    // Avoid overwriting — auto-rename if exists
    while (FileSystemEntity.typeSync(targetPath) != FileSystemEntityType.notFound) {
      final parts = name.split('.');
      if (parts.length > 1 && entity is File) {
        final ext = parts.last;
        final base = parts.sublist(0, parts.length - 1).join('.');
        targetPath = '$destDir/$base ($counter).$ext';
      } else {
        targetPath = '$destDir/$name ($counter)';
      }
      counter++;
    }

    return targetPath;
  }

  Future<void> _copyEntity(FileSystemEntity entity, String destPath) async {
    if (entity is File) {
      await entity.copy(destPath);
    } else if (entity is Directory) {
      await _copyDirectory(entity, destPath);
    }
  }

  Future<void> _copyDirectory(Directory source, String destPath) async {
    final dest = Directory(destPath);
    await dest.create(recursive: true);

    await for (final entity in source.list()) {
      final name = entity.path.split('/').last;
      if (entity is File) {
        await entity.copy('$destPath/$name');
      } else if (entity is Directory) {
        await _copyDirectory(entity, '$destPath/$name');
      }
    }
  }
}

class PasteResult {
  final bool success;
  final String message;
  PasteResult({required this.success, required this.message});
}