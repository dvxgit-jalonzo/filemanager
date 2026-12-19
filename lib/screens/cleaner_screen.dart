import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../widgets/fast_scroller.dart';
import '../widgets/round_check.dart';
import '../models/file_kind.dart';
import '../models/media_item.dart';
import '../services/file_ops.dart';
import '../services/media_service.dart';
import '../services/trash_service.dart';
import '../utils/format.dart';
import '../widgets/common.dart';
import '../widgets/thumbnail.dart';
import 'browser_screen.dart';
import 'open_file.dart';
import 'trash_screen.dart';

/// Finds space to free: big files, duplicates, old screenshots and
/// downloads, APK files, WhatsApp media, the Trash and the thumbnail cache.
class CleanerScreen extends StatefulWidget {
  const CleanerScreen({super.key});

  @override
  State<CleanerScreen> createState() => _CleanerScreenState();
}

class _Section {
  const _Section(this.items);
  final List<MediaItem> items;
  int get size => items.fold(0, (s, m) => s + m.size);
}

class _CleanerScreenState extends State<CleanerScreen> {
  final _media = MediaService.instance;

  _Section? _large, _screenshots, _downloads, _apks;
  List<List<MediaItem>>? _duplicates;
  Map<String, (String?, String?)> _apkInfo = {};
  List<(String, String, int)>? _whatsapp; // label, path, bytes
  int? _trashBytes;
  int? _trashCount;
  int? _cacheBytes;

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// Bumped on each scan, so a slower older scan does not overwrite a
  /// newer one.
  int _scan = 0;

  static bool _exists(MediaItem m) => File(m.path).existsSync();

  /// Drops files that are gone from every group at once, so nothing
  /// deleted is still shown while the groups are looked up again.
  void _prune() {
    _Section? keep(_Section? s) => s == null ? null : _Section(s.items.where(_exists).toList());
    setState(() {
      _large = keep(_large);
      _screenshots = keep(_screenshots);
      _downloads = keep(_downloads);
      _apks = keep(_apks);
      _duplicates = _duplicates
          ?.map((g) => g.where(_exists).toList())
          .where((g) => g.length > 1)
          .toList();
    });
  }

  /// Opens a group; on return, shows right away what is left.
  Future<void> _open(Widget screen) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));
    if (!mounted) return;
    // No full scan after deleting: on a phone with thousands of files that
    // takes a while. Pull down to scan again.
    _prune();
    _loadTrashAndCache();
  }

  Future<void> _load() async {
    if (mounted) _prune();
    final scan = ++_scan;

    _media.largeFiles().then((items) {
      if (mounted) setState(() => _large = _Section(items));
    }).catchError((_) {
      if (mounted) setState(() => _large = const _Section([]));
    });

    _media.cleanerScan().then((r) {
      if (!mounted || scan != _scan) return;
      setState(() {
        _screenshots = _Section(r.screenshots);
        _downloads = _Section(r.oldDownloads);
        _duplicates = r.duplicates;
      });
    }).catchError((_) {
      if (!mounted || scan != _scan) return;
      setState(() {
        _screenshots ??= const _Section([]);
        _downloads ??= const _Section([]);
        _duplicates ??= [];
      });
    });

    _media.query(Category.apks).then((items) async {
      final info = await _media.apkInfo(items.map((m) => m.path).toList());
      if (mounted) {
        setState(() {
          _apks = _Section(items);
          _apkInfo = info;
        });
      }
    });

    _loadWhatsApp();
    await _loadTrashAndCache();
  }

  Future<void> _loadTrashAndCache() async {
    await TrashService.instance.list().then((entries) {
      if (mounted) {
        setState(() {
          _trashCount = entries.length;
          _trashBytes = entries.fold<int>(0, (s, e) => s + e.size);
        });
      }
    });
    _media.thumbCacheSize().then((b) {
      if (mounted) setState(() => _cacheBytes = b);
    });
  }

  Future<void> _loadWhatsApp() async {
    const bases = [
      '${MediaService.root}/Android/media/com.whatsapp/WhatsApp/Media',
      '${MediaService.root}/WhatsApp/Media',
    ];
    final result = <(String, String, int)>[];
    for (final base in bases) {
      final dir = Directory(base);
      if (!dir.existsSync()) continue;
      for (final e in dir.listSync().whereType<Directory>()) {
        final name = FileOps.nameOf(e.path);
        if (name.startsWith('.')) continue;
        final (bytes, _) = await FileOps.folderSize(e.path);
        if (bytes > 0) result.add((name.replaceFirst('WhatsApp ', ''), e.path, bytes));
      }
    }
    result.sort((a, b) => b.$3.compareTo(a.$3));
    if (mounted) setState(() => _whatsapp = result);
  }

  int get _dupBytes => (_duplicates ?? []).fold(0, (s, g) => s + g.first.size * (g.length - 1));

  int get _total =>
      (_large?.size ?? 0) +
      (_screenshots?.size ?? 0) +
      (_downloads?.size ?? 0) +
      (_apks?.size ?? 0) +
      _dupBytes +
      (_trashBytes ?? 0) +
      (_cacheBytes ?? 0);

  void _openList(String title, List<MediaItem> items, {bool selectAll = false, String Function(MediaItem)? subtitle}) {
    _open(CleanupListScreen(title: title, items: items, selectAll: selectAll, subtitle: subtitle));
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dupes = _duplicates;
    final whatsapp = _whatsapp;

    return Scaffold(
      appBar: AppBar(title: const Text('Clean up')),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color(0xFF34C77B), Color(0xFF1E9E8A)],
                ),
                borderRadius: BorderRadius.circular(24),
              ),
              child: Row(
                children: [
                  const Icon(Icons.cleaning_services_rounded, color: Colors.white, size: 40),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('You could free up', style: TextStyle(color: Colors.white70)),
                        Text(
                          formatBytes(_total),
                          style: const TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w800),
                        ),
                        const Text('Review each group before deleting.',
                            style: TextStyle(color: Colors.white70, fontSize: 12)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            _card(
              icon: Icons.sd_storage_rounded,
              colors: const [Color(0xFFFF6B6B), Color(0xFFE0365A)],
              title: 'Large files',
              subtitle: _sub(_large),
              note: 'Over 50 MB',
              onTap: _large == null || _large!.items.isEmpty ? null : () => _openList('Large files', _large!.items),
            ),
            _card(
              icon: Icons.copy_all_rounded,
              colors: const [Color(0xFFFFB547), Color(0xFFF07B2B)],
              title: 'Duplicate files',
              subtitle: dupes == null
                  ? 'Looking…'
                  : dupes.isEmpty
                      ? 'None found'
                      : '${dupes.fold<int>(0, (s, g) => s + g.length - 1)} extra copies · ${formatBytes(_dupBytes)}',
              note: 'Keeps the oldest copy',
              onTap: dupes == null || dupes.isEmpty
                  ? null
                  : () => _open(DuplicatesScreen(groups: dupes)),
            ),
            _card(
              icon: Icons.screenshot_rounded,
              colors: FileKind.presentation.colors,
              title: 'Old screenshots',
              subtitle: _sub(_screenshots),
              note: 'Older than 30 days',
              onTap: _screenshots == null || _screenshots!.items.isEmpty
                  ? null
                  : () => _openList('Old screenshots', _screenshots!.items, selectAll: true),
            ),
            _card(
              icon: Icons.download_rounded,
              colors: Category.downloads.gradient.colors,
              title: 'Old downloads',
              subtitle: _sub(_downloads),
              note: 'Older than 90 days',
              onTap: _downloads == null || _downloads!.items.isEmpty
                  ? null
                  : () => _openList('Old downloads', _downloads!.items),
            ),
            _card(
              icon: Icons.android_rounded,
              colors: FileKind.apk.colors,
              title: 'APK files',
              subtitle: _sub(_apks),
              note: 'Installer files, usually not needed after installing',
              onTap: _apks == null || _apks!.items.isEmpty
                  ? null
                  : () => _openList('APK files', _apks!.items, selectAll: true, subtitle: (m) {
                        final (label, version) = _apkInfo[m.path] ?? (null, null);
                        return [
                          ?label,
                          if (version != null) 'v$version',
                          formatBytes(m.size),
                        ].join('  ·  ');
                      }),
            ),
            if (whatsapp == null || whatsapp.isNotEmpty)
              _card(
                icon: Icons.chat_rounded,
                colors: const [Color(0xFF3DD9A0), Color(0xFF1E9E61)],
                title: 'WhatsApp media',
                subtitle: whatsapp == null
                    ? 'Looking…'
                    : formatBytes(whatsapp.fold<int>(0, (s, w) => s + w.$3)),
                note: whatsapp?.take(3).map((w) => w.$1).join(', '),
                onTap: whatsapp == null ? null : () => _showWhatsApp(whatsapp),
              ),
            _card(
              icon: Icons.delete_outline_rounded,
              colors: const [Color(0xFF9AA4C0), Color(0xFF6B7491)],
              title: 'Trash',
              subtitle: _trashCount == null
                  ? 'Looking…'
                  : _trashCount == 0
                      ? 'Empty'
                      : '$_trashCount items · ${formatBytes(_trashBytes ?? 0)}',
              note: 'Still takes space until emptied',
              onTap: () => _open(const TrashScreen()),
            ),
            _card(
              icon: Icons.image_search_rounded,
              colors: FileKind.folder.colors,
              title: 'Preview cache',
              subtitle: _cacheBytes == null ? 'Looking…' : formatBytes(_cacheBytes!),
              note: 'Thumbnails made by this app; they come back as needed',
              trailing: TextButton(
                onPressed: (_cacheBytes ?? 0) == 0
                    ? null
                    : () async {
                        await _media.clearThumbCache();
                        setState(() => _cacheBytes = 0);
                        if (context.mounted) showSnack(context, 'Preview cache cleared', kind: ToastKind.success);
                      },
                child: const Text('Clear'),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Sizes come from Android\'s media index and may be a little off.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }

  String _sub(_Section? s) {
    if (s == null) return 'Looking…';
    if (s.items.isEmpty) return 'None found';
    return '${s.items.length} file${s.items.length == 1 ? '' : 's'} · ${formatBytes(s.size)}';
  }

  Widget _card({
    required IconData icon,
    required List<Color> colors,
    required String title,
    required String subtitle,
    String? note,
    VoidCallback? onTap,
    Widget? trailing,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(colors: colors, begin: Alignment.topLeft, end: Alignment.bottomRight),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(icon, color: Colors.white),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                      const SizedBox(height: 2),
                      Text(subtitle, style: TextStyle(color: scheme.primary, fontWeight: FontWeight.w600, fontSize: 13)),
                      if (note != null && note.isNotEmpty)
                        Text(note,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 12)),
                    ],
                  ),
                ),
                trailing ?? (onTap == null ? const SizedBox.shrink() : const Icon(Icons.chevron_right_rounded)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showWhatsApp(List<(String, String, int)> folders) {
    showModalBottomSheet(
      context: context,
      builder: (sheet) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final (label, path, bytes) in folders)
                ListTile(
                  leading: const KindIcon(FileKind.folder, size: 40),
                  title: Text(label),
                  subtitle: Text(formatBytes(bytes)),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () {
                    Navigator.pop(sheet);
                    Navigator.of(context).push(MaterialPageRoute(builder: (_) => BrowserScreen(path: path, title: label)));
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Looks at a file without acting on it: photos and videos in the viewer
/// (swiping through [group]), music in the player, APKs and archives as
/// details (opening them would start an install or an extract), other
/// files in another app.
Future<void> _preview(BuildContext context, MediaItem m, List<MediaItem> group) async {
  if (m.kind == FileKind.apk || m.kind == FileKind.archive) return showDetails(context, m.path);
  return openFile(context, m, siblings: group, previewOnly: true);
}

/// A one-line hint above a cleaner list.
class _Hint extends StatelessWidget {
  const _Hint(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
      child: Row(
        children: [
          Icon(Icons.info_outline_rounded, size: 16, color: scheme.onSurfaceVariant),
          const SizedBox(width: 8),
          Expanded(child: Text(text, style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant))),
        ],
      ),
    );
  }
}

/// A file in a cleaner list: tap to look at it, check it to delete it.
class _CleanRow extends StatelessWidget {
  const _CleanRow({
    required this.item,
    required this.subtitle,
    required this.selected,
    required this.onPreview,
    required this.onToggle,
  });

  final MediaItem item;
  final String subtitle;
  final bool selected;
  final VoidCallback onPreview;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
      child: ListTile(
        selected: selected,
        selectedTileColor: scheme.primary.withValues(alpha: 0.10),
        contentPadding: const EdgeInsets.only(left: 12, right: 4),
        leading: SizedBox(
          width: 52,
          height: 52,
          child: FileThumb(path: item.path, kind: item.kind, radius: 12),
        ),
        title: Text(item.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w500)),
        subtitle: Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
        trailing: RoundCheck(value: selected, onChanged: (_) => onToggle()),
        onTap: onPreview,
        onLongPress: onToggle,
      ),
    );
  }
}

/// Asks how to delete in the cleaner: for good (frees space now) or to
/// the Trash. Returns the number removed.
Future<int> _cleanerDelete(BuildContext context, List<MediaItem> items) async {
  final bytes = items.fold<int>(0, (s, m) => s + m.size);
  final choice = await showDialog<String>(
    context: context,
    builder: (dialog) {
      final scheme = Theme.of(dialog).colorScheme;
      return AlertDialog(
        icon: Icon(Icons.cleaning_services_rounded, color: scheme.primary, size: 32),
        title: Text('Delete ${items.length} file${items.length == 1 ? '' : 's'}?'),
        content: Text(
          'Deleting for good frees ${formatBytes(bytes)} now. '
          'Moving to the Trash lets you undo, but the space is freed only when the Trash is emptied.',
          textAlign: TextAlign.center,
        ),
        actionsOverflowDirection: VerticalDirection.up,
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialog), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(dialog, 'trash'), child: const Text('Move to Trash')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: scheme.error, foregroundColor: scheme.onError),
            onPressed: () => Navigator.pop(dialog, 'delete'),
            child: const Text('Delete for good'),
          ),
        ],
      );
    },
  );
  if (choice == null || !context.mounted) return 0;
  final paths = items.map((m) => m.path).toList();
  if (choice == 'delete') {
    final failed = await runWithProgress(context, 'Deleting…', (p) => FileOps.deletePermanently(paths, onProgress: p)) ?? 0;
    if (context.mounted) showSnack(context, 'Freed ${formatBytes(bytes)}${failed > 0 ? ' · $failed failed' : ''}', kind: ToastKind.success);
    return paths.length - failed;
  }
  final ok = await removeWithUndo(context, paths);
  return ok ? paths.length : 0;
}

/// Pick files from one cleaner group and delete them.
class CleanupListScreen extends StatefulWidget {
  const CleanupListScreen({super.key, required this.title, required this.items, this.selectAll = false, this.subtitle});

  final String title;
  final List<MediaItem> items;
  final bool selectAll;
  final String Function(MediaItem)? subtitle;

  @override
  State<CleanupListScreen> createState() => _CleanupListScreenState();
}

class _CleanupListScreenState extends State<CleanupListScreen> {
  late final List<MediaItem> _items = widget.items.where((m) => File(m.path).existsSync()).toList();
  late final Set<String> _selected = widget.selectAll ? _items.map((m) => m.path).toSet() : {};

  void _toggle(MediaItem m) => setState(() => _selected.contains(m.path) ? _selected.remove(m.path) : _selected.add(m.path));

  Future<void> _delete() async {
    final chosen = _items.where((m) => _selected.contains(m.path)).toList();
    final removed = await _cleanerDelete(context, chosen);
    if (removed > 0 && mounted) {
      setState(() {
        _items.removeWhere((m) => _selected.contains(m.path) && !File(m.path).existsSync());
        _selected.removeWhere((p) => !_items.any((m) => m.path == p));
      });
      if (_items.isEmpty) Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bytes = _items.where((m) => _selected.contains(m.path)).fold<int>(0, (s, m) => s + m.size);
    final all = _selected.length == _items.length;

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
        actions: [
          TextButton(
            onPressed: () => setState(() => all ? _selected.clear() : _selected.addAll(_items.map((m) => m.path))),
            child: Text(all ? 'Select none' : 'Select all'),
          ),
        ],
      ),
      bottomNavigationBar: _DeleteBar(count: _selected.length, bytes: bytes, onDelete: _delete),
      body: FastScroller(
        labelFor: (f) => formatBytes(itemAt(_items, f)?.size ?? 0),
        child: ListView.builder(
        padding: const EdgeInsets.only(bottom: 8),
        itemCount: _items.length + 1,
        itemBuilder: (context, i) {
          if (i == 0) return const _Hint('Tap a file to look at it · check the ones to delete');
          final m = _items[i - 1];
          return _CleanRow(
            item: m,
            selected: _selected.contains(m.path),
            subtitle: widget.subtitle?.call(m) ?? '${formatBytes(m.size)}  ·  ${m.parentName}  ·  ${shortDate(m.modified)}',
            onPreview: () => _preview(context, m, _items),
            onToggle: () => _toggle(m),
          );
        },
      ),
      ),
    );
  }
}

class _DeleteBar extends StatelessWidget {
  const _DeleteBar({required this.count, required this.bytes, required this.onDelete});
  final int count;
  final int bytes;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: FilledButton.icon(
          style: FilledButton.styleFrom(
            backgroundColor: scheme.error,
            foregroundColor: scheme.onError,
            padding: const EdgeInsets.symmetric(vertical: 16),
          ),
          onPressed: count == 0 ? null : onDelete,
          icon: const Icon(Icons.delete_rounded),
          label: Text(count == 0 ? 'Select files to delete' : 'Delete $count  ·  ${formatBytes(bytes)}'),
        ),
      ),
    );
  }
}

/// Copies grouped together; all but the oldest of each are picked.
class DuplicatesScreen extends StatefulWidget {
  const DuplicatesScreen({super.key, required this.groups});
  final List<List<MediaItem>> groups;

  @override
  State<DuplicatesScreen> createState() => _DuplicatesScreenState();
}

class _DuplicatesScreenState extends State<DuplicatesScreen> {
  late final List<List<MediaItem>> _groups = widget.groups
      .map((g) => g.where((m) => File(m.path).existsSync()).toList())
      .where((g) => g.length > 1)
      .toList();
  late final Set<String> _selected = {for (final g in _groups) ...g.skip(1).map((m) => m.path)};

  void _toggle(MediaItem m) => setState(() => _selected.contains(m.path) ? _selected.remove(m.path) : _selected.add(m.path));

  Future<void> _delete() async {
    final chosen = [for (final g in _groups) ...g.where((m) => _selected.contains(m.path))];
    // Never delete every copy of something.
    for (final g in _groups) {
      if (g.every((m) => _selected.contains(m.path))) {
        showSnack(context, 'Keep at least one copy of "${g.first.name}"');
        return;
      }
    }
    final removed = await _cleanerDelete(context, chosen);
    if (removed > 0 && mounted) {
      setState(() {
        for (final g in _groups) {
          g.removeWhere((m) => !File(m.path).existsSync());
        }
        _groups.removeWhere((g) => g.length < 2);
        _selected.removeWhere((p) => !File(p).existsSync());
      });
      if (_groups.isEmpty) Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final all = [for (final g in _groups) ...g];
    final bytes = all.where((m) => _selected.contains(m.path)).fold<int>(0, (s, m) => s + m.size);

    return Scaffold(
      appBar: AppBar(title: const Text('Duplicate files')),
      bottomNavigationBar: _DeleteBar(count: _selected.length, bytes: bytes, onDelete: _delete),
      body: FastScroller(
        labelFor: (f) {
          final g = itemAt(_groups, f);
          return g == null ? null : formatBytes(g.first.size);
        },
        child: ListView.builder(
        padding: const EdgeInsets.only(bottom: 16),
        itemCount: _groups.length + 1,
        itemBuilder: (context, i) {
          if (i == 0) return const _Hint('Tap the picture to look at it · check the copies to delete');
          final g = _groups[i - 1];
          final first = g.first;
          return Card(
            margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            clipBehavior: Clip.antiAlias,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // What the file is: the same for every copy.
                InkWell(
                  onTap: () => _preview(context, first, g),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 72,
                          height: 72,
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              FileThumb(path: first.path, kind: first.kind, radius: 14),
                              if (first.kind.isVisual || first.kind == FileKind.audio)
                                Positioned(
                                  right: 4,
                                  bottom: 4,
                                  child: Container(
                                    padding: const EdgeInsets.all(3),
                                    decoration: const BoxDecoration(color: Color(0x99000000), shape: BoxShape.circle),
                                    child: const Icon(Icons.zoom_in_rounded, size: 14, color: Colors.white),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(first.name,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontWeight: FontWeight.w600)),
                              const SizedBox(height: 4),
                              Text(
                                '${g.length} copies · ${formatBytes(first.size)} each',
                                style: TextStyle(fontWeight: FontWeight.w700, color: scheme.primary, fontSize: 13),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Divider(height: 1, color: scheme.outlineVariant.withValues(alpha: 0.5)),
                // Where each copy is.
                for (final (j, m) in g.indexed)
                  ListTile(
                    onTap: () => _toggle(m),
                    selected: _selected.contains(m.path),
                    selectedTileColor: scheme.primary.withValues(alpha: 0.08),
                    selectedColor: scheme.onSurface,
                    dense: true,
                    contentPadding: const EdgeInsets.only(left: 16, right: 4),
                    leading: Icon(Icons.folder_rounded, color: FileKind.folder.color),
                    trailing: RoundCheck(value: _selected.contains(m.path), onChanged: (_) => _toggle(m)),
                    title: Text(
                      m.parentPath.replaceFirst(MediaService.root, 'Storage'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500),
                    ),
                    subtitle: Row(
                      children: [
                        Text(shortDate(m.modified), style: const TextStyle(fontSize: 12)),
                        if (j == 0) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
                            decoration: BoxDecoration(
                              color: const Color(0xFF34C77B).withValues(alpha: 0.18),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: const Text('Oldest',
                                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFF1E9E61))),
                          ),
                        ],
                      ],
                    ),
                  ),
                const SizedBox(height: 4),
              ],
            ),
          );
        },
      ),
      ),
    );
  }
}
