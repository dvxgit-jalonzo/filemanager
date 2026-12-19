import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

import '../services/settings_service.dart';
import '../widgets/common.dart';
import 'trash_screen.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = SettingsService.instance;
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListenableBuilder(
        listenable: settings,
        builder: (context, _) => ListView(
          padding: const EdgeInsets.only(bottom: 32),
          children: [
            const SectionTitle('Appearance', padding: EdgeInsets.fromLTRB(20, 8, 20, 12)),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'light', icon: Icon(Icons.light_mode_rounded), label: Text('Light')),
                  ButtonSegment(value: 'system', icon: Icon(Icons.brightness_auto_rounded), label: Text('Auto')),
                  ButtonSegment(value: 'dark', icon: Icon(Icons.dark_mode_rounded), label: Text('Dark')),
                ],
                selected: {settings.themeMode},
                onSelectionChanged: (s) => settings.setThemeMode(s.first),
              ),
            ),
            const SectionTitle('Folders'),
            SwitchListTile(
              title: const Text('Show hidden files'),
              subtitle: const Text('Files and folders whose name starts with a dot'),
              secondary: const Icon(Icons.visibility_rounded),
              value: settings.showHidden,
              onChanged: settings.setShowHidden,
            ),
            SwitchListTile(
              title: const Text('Grid view'),
              subtitle: const Text('Show folders as a grid of previews'),
              secondary: const Icon(Icons.grid_view_rounded),
              value: settings.gridView,
              onChanged: settings.setGridView,
            ),
            const SectionTitle('Deleting'),
            SwitchListTile(
              title: const Text('Use Trash'),
              subtitle: const Text('Keep deleted files for 30 days so you can restore them'),
              secondary: const Icon(Icons.delete_sweep_rounded),
              value: settings.useTrash,
              onChanged: settings.setUseTrash,
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline_rounded),
              title: const Text('Open Trash'),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const TrashScreen())),
            ),
            const SectionTitle('Sort folders by'),
            RadioGroup<SortBy>(
              groupValue: settings.sortBy,
              onChanged: (v) {
                if (v != null) settings.setSortBy(v);
              },
              child: const Column(
                children: [
                  RadioListTile(value: SortBy.name, title: Text('Name'), secondary: Icon(Icons.sort_by_alpha_rounded)),
                  RadioListTile(value: SortBy.date, title: Text('Date modified'), secondary: Icon(Icons.schedule_rounded)),
                  RadioListTile(value: SortBy.size, title: Text('Size'), secondary: Icon(Icons.data_usage_rounded)),
                ],
              ),
            ),
            const SectionTitle('About'),
            ListTile(
              leading: Icon(Icons.folder_special_rounded, color: scheme.primary),
              title: const Text('File Manager'),
              subtitle: const Text('Version 1.0.0'),
            ),
            const _DeveloperCard(),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}

/// Who made the app.
class _DeveloperCard extends StatelessWidget {
  const _DeveloperCard();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          gradient: AppColors.brandGradient,
          borderRadius: BorderRadius.circular(24),
          boxShadow: [
            BoxShadow(color: AppColors.brand.withValues(alpha: 0.3), blurRadius: 18, offset: const Offset(0, 6)),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 56,
              height: 56,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.2),
                border: Border.all(color: Colors.white.withValues(alpha: 0.5), width: 2),
              ),
              child: const Text('JA', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800)),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('MADE WITH ♥ BY',
                      style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.75),
                          fontSize: 11,
                          letterSpacing: 1.2,
                          fontWeight: FontWeight.w700)),
                  const SizedBox(height: 4),
                  const Text('Jhun Norman Alonzo',
                      style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 2),
                  Text('Senior Full-stack Engineer',
                      style: TextStyle(color: Colors.white.withValues(alpha: 0.9), fontSize: 13)),
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                    decoration: BoxDecoration(
                      color: scheme.surface.withValues(alpha: 0.25),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: const Text('Developer',
                        style: TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w700)),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
