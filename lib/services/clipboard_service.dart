import 'package:flutter/foundation.dart';

import 'file_ops.dart';
import 'settings_service.dart';

enum ClipboardAction { copy, cut }

class ClipboardItem {
  ClipboardItem({required this.paths, required this.action});
  final List<String> paths;
  final ClipboardAction action;
}

/// What a paste did, so a move can be undone.
class PasteResult {
  const PasteResult(this.message, {this.moves = const {}});
  final String message;

  /// For a move: new path → old path.
  final Map<String, String> moves;
}

/// Copy / cut / paste across folders.
class ClipboardService extends ChangeNotifier {
  ClipboardService._();
  static final instance = ClipboardService._();

  ClipboardItem? _item;

  bool get hasItem => _item != null;
  ClipboardItem? get item => _item;
  bool contains(String path) => _item?.paths.contains(path) ?? false;

  void copy(Iterable<String> paths) {
    _item = ClipboardItem(paths: paths.toList(), action: ClipboardAction.copy);
    notifyListeners();
  }

  void cut(Iterable<String> paths) {
    _item = ClipboardItem(paths: paths.toList(), action: ClipboardAction.cut);
    notifyListeners();
  }

  void clear() {
    _item = null;
    notifyListeners();
  }

  /// Pastes into [destination].
  Future<PasteResult> paste(String destination) async {
    final item = _item;
    if (item == null) return const PasteResult('Nothing to paste');
    final moves = <String, String>{};

    var done = 0;
    final errors = <String>[];
    final changed = <String>[];

    for (final source in item.paths) {
      final name = source.substring(source.lastIndexOf('/') + 1);
      if (item.action == ClipboardAction.cut && source.substring(0, source.lastIndexOf('/')) == destination) {
        continue; // already here
      }
      if (destination == source || destination.startsWith('$source/')) {
        errors.add('$name: cannot put a folder inside itself');
        continue;
      }
      final target = FileOps.uniquePath(destination, name);
      try {
        if (item.action == ClipboardAction.copy) {
          await FileOps.copyEntity(source, target);
        } else {
          await FileOps.moveEntity(source, target);
          changed.add(source);
          moves[target] = source;
        }
        changed.add(target);
        done++;
      } catch (e) {
        errors.add('$name: $e');
      }
    }

    if (item.action == ClipboardAction.cut) _item = null;
    await SettingsService.instance.favoritesMoved({for (final e in moves.entries) e.value: e.key});
    await FileOps.changed(changed);
    notifyListeners();

    final verb = item.action == ClipboardAction.copy ? 'copied' : 'moved';
    final message = errors.isEmpty
        ? '$done item${done == 1 ? '' : 's'} $verb'
        : '$done $verb, ${errors.length} failed: ${errors.first}';
    return PasteResult(message, moves: moves);
  }

  /// Moves items back where they came from (Undo of a move).
  Future<void> undoMoves(Map<String, String> moves) async {
    final changed = <String>[];
    for (final MapEntry(key: now, value: before) in moves.entries) {
      try {
        await FileOps.moveEntity(now, before);
        changed..add(now)..add(before);
      } catch (_) {}
    }
    await SettingsService.instance.favoritesMoved(moves);
    await FileOps.changed(changed);
  }
}

