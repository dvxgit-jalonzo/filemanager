import 'package:material_ui/material_ui.dart';

import 'package:share_plus/share_plus.dart';

import '../services/media_service.dart';
import '../services/settings_service.dart';
import '../services/trash_service.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import 'trash_screen.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = SettingsService.instance;

    return Scaffold(
      body: ListenableBuilder(
        listenable: settings,
        builder: (context, _) => CustomScrollView(
          slivers: [
            const SliverAppBar.large(title: Text('Settings')),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 40),
              sliver: SliverList.list(
                children: [
                  const _AppHeader(),
                  const _Label('Appearance'),
                  _ThemePicker(value: settings.themeMode, onChanged: settings.setThemeMode),
                  const _Label('Folders'),
                  _Group(
                    children: [
                      _SwitchRow(
                        icon: Icons.visibility_rounded,
                        colors: const [Color(0xFF5AA9FF), Color(0xFF3B7CF0)],
                        title: 'Show hidden files',
                        subtitle: 'Names that start with a dot',
                        value: settings.showHidden,
                        onChanged: settings.setShowHidden,
                      ),
                      _SwitchRow(
                        icon: Icons.grid_view_rounded,
                        colors: const [Color(0xFF3DD9A0), Color(0xFF1E9E8A)],
                        title: 'Grid view',
                        subtitle: 'Folders as a grid of previews',
                        value: settings.gridView,
                        onChanged: settings.setGridView,
                      ),
                    ],
                  ),
                  const _Label('Sort folders by'),
                  _SortPicker(value: settings.sortBy, onChanged: settings.setSortBy),
                  const _Label('Deleting'),
                  _Group(
                    children: [
                      _SwitchRow(
                        icon: Icons.restore_from_trash_rounded,
                        colors: const [Color(0xFFFFB547), Color(0xFFF07B2B)],
                        title: 'Use Trash',
                        subtitle: 'Keep deleted files 30 days, so you can undo',
                        value: settings.useTrash,
                        onChanged: settings.setUseTrash,
                      ),
                      _NavRow(
                        icon: Icons.delete_outline_rounded,
                        colors: const [Color(0xFF9AA4C0), Color(0xFF6B7491)],
                        title: 'Open Trash',
                        trailing: const _TrashCount(),
                        onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const TrashScreen())),
                      ),
                    ],
                  ),
                  const _Label('Spread the word'),
                  _Group(
                    children: [
                      _NavRow(
                        icon: Icons.star_rounded,
                        colors: const [Color(0xFFFFC94D), Color(0xFFF09A2B)],
                        title: 'Rate on Play Store',
                        subtitle: 'A few stars help a lot',
                        onTap: () async {
                          final ok = await MediaService.instance.openStorePage();
                          if (!ok && context.mounted) {
                            showSnack(context, 'Could not open the Play Store', kind: ToastKind.error);
                          }
                        },
                      ),
                      _NavRow(
                        icon: Icons.share_rounded,
                        colors: const [Color(0xFFFF6B9A), Color(0xFFE0365A)],
                        title: 'Share this app',
                        subtitle: 'Send it to friends and family',
                        onTap: () => SharePlus.instance.share(
                          ShareParams(
                            text:
                                'Try File Manager, a clean and fast way to browse photos, videos and files: '
                                'https://play.google.com/store/apps/details?id=net.alonzosystem.filemanager.app',
                          ),
                        ),
                      ),
                    ],
                  ),
                  const _Label('About'),
                  const _DeveloperCard(),
                  const SizedBox(height: 18),
                  Center(
                    child: Text(
                      'File Manager · Version 1.0.0',
                      style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant),
                    ),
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

/// The app's icon and name on a soft gradient.
class _AppHeader extends StatelessWidget {
  const _AppHeader();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.brand.withValues(alpha: 0.22), const Color(0xFFB45CF0).withValues(alpha: 0.10)],
        ),
        border: Border.all(color: AppColors.brand.withValues(alpha: 0.25)),
      ),
      child: Row(
        children: [
          Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              boxShadow: [
                BoxShadow(color: AppColors.brand.withValues(alpha: 0.35), blurRadius: 16, offset: const Offset(0, 6)),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: Image.asset('assets/icons/icon_legacy.png', width: 64, height: 64, cacheWidth: 192),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('File Manager', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                const SizedBox(height: 4),
                Text(
                  'Your photos, videos and files, tidy and fast.',
                  style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 26, 6, 10),
      child: Text(
        text.toUpperCase(),
        style: TextStyle(
          fontSize: 12,
          letterSpacing: 1.1,
          fontWeight: FontWeight.w700,
          color: Theme.of(context).colorScheme.primary,
        ),
      ),
    );
  }
}

/// Rows grouped on one rounded card, with thin lines between them.
class _Group extends StatelessWidget {
  const _Group({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surfaceContainer,
      borderRadius: BorderRadius.circular(22),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (final (i, child) in children.indexed) ...[
            if (i > 0) Divider(height: 1, indent: 68, color: scheme.outlineVariant.withValues(alpha: 0.4)),
            child,
          ],
        ],
      ),
    );
  }
}

class _IconTile extends StatelessWidget {
  const _IconTile(this.icon, this.colors);
  final IconData icon;
  final List<Color> colors;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 38,
      height: 38,
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: colors, begin: Alignment.topLeft, end: Alignment.bottomRight),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Icon(icon, color: Colors.white, size: 20),
    );
  }
}

class _SwitchRow extends StatelessWidget {
  const _SwitchRow({
    required this.icon,
    required this.colors,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final IconData icon;
  final List<Color> colors;
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      onTap: () => onChanged(!value),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
        child: Row(
          children: [
            _IconTile(icon, colors),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
                  const SizedBox(height: 2),
                  Text(subtitle, style: TextStyle(fontSize: 12.5, color: scheme.onSurfaceVariant)),
                ],
              ),
            ),
            Switch(value: value, onChanged: onChanged),
          ],
        ),
      ),
    );
  }
}

class _NavRow extends StatelessWidget {
  const _NavRow({
    required this.icon,
    required this.colors,
    required this.title,
    required this.onTap,
    this.subtitle,
    this.trailing,
  });

  final IconData icon;
  final List<Color> colors;
  final String title;
  final String? subtitle;
  final VoidCallback onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
        child: Row(
          children: [
            _IconTile(icon, colors),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
                  if (subtitle != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      subtitle!,
                      style: TextStyle(fontSize: 12.5, color: Theme.of(context).colorScheme.onSurfaceVariant),
                    ),
                  ],
                ],
              ),
            ),
            ?trailing,
            const SizedBox(width: 4),
            Icon(Icons.chevron_right_rounded, color: Theme.of(context).colorScheme.onSurfaceVariant),
          ],
        ),
      ),
    );
  }
}

/// How many items are in the Trash, as a small pill.
class _TrashCount extends StatelessWidget {
  const _TrashCount();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return FutureBuilder(
      future: TrashService.instance.list(),
      builder: (context, snap) {
        final n = snap.data?.length ?? 0;
        if (n == 0) return const SizedBox.shrink();
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
          decoration: BoxDecoration(
            color: scheme.primary.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            '$n',
            style: TextStyle(color: scheme.primary, fontWeight: FontWeight.w700, fontSize: 12.5),
          ),
        );
      },
    );
  }
}

/// Light / Auto / Dark as small pictures of the app.
class _ThemePicker extends StatelessWidget {
  const _ThemePicker({required this.value, required this.onChanged});
  final String value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (final (i, (mode, label)) in const [('light', 'Light'), ('system', 'Auto'), ('dark', 'Dark')].indexed) ...[
          if (i > 0) const SizedBox(width: 10),
          Expanded(
            child: _ThemeCard(mode: mode, label: label, selected: value == mode, onTap: () => onChanged(mode)),
          ),
        ],
      ],
    );
  }
}

class _ThemeCard extends StatelessWidget {
  const _ThemeCard({required this.mode, required this.label, required this.selected, required this.onTap});
  final String mode;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  Widget _mini(Color bg, Color card, Color line) => Container(
    color: bg,
    padding: const EdgeInsets.all(8),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          height: 18,
          decoration: BoxDecoration(gradient: AppColors.brandGradient, borderRadius: BorderRadius.circular(5)),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            for (var i = 0; i < 3; i++) ...[
              if (i > 0) const SizedBox(width: 4),
              Expanded(
                child: Container(
                  height: 14,
                  decoration: BoxDecoration(color: card, borderRadius: BorderRadius.circular(4)),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 6),
        Container(
          height: 5,
          width: 40,
          decoration: BoxDecoration(color: line, borderRadius: BorderRadius.circular(3)),
        ),
        const SizedBox(height: 4),
        Container(
          height: 5,
          width: 28,
          decoration: BoxDecoration(color: line, borderRadius: BorderRadius.circular(3)),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final light = _mini(AppColors.lightBackground, Colors.white, const Color(0xFFD9D6EE));
    final dark = _mini(AppColors.darkBackground, AppColors.darkSurfaceHigh, const Color(0xFF3A3D55));

    final preview = switch (mode) {
      'light' => light,
      'dark' => dark,
      // Auto: half light, half dark.
      _ => Stack(
        fit: StackFit.expand,
        children: [
          light,
          ClipRect(clipper: const _RightHalf(), child: dark),
        ],
      ),
    };

    return GestureDetector(
      onTap: onTap,
      child: Column(
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            height: 96,
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              gradient: selected ? AppColors.brandGradient : null,
              color: selected ? null : scheme.outlineVariant.withValues(alpha: 0.5),
              boxShadow: selected
                  ? [
                      BoxShadow(
                        color: AppColors.brand.withValues(alpha: 0.35),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ]
                  : null,
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(15),
              child: SizedBox.expand(child: preview),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 150),
                child: selected
                    ? Icon(Icons.check_circle_rounded, key: const ValueKey(true), size: 16, color: scheme.primary)
                    : const SizedBox(key: ValueKey(false), width: 0),
              ),
              if (selected) const SizedBox(width: 4),
              Text(
                label,
                style: TextStyle(
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected ? scheme.primary : scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _RightHalf extends CustomClipper<Rect> {
  const _RightHalf();

  @override
  Rect getClip(Size size) => Rect.fromLTWH(size.width / 2, 0, size.width / 2, size.height);

  @override
  bool shouldReclip(covariant CustomClipper<Rect> oldClipper) => false;
}

/// Name / Date / Size as pill buttons.
class _SortPicker extends StatelessWidget {
  const _SortPicker({required this.value, required this.onChanged});
  final SortBy value;
  final ValueChanged<SortBy> onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    const options = [
      (SortBy.name, 'Name', Icons.sort_by_alpha_rounded),
      (SortBy.date, 'Date', Icons.schedule_rounded),
      (SortBy.size, 'Size', Icons.data_usage_rounded),
    ];
    return Container(
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(color: scheme.surfaceContainer, borderRadius: BorderRadius.circular(22)),
      child: Row(
        children: [
          for (final (sort, label, icon) in options)
            Expanded(
              child: GestureDetector(
                onTap: () => onChanged(sort),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  curve: Curves.easeOut,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  decoration: BoxDecoration(
                    gradient: value == sort ? AppColors.brandGradient : null,
                    borderRadius: BorderRadius.circular(17),
                    boxShadow: value == sort
                        ? [
                            BoxShadow(
                              color: AppColors.brand.withValues(alpha: 0.3),
                              blurRadius: 10,
                              offset: const Offset(0, 3),
                            ),
                          ]
                        : null,
                  ),
                  child: Column(
                    children: [
                      Icon(icon, size: 20, color: value == sort ? Colors.white : scheme.onSurfaceVariant),
                      const SizedBox(height: 4),
                      Text(
                        label,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: value == sort ? Colors.white : scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Who made the app.
class _DeveloperCard extends StatelessWidget {
  const _DeveloperCard();

  @override
  Widget build(BuildContext context) {
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        gradient: AppColors.brandGradient,
        borderRadius: BorderRadius.circular(26),
        boxShadow: [
          BoxShadow(color: AppColors.brand.withValues(alpha: 0.3), blurRadius: 18, offset: const Offset(0, 6)),
        ],
      ),
      child: Stack(
        children: [
          // Soft circles for depth.
          Positioned(
            right: -30,
            top: -40,
            child: Container(
              width: 140,
              height: 140,
              decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withValues(alpha: 0.08)),
            ),
          ),
          Positioned(
            right: 50,
            bottom: -50,
            child: Container(
              width: 100,
              height: 100,
              decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withValues(alpha: 0.06)),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(20),
            child: Row(
              children: [
                Container(
                  width: 60,
                  height: 60,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.white.withValues(alpha: 0.2),
                    border: Border.all(color: Colors.white.withValues(alpha: 0.6), width: 2),
                  ),
                  child: const Text(
                    'JA',
                    style: TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w800),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'MADE WITH ♥ BY',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.75),
                          fontSize: 11,
                          letterSpacing: 1.2,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'Jhun Norman Alonzo',
                        style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Senior Full-stack Engineer',
                        style: TextStyle(color: Colors.white.withValues(alpha: 0.9), fontSize: 13),
                      ),
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: const Text(
                          'Developer',
                          style: TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w700),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
