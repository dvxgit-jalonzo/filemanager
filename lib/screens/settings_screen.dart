import 'package:flutter/material.dart';
import '../services/settings_service.dart';

class SettingsScreen extends StatefulWidget {
  final VoidCallback onSettingsChanged;
  const SettingsScreen({super.key, required this.onSettingsChanged});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _settings = SettingsService.instance;

  late String _sortBy;
  late bool _showHidden;
  late String _themeMode;

  @override
  void initState() {
    super.initState();
    _sortBy = _settings.sortBy;
    _showHidden = _settings.showHidden;
    _themeMode = _settings.themeMode;
  }

  Future<void> _setSortBy(String value) async {
    await _settings.setSortBy(value);
    setState(() => _sortBy = value);
    widget.onSettingsChanged();
  }

  Future<void> _setShowHidden(bool value) async {
    await _settings.setShowHidden(value);
    setState(() => _showHidden = value);
    widget.onSettingsChanged();
  }

  Future<void> _setThemeMode(String value) async {
    await _settings.setThemeMode(value);
    setState(() => _themeMode = value);
    widget.onSettingsChanged();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        children: [
          _SectionHeader('Appearance'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'light', icon: Icon(Icons.light_mode_outlined), label: Text('Light')),
                ButtonSegment(value: 'system', icon: Icon(Icons.brightness_auto_outlined), label: Text('System')),
                ButtonSegment(value: 'dark', icon: Icon(Icons.dark_mode_outlined), label: Text('Dark')),
              ],
              selected: {_themeMode},
              onSelectionChanged: (s) => _setThemeMode(s.first),
            ),
          ),
          const Divider(height: 32),
          _SectionHeader('Files'),
          SwitchListTile(
            title: const Text('Show hidden files'),
            subtitle: const Text('Files and folders starting with a dot'),
            secondary: const Icon(Icons.visibility_outlined),
            value: _showHidden,
            onChanged: _setShowHidden,
          ),
          const Divider(height: 32),
          _SectionHeader('Default Sort'),
          RadioListTile<String>(
            title: const Text('Name'),
            secondary: const Icon(Icons.sort_by_alpha_outlined),
            value: 'name',
            groupValue: _sortBy,
            onChanged: (v) => _setSortBy(v!),
          ),
          RadioListTile<String>(
            title: const Text('Date modified'),
            secondary: const Icon(Icons.calendar_today_outlined),
            value: 'date',
            groupValue: _sortBy,
            onChanged: (v) => _setSortBy(v!),
          ),
          RadioListTile<String>(
            title: const Text('Size'),
            secondary: const Icon(Icons.data_usage_outlined),
            value: 'size',
            groupValue: _sortBy,
            onChanged: (v) => _setSortBy(v!),
          ),
          const Divider(height: 32),
          _SectionHeader('About'),
          ListTile(
            leading: const Icon(Icons.info_outline),
            title: const Text('File Manager'),
            subtitle: const Text('v1.0.0 — Personal build'),
          ),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  const _SectionHeader(this.title);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: Text(
        title,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: Theme.of(context).colorScheme.primary,
          letterSpacing: 0.8,
        ),
      ),
    );
  }
}