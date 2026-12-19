import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum SortBy { name, date, size }

/// Order of photos and videos in the gallery. Only [newest] and [oldest]
/// are split into days.
enum GallerySort { newest, oldest, largest, name }

class SettingsService extends ChangeNotifier {
  static const _keySortBy = 'sort_by';
  static const _keyShowHidden = 'show_hidden';
  static const _keyThemeMode = 'theme_mode';
  static const _keyGridView = 'grid_view';
  static const _keyGalleryColumns = 'gallery_columns';
  static const _keyGallerySort = 'gallery_sort';
  static const _keyUseTrash = 'use_trash';
  static const _keyFavorites = 'favorites';
  static const _keyVideoPositions = 'video_positions';

  static SettingsService? _instance;
  static SettingsService get instance => _instance!;

  final SharedPreferences _prefs;
  SettingsService._(this._prefs);

  static Future<void> init() async {
    _instance = SettingsService._(await SharedPreferences.getInstance());
  }

  SortBy get sortBy => SortBy.values.asNameMap()[_prefs.getString(_keySortBy)] ?? SortBy.name;
  Future<void> setSortBy(SortBy value) => _set(() => _prefs.setString(_keySortBy, value.name));

  bool get showHidden => _prefs.getBool(_keyShowHidden) ?? false;
  Future<void> setShowHidden(bool value) => _set(() => _prefs.setBool(_keyShowHidden, value));

  /// 'light', 'dark' or 'system'.
  String get themeMode => _prefs.getString(_keyThemeMode) ?? 'system';
  Future<void> setThemeMode(String value) => _set(() => _prefs.setString(_keyThemeMode, value));

  /// Folder view as a grid instead of a list.
  bool get gridView => _prefs.getBool(_keyGridView) ?? false;
  Future<void> setGridView(bool value) => _set(() => _prefs.setBool(_keyGridView, value));

  int get galleryColumns => _prefs.getInt(_keyGalleryColumns) ?? 3;
  Future<void> setGalleryColumns(int value) => _set(() => _prefs.setInt(_keyGalleryColumns, value));

  GallerySort get gallerySort => GallerySort.values.asNameMap()[_prefs.getString(_keyGallerySort)] ?? GallerySort.newest;
  Future<void> setGallerySort(GallerySort value) => _set(() => _prefs.setString(_keyGallerySort, value.name));

  /// Deleting moves to the Trash instead of removing at once.
  bool get useTrash => _prefs.getBool(_keyUseTrash) ?? true;
  Future<void> setUseTrash(bool value) => _set(() => _prefs.setBool(_keyUseTrash, value));

  // ── Favorites ──

  List<String> get favorites => _prefs.getStringList(_keyFavorites) ?? const [];
  bool isFavorite(String path) => favorites.contains(path);

  Future<void> toggleFavorite(String path) {
    final list = List.of(favorites);
    list.contains(path) ? list.remove(path) : list.insert(0, path);
    return _set(() => _prefs.setStringList(_keyFavorites, list));
  }

  /// Keeps favorites right after a rename or move (also for files inside a
  /// renamed folder), and drops deleted ones.
  Future<void> favoritesMoved(Map<String, String?> moves) async {
    final list = favorites;
    if (list.isEmpty) return;
    final updated = <String>[];
    var changed = false;
    for (final f in list) {
      String? next = f;
      for (final MapEntry(key: from, value: to) in moves.entries) {
        if (f == from) {
          next = to;
        } else if (f.startsWith('$from/')) {
          next = to == null ? null : '$to${f.substring(from.length)}';
        } else {
          continue;
        }
        changed = true;
        break;
      }
      if (next != null) updated.add(next);
    }
    if (changed) await _set(() => _prefs.setStringList(_keyFavorites, updated));
  }

  // ── Where each video was left off ──

  Map<String, int> get _videoPositions {
    try {
      return (jsonDecode(_prefs.getString(_keyVideoPositions) ?? '{}') as Map).cast<String, int>();
    } catch (_) {
      return {};
    }
  }

  Duration? videoPosition(String path) {
    final ms = _videoPositions[path];
    return ms == null ? null : Duration(milliseconds: ms);
  }

  /// Remembers [position], or forgets it when null. Keeps the last 100.
  Future<void> setVideoPosition(String path, Duration? position) async {
    final map = _videoPositions..remove(path);
    if (position != null) map[path] = position.inMilliseconds;
    final trimmed = Map.fromEntries(map.entries.toList().reversed.take(100).toList().reversed);
    await _prefs.setString(_keyVideoPositions, jsonEncode(trimmed));
  }

  Future<void> _set(Future<bool> Function() write) async {
    await write();
    notifyListeners();
  }
}
