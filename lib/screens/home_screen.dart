import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../models/file_kind.dart';
import '../models/media_item.dart';
import '../services/file_ops.dart';
import '../services/media_service.dart';
import '../services/trash_service.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import '../widgets/common.dart';
import '../widgets/thumbnail.dart';
import '../widgets/file_tile.dart';
import 'browser_screen.dart';
import 'cleaner_screen.dart';
import 'favorites_screen.dart';
import 'trash_screen.dart';
import 'files_screen.dart';
import 'gallery_screen.dart';
import 'open_file.dart';
import 'player_screen.dart';
import 'search_screen.dart';
import 'settings_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _media = MediaService.instance;
  StorageStats? _stats;
  Map<Category, CategoryInfo> _summary = {};
  List<MediaItem>? _recent;
  List<MediaItem> _recentFiles = [];
  List<StorageVolume> _volumes = [];
  List<_Folder> _folders = [];
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _load();
    FileEvents.instance.addListener(_load);
    _media.volumesChanged.addListener(_load); // SD card / USB in or out
    // Pick up photos taken or files downloaded while we were away.
    _lifecycle = AppLifecycleListener(onResume: _load);
    // Clear out what has been in the Trash for over 30 days.
    MediaService.instance.loadVolumes().then((_) => TrashService.instance.purgeExpired());
  }

  @override
  void dispose() {
    FileEvents.instance.removeListener(_load);
    _media.volumesChanged.removeListener(_load);
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final results = await Future.wait([
      _media.storageStats(),
      _media.summary().catchError((_) => <Category, CategoryInfo>{}),
      _media.recentVisual(limit: 20).catchError((_) => <MediaItem>[]),
      _media.query(Category.recent, limit: 4).catchError((_) => <MediaItem>[]),
      _media.loadVolumes(),
    ]);
    final folders = _Folder.all.where((f) => Directory(f.path).existsSync()).toList();
    if (!mounted) return;
    setState(() {
      _stats = results[0] as StorageStats?;
      _summary = results[1] as Map<Category, CategoryInfo>;
      _recent = results[2] as List<MediaItem>;
      _recentFiles = results[3] as List<MediaItem>;
      _volumes = results[4] as List<StorageVolume>;
      _folders = folders;
    });
  }

  void _openCategory(Category c) {
    final Widget screen = switch (c) {
      Category.images || Category.videos => GalleryScreen(category: c),
      Category.downloads => BrowserScreen(path: '${MediaService.root}/Download', title: 'Downloads'),
      _ => FilesScreen(category: c),
    };
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));
  }

  void _push(Widget screen) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));

  void _browse(String path, {String? title}) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => BrowserScreen(path: path, title: title)));

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final recent = _recent;

    return Scaffold(
      bottomNavigationBar: const MiniPlayer(),
      body: RefreshIndicator(
        onRefresh: _load,
        edgeOffset: MediaQuery.paddingOf(context).top,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverSafeArea(
              bottom: false,
              sliver: SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 8, 0),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text.rich(
                              TextSpan(
                                children: [
                                  TextSpan(text: _greeting()),
                                  TextSpan(
                                    text: '  ·  from Jhun 👋',
                                    style: TextStyle(color: scheme.primary, fontWeight: FontWeight.w600),
                                  ),
                                ],
                              ),
                              style: TextStyle(color: scheme.onSurfaceVariant),
                            ),
                            const SizedBox(height: 2),
                            Text('My Files', style: Theme.of(context).textTheme.headlineMedium),
                          ],
                        ),
                      ),
                      IconButton.filledTonal(
                        icon: const Icon(Icons.settings_rounded),
                        tooltip: 'Settings',
                        onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute(builder: (_) => const SettingsScreen()),
                        ),
                      ),
                      const SizedBox(width: 8),
                    ],
                  ),
                ),
              ),
            ),
            SliverToBoxAdapter(child: _SearchPill(onTap: () {
              Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SearchScreen()));
            })),
            SliverToBoxAdapter(
              child: _StorageCard(
                stats: _stats,
                summary: _summary,
                onTap: () => _browse(MediaService.root),
              ),
            ),
            for (final v in _volumes)
              SliverToBoxAdapter(child: _VolumeCard(volume: v, onTap: () => _browse(v.path, title: v.label))),
            const SliverToBoxAdapter(child: SectionTitle('Categories')),
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              sliver: SliverGrid.count(
                crossAxisCount: 4,
                mainAxisSpacing: 8,
                crossAxisSpacing: 4,
                childAspectRatio: 0.78,
                children: [
                  for (final c in Category.grid)
                    _CategoryTile(category: c, info: _summary[c], onTap: () => _openCategory(c)),
                  _CategoryTile.storage(onTap: () => _browse(MediaService.root)),
                ],
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
                child: Row(
                  children: [
                    _ToolCard(
                      icon: Icons.cleaning_services_rounded,
                      label: 'Clean up',
                      colors: const [Color(0xFF34C77B), Color(0xFF1E9E8A)],
                      onTap: () => _push(const CleanerScreen()),
                    ),
                    const SizedBox(width: 10),
                    _ToolCard(
                      icon: Icons.star_rounded,
                      label: 'Favorites',
                      colors: const [Color(0xFFFFC94D), Color(0xFFF09A2B)],
                      onTap: () => _push(const FavoritesScreen()),
                    ),
                    const SizedBox(width: 10),
                    _ToolCard(
                      icon: Icons.delete_outline_rounded,
                      label: 'Trash',
                      colors: const [Color(0xFF9AA4C0), Color(0xFF6B7491)],
                      onTap: () => _push(const TrashScreen()),
                    ),
                  ],
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: SectionTitle(
                'Recent',
                trailing: TextButton(
                  onPressed: () => _openCategory(Category.images),
                  child: const Text('See all'),
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: SizedBox(
                height: 150,
                child: recent == null
                    ? const SizedBox.shrink()
                    : recent.isEmpty
                        ? Center(child: Text('No photos or videos yet', style: TextStyle(color: scheme.onSurfaceVariant)))
                        : ListView.separated(
                            scrollDirection: Axis.horizontal,
                            padding: const EdgeInsets.symmetric(horizontal: 20),
                            itemCount: recent.length,
                            separatorBuilder: (_, _) => const SizedBox(width: 10),
                            itemBuilder: (context, i) {
                              final m = recent[i];
                              return GestureDetector(
                                onTap: () => openFile(context, m, siblings: recent),
                                child: SizedBox(
                                  width: 112,
                                  child: Hero(
                                    tag: heroTag(m.path),
                                    child: FileThumb(path: m.path, kind: m.kind, duration: m.duration, radius: 18),
                                  ),
                                ),
                              );
                            },
                          ),
              ),
            ),
            if (_recentFiles.isNotEmpty) ...[
              SliverToBoxAdapter(
                child: SectionTitle(
                  'Recent files',
                  trailing: TextButton(
                    onPressed: () => _openCategory(Category.recent),
                    child: const Text('See all'),
                  ),
                ),
              ),
              SliverList.builder(
                itemCount: _recentFiles.length,
                itemBuilder: (context, i) {
                  final m = _recentFiles[i];
                  return FileTile(
                    item: m,
                    onTap: () => openFile(context, m, siblings: _recentFiles),
                    onMore: () => showFileActions(context, m.path),
                  );
                },
              ),
            ],
            if (_folders.isNotEmpty) ...[
              const SliverToBoxAdapter(child: SectionTitle('Folders')),
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                sliver: SliverList.separated(
                  itemCount: _folders.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, i) {
                    final f = _folders[i];
                    return Card(
                      child: ListTile(
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                        leading: KindIcon(f.kind, icon: f.icon, size: 42),
                        title: Text(f.label, style: const TextStyle(fontWeight: FontWeight.w600)),
                        subtitle: Text(f.path.replaceFirst(MediaService.root, 'Storage'),
                            style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () => _browse(f.path, title: f.label),
                      ),
                    );
                  },
                ),
              ),
            ],
            const SliverToBoxAdapter(child: SizedBox(height: 32)),
          ],
        ),
      ),
    );
  }

  String _greeting() {
    final h = DateTime.now().hour;
    if (h < 12) return 'Good morning';
    if (h < 18) return 'Good afternoon';
    return 'Good evening';
  }
}

class _ToolCard extends StatelessWidget {
  const _ToolCard({required this.icon, required this.label, required this.colors, required this.onTap});

  final IconData icon;
  final String label;
  final List<Color> colors;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
            child: Column(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(colors: colors, begin: Alignment.topLeft, end: Alignment.bottomRight),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(icon, color: Colors.white, size: 22),
                ),
                const SizedBox(height: 8),
                Text(label, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12.5)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// An SD card or USB drive.
class _VolumeCard extends StatelessWidget {
  const _VolumeCard({required this.volume, required this.onTap});
  final StorageVolume volume;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final usb = volume.label.toLowerCase().contains('usb');
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                KindIcon(FileKind.document, icon: usb ? Icons.usb_rounded : Icons.sd_card_rounded, size: 44),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(volume.label, style: const TextStyle(fontWeight: FontWeight.w700)),
                      const SizedBox(height: 6),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(value: volume.usedRatio.clamp(0.0, 1.0), minHeight: 6),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        volume.total == 0
                            ? 'Tap to open'
                            : '${formatBytes(volume.used)} of ${formatBytes(volume.total, decimals: 0)} used · ${formatBytes(volume.free)} free',
                        style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right_rounded),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SearchPill extends StatelessWidget {
  const _SearchPill({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      child: Material(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
            child: Row(
              children: [
                Icon(Icons.search_rounded, color: scheme.onSurfaceVariant),
                const SizedBox(width: 12),
                Text('Search photos, videos, files…', style: TextStyle(color: scheme.onSurfaceVariant)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _StorageCard extends StatelessWidget {
  const _StorageCard({required this.stats, required this.summary, required this.onTap});

  final StorageStats? stats;
  final Map<Category, CategoryInfo> summary;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final s = stats;
    // Bar segments: what the categories take, then the rest of "used".
    final parts = <(String, Color, int)>[
      for (final c in [Category.images, Category.videos, Category.audio, Category.documents, Category.apks])
        if ((summary[c]?.bytes ?? 0) > 0) (c.label, c.color, summary[c]!.bytes),
    ];
    final known = parts.fold<int>(0, (sum, p) => sum + p.$3);
    if (s != null && s.used > known) parts.add(('Other', Colors.white54, s.used - known));

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: Material(
        borderRadius: BorderRadius.circular(28),
        clipBehavior: Clip.antiAlias,
        child: Ink(
          decoration: const BoxDecoration(gradient: AppColors.brandGradient),
          child: InkWell(
            onTap: onTap,
            child: Stack(
              children: [
                Positioned(
                  right: -30,
                  top: -40,
                  child: Container(
                    width: 160,
                    height: 160,
                    decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withValues(alpha: 0.08)),
                  ),
                ),
                Positioned(
                  right: 40,
                  bottom: -60,
                  child: Container(
                    width: 120,
                    height: 120,
                    decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withValues(alpha: 0.06)),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.18),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Icon(Icons.smartphone_rounded, color: Colors.white, size: 20),
                          ),
                          const SizedBox(width: 10),
                          const Expanded(
                            child: Text('Internal storage',
                                style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 15)),
                          ),
                          const Icon(Icons.arrow_forward_rounded, color: Colors.white70, size: 20),
                        ],
                      ),
                      const SizedBox(height: 18),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            s == null ? '—' : formatBytes(s.used),
                            style: const TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.w800, height: 1),
                          ),
                          const SizedBox(width: 6),
                          Padding(
                            padding: const EdgeInsets.only(bottom: 3),
                            child: Text(
                              s == null ? '' : 'of ${formatBytes(s.total, decimals: 0)} used',
                              style: const TextStyle(color: Colors.white70, fontSize: 13),
                            ),
                          ),
                          const Spacer(),
                          if (s != null)
                            Text('${(s.usedRatio * 100).round()}%',
                                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 16)),
                        ],
                      ),
                      const SizedBox(height: 14),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: SizedBox(
                          height: 10,
                          child: s == null || s.total == 0
                              ? const ColoredBox(color: Colors.white24)
                              : Row(
                                  children: [
                                    for (final p in parts)
                                      Expanded(
                                        flex: (p.$3 / s.total * 1000).round().clamp(1, 1000),
                                        child: Container(
                                          margin: const EdgeInsets.only(right: 2),
                                          color: p.$2,
                                        ),
                                      ),
                                    Expanded(
                                      flex: (s.free / s.total * 1000).round().clamp(1, 1000),
                                      child: const ColoredBox(color: Colors.white24),
                                    ),
                                  ],
                                ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 14,
                        runSpacing: 6,
                        children: [
                          for (final p in parts)
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(width: 8, height: 8, decoration: BoxDecoration(color: p.$2, shape: BoxShape.circle)),
                                const SizedBox(width: 5),
                                Text('${p.$1} ${formatBytes(p.$3, decimals: 0)}',
                                    style: const TextStyle(color: Colors.white, fontSize: 11.5)),
                              ],
                            ),
                          if (s != null)
                            Text('${formatBytes(s.free)} free',
                                style: const TextStyle(color: Colors.white70, fontSize: 11.5)),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CategoryTile extends StatelessWidget {
  const _CategoryTile({required Category this.category, this.info, required this.onTap})
      : label = null,
        icon = null;

  const _CategoryTile.storage({required this.onTap})
      : category = null,
        info = null,
        label = 'All files',
        icon = Icons.folder_copy_rounded;

  final Category? category;
  final CategoryInfo? info;
  final String? label;
  final IconData? icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final c = category;
    final gradient = c?.gradient ?? FileKind.folder.gradient;

    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: onTap,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              gradient: gradient,
              borderRadius: BorderRadius.circular(18),
              boxShadow: [
                BoxShadow(color: gradient.colors.last.withValues(alpha: 0.35), blurRadius: 12, offset: const Offset(0, 6)),
              ],
            ),
            child: Icon(c?.icon ?? icon, color: Colors.white, size: 28),
          ),
          const SizedBox(height: 8),
          Text(c?.label ?? label!,
              maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12.5)),
          Text(
            info == null ? (c == null ? 'Browse' : ' ') : '${info!.count}',
            style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

class _Folder {
  const _Folder(this.label, this.path, this.icon, this.kind);

  final String label;
  final String path;
  final IconData icon;
  final FileKind kind;

  static const _r = MediaService.root;
  static const all = [
    _Folder('Camera', '$_r/DCIM/Camera', Icons.photo_camera_rounded, FileKind.image),
    _Folder('Screenshots', '$_r/Pictures/Screenshots', Icons.screenshot_rounded, FileKind.presentation),
    _Folder('Screenshots', '$_r/DCIM/Screenshots', Icons.screenshot_rounded, FileKind.presentation),
    _Folder('Pictures', '$_r/Pictures', Icons.image_rounded, FileKind.image),
    _Folder('Movies', '$_r/Movies', Icons.movie_rounded, FileKind.video),
    _Folder('Music', '$_r/Music', Icons.music_note_rounded, FileKind.audio),
    _Folder('Documents', '$_r/Documents', Icons.description_rounded, FileKind.document),
    _Folder('WhatsApp Media', '$_r/Android/media/com.whatsapp/WhatsApp/Media', Icons.chat_rounded, FileKind.apk),
  ];
}
