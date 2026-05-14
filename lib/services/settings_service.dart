import 'package:shared_preferences/shared_preferences.dart';

class SettingsService {
  static const _keySortBy = 'sort_by';
  static const _keyShowHidden = 'show_hidden';
  static const _keyThemeMode = 'theme_mode';

  static SettingsService? _instance;
  static SettingsService get instance => _instance!;

  final SharedPreferences _prefs;
  SettingsService._(this._prefs);

  static Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    _instance = SettingsService._(prefs);
  }

  // Sort
  String get sortBy => _prefs.getString(_keySortBy) ?? 'name';
  Future<void> setSortBy(String value) => _prefs.setString(_keySortBy, value);

  // Hidden files
  bool get showHidden => _prefs.getBool(_keyShowHidden) ?? false;
  Future<void> setShowHidden(bool value) => _prefs.setBool(_keyShowHidden, value);

  // Theme
  String get themeMode => _prefs.getString(_keyThemeMode) ?? 'system';
  Future<void> setThemeMode(String value) => _prefs.setString(_keyThemeMode, value);
}