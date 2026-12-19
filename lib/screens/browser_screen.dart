import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../widgets/fast_scroller.dart';
import '../models/file_kind.dart';
import '../models/media_item.dart';
import '../services/clipboard_service.dart';
import '../services/file_ops.dart';
import '../services/media_service.dart';
import '../services/settings_service.dart';
import '../widgets/common.dart';
import '../widgets/toast.dart';
import '../widgets/file_tile.dart';
import '../widgets/selection_bar.dart';
import '../widgets/thumbnail.dart';
import 'open_file.dart';
import 'player_screen.dart';

/// Browse folders. Starts at [path]; going up stops at [path] unless it is
/// the storage root's child, in which case breadcrumbs reach the root.
class BrowserScreen extends StatefulWidget {
  const BrowserScreen({super.key, required this.path, this.title});

  final String path;
  final String? title;

  @override
  State<BrowserScreen> createState() => _BrowserScreenState();
}

class _BrowserScreenState extends State<BrowserScreen> {
  final _settings = SettingsService.instance;
  final _clipboard = ClipboardService.instance;
  final Set<String> _selected = {};

  late String _path = widget.path;
  List<MediaItem>? _items;
  String? _error;

  /// Scroll offsets of folders above, to come back to the same spot.
  final Map<String, double> _offsets = {};
  ScrollController _scroll = ScrollController();

  /// The storage volume this browser is on (internal, SD card or USB).
  late final String _root = MediaService.instance.volumeRootOf(widget.path);

  @override
  void initState() {
    super.initState();
    _load();
    FileEvents.instance.addListener(_reload);
    _clipboard.addListener(_onClipboard);
    _settings.addListener(_reload);
  }

  @override
  void dispose() {
    FileEvents.instance.removeListener(_reload);
    _clipboard.removeListener(_onClipboard);
    _settings.removeListener(_reload);
    _scroll.dispose();
    super.dispose();
  }

  void _onClipboard() => setState(() {});
  void _reload() => _load(keepScroll: true);

  Future<void> _load({bool keepScroll = false}) async {
    final path = _path;
    try {
      final raw = await compute(_listDir, (path, _settings.showHidden));
      if (!mounted || path != _path) return;
      final items = raw.map((m) => MediaItem(
            path: m.$1,
            size: m.$3,
            modified: DateTime.fromMillisecondsSinceEpoch(m.$4),
            kind: m.$2 ? FileKind.folder : null,
            childCount: m.$5,
          ));
      setState(() {
        _items = _sorted(items.toList());
        _error = null;
        _selected.removeWhere((p) => !_items!.any((m) => m.path == p));
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _items = [];
        _error = e is FileSystemException ? (e.osError?.message ?? e.message) : '$e';
      });
    }
    if (!keepScroll) {
      final offset = _offsets.remove(path) ?? 0;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scroll.hasClients) _scroll.jumpTo(offset.clamp(0, _scroll.position.maxScrollExtent));
      });
    }
  }

  List<MediaItem> _sorted(List<MediaItem> list) {
    int byName(MediaItem a, MediaItem b) => a.name.toLowerCase().compareTo(b.name.toLowerCase());
    list.sort((a, b) {
      if (a.isFolder != b.isFolder) return a.isFolder ? -1 : 1;
      return switch (_settings.sortBy) {
        SortBy.name => byName(a, b),
        SortBy.date => b.modified.compareTo(a.modified),
        SortBy.size => a.isFolder ? byName(a, b) : b.size.compareTo(a.size),
      };
    });
    return list;
  }

  void _go(String path) {
    if (path == _path) return;
    if (path.startsWith('$_path/') && _scroll.hasClients) _offsets[_path] = _scroll.offset;
    final old = _scroll;
    setState(() {
      _path = path;
      _items = null;
      _selected.clear();
      _scroll = ScrollController();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
    _load();
  }

  bool get _canGoUp => _path != widget.path && _path != _root && _path.startsWith(_root);

  String get _title {
    if (_path == _root) return MediaService.instance.volumeLabelOf(_root);
    if (_path == widget.path && widget.title != null) return widget.title!;
    return FileOps.nameOf(_path);
  }

  void _toggle(MediaItem m) => setState(() => _selected.contains(m.path) ? _selected.remove(m.path) : _selected.add(m.path));

  void _open(MediaItem m) {
    if (_selected.isNotEmpty) return _toggle(m);
    if (m.isFolder) return _go(m.path);
    openFile(context, m, siblings: (_items ?? []).where((i) => !i.isFolder).toList());
  }

  Future<void> _newFolder() async {
    final name = await askName(context, title: 'New folder', action: 'Create');
    if (name == null || name.trim().isEmpty) return;
    try {
      await FileOps.createFolder(_path, name);
    } catch (e) {
      if (mounted) showSnack(context, e is FormatException ? e.message : 'Could not create folder');
    }
  }

  Future<void> _paste() async {
    final overlay = Navigator.of(context, rootNavigator: true).overlay!;
    final result = await _clipboard.paste(_path);
    Toast.showOn(
      overlay,
      result.message,
      kind: ToastKind.success,
      actionLabel: result.moves.isEmpty ? null : 'Undo',
      onAction: result.moves.isEmpty ? null : () => _clipboard.undoMoves(result.moves),
    );
  }

  void _showViewOptions() {
    showModalBottomSheet(
      context: context,
      builder: (sheet) => ListenableBuilder(
        listenable: _settings,
        builder: (sheet, _) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('View', style: Theme.of(sheet).textTheme.titleMedium),
                const SizedBox(height: 12),
                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(value: false, icon: Icon(Icons.view_list_rounded), label: Text('List')),
                    ButtonSegment(value: true, icon: Icon(Icons.grid_view_rounded), label: Text('Grid')),
                  ],
                  selected: {_settings.gridView},
                  onSelectionChanged: (s) => _settings.setGridView(s.first),
                ),
                const SizedBox(height: 20),
                Text('Sort by', style: Theme.of(sheet).textTheme.titleMedium),
                const SizedBox(height: 12),
                SegmentedButton<SortBy>(
                  segments: const [
                    ButtonSegment(value: SortBy.name, label: Text('Name')),
                    ButtonSegment(value: SortBy.date, label: Text('Date')),
                    ButtonSegment(value: SortBy.size, label: Text('Size')),
                  ],
                  selected: {_settings.sortBy},
                  onSelectionChanged: (s) => _settings.setSortBy(s.first),
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Show hidden files'),
                  value: _settings.showHidden,
                  onChanged: _settings.setShowHidden,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    final selecting = _selected.isNotEmpty;
    final scheme = Theme.of(context).colorScheme;

    return PopScope(
      canPop: !selecting && !_canGoUp,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (selecting) {
          setState(_selected.clear);
        } else if (_canGoUp) {
          _go(_path.substring(0, _path.lastIndexOf('/')));
        }
      },
      child: Scaffold(
        appBar: selecting
            ? SelectionAppBar(
                selected: _selected,
                total: items?.length ?? 0,
                onClear: () => setState(_selected.clear),
                onSelectAll: () => setState(() {
                  if (_selected.length == items!.length) {
                    _selected.clear();
                  } else {
                    _selected.addAll(items.map((m) => m.path));
                  }
                }),
              )
            : AppBar(
                title: Text(_title),
                actions: [
                  IconButton(
                    icon: Icon(_settings.gridView ? Icons.view_list_rounded : Icons.grid_view_rounded),
                    tooltip: _settings.gridView ? 'List view' : 'Grid view',
                    onPressed: () => _settings.setGridView(!_settings.gridView),
                  ),
                  IconButton(icon: const Icon(Icons.tune_rounded), tooltip: 'View options', onPressed: _showViewOptions),
                ],
              ),
        floatingActionButton: selecting
            ? null
            : _clipboard.hasItem
                ? FloatingActionButton.extended(
                    onPressed: _paste,
                    icon: Icon(_clipboard.item!.action == ClipboardAction.cut
                        ? Icons.drive_file_move_rounded
                        : Icons.content_paste_rounded),
                    label: Text(_clipboard.item!.action == ClipboardAction.cut
                        ? 'Move ${_clipboard.item!.paths.length} here'
                        : 'Paste ${_clipboard.item!.paths.length}'),
                  )
                : FloatingActionButton(
                    onPressed: _newFolder,
                    tooltip: 'New folder',
                    child: const Icon(Icons.create_new_folder_rounded),
                  ),
        bottomNavigationBar: const MiniPlayer(),
        body: Column(
          children: [
            _Breadcrumbs(path: _path, base: widget.path, root: _root, title: widget.title, onTap: _go),
            if (_clipboard.hasItem)
              Container(
                margin: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                padding: const EdgeInsets.only(left: 14),
                decoration: BoxDecoration(
                  color: scheme.primaryContainer.withValues(alpha: 0.6),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  children: [
                    Icon(Icons.content_paste_rounded, size: 18, color: scheme.onPrimaryContainer),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        '${_clipboard.item!.paths.length} item(s) ready to '
                        '${_clipboard.item!.action == ClipboardAction.cut ? 'move' : 'paste'}',
                        style: TextStyle(color: scheme.onPrimaryContainer, fontSize: 13),
                      ),
                    ),
                    TextButton(onPressed: _clipboard.clear, child: const Text('Cancel')),
                  ],
                ),
              ),
            Expanded(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 180),
                child: KeyedSubtree(
                  key: ValueKey(_path),
                  child: items == null
                      ? const Center(child: CircularProgressIndicator())
                      : _error != null
                          ? EmptyState(icon: Icons.lock_outline_rounded, title: "Can't open this folder", subtitle: _error)
                          : items.isEmpty
                              ? const EmptyState(icon: Icons.folder_open_rounded, title: 'This folder is empty')
                              : RefreshIndicator(
                                  onRefresh: () => _load(keepScroll: true),
                                  child: FastScroller(
                                    labelFor: (f) => sortLabel(itemAt(items, f), _settings.sortBy),
                                    child: _settings.gridView ? _grid(items) : _list(items),
                                  ),
                                ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _list(List<MediaItem> items) {
    return ListView.builder(
      controller: _scroll,
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.only(top: 4, bottom: 96),
      // Every row is as tall as this one: no guessing when jumping far.
      prototypeItem: items.isEmpty ? null : FileTile(item: items.first, subtitle: '0 items', onTap: () {}),
      itemCount: items.length,
      itemBuilder: (context, i) {
        final m = items[i];
        return FileTile(
          item: m,
          selected: _selected.contains(m.path),
          selecting: _selected.isNotEmpty,
          dimmed: _clipboard.item?.action == ClipboardAction.cut && _clipboard.contains(m.path),
          subtitle: m.isFolder ? '${m.childCount ?? 0} items' : null,
          onTap: () => _open(m),
          onLongPress: () => _toggle(m),
          onMore: () => showFileActions(context, m.path),
        );
      },
    );
  }

  Widget _grid(List<MediaItem> items) {
    final scheme = Theme.of(context).colorScheme;
    return GridView.builder(
      controller: _scroll,
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 96),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 130,
        mainAxisSpacing: 12,
        crossAxisSpacing: 10,
        childAspectRatio: 0.78,
      ),
      itemCount: items.length,
      itemBuilder: (context, i) {
        final m = items[i];
        final selected = _selected.contains(m.path);
        final dimmed = _clipboard.item?.action == ClipboardAction.cut && _clipboard.contains(m.path);
        return Opacity(
          opacity: dimmed ? 0.45 : 1,
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () => _open(m),
            onLongPress: () => _toggle(m),
            child: Ink(
              decoration: BoxDecoration(
                color: selected ? scheme.primary.withValues(alpha: 0.14) : null,
                borderRadius: BorderRadius.circular(16),
              ),
              padding: const EdgeInsets.all(6),
              child: Column(
                children: [
                  Expanded(
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        m.isFolder
                            ? const FittedBox(child: KindIcon(FileKind.folder, size: 80, radius: 22))
                            : FileThumb(path: m.path, kind: m.kind, radius: 14, iconScale: 0.4),
                        if (selected)
                          Align(
                            alignment: Alignment.topRight,
                            child: CircleAvatar(
                              radius: 11,
                              backgroundColor: scheme.primary,
                              child: Icon(Icons.check_rounded, size: 15, color: scheme.onPrimary),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(m.name,
                      maxLines: 2,
                      textAlign: TextAlign.center,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12, height: 1.2)),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Lists a folder off the UI thread.
/// Each entry: (path, isDir, size, modifiedMs, childCount).
List<(String, bool, int, int, int?)> _listDir((String, bool) args) {
  final (path, showHidden) = args;
  final out = <(String, bool, int, int, int?)>[];
  for (final e in Directory(path).listSync(followLinks: false)) {
    final name = e.path.substring(e.path.lastIndexOf('/') + 1);
    if (!showHidden && name.startsWith('.')) continue;
    final stat = e.statSync();
    final isDir = stat.type == FileSystemEntityType.directory;
    int? children;
    if (isDir) {
      try {
        children = Directory(e.path)
            .listSync(followLinks: false)
            .where((c) => showHidden || !c.path.substring(c.path.lastIndexOf('/') + 1).startsWith('.'))
            .length;
      } catch (_) {
        children = 0;
      }
    }
    out.add((e.path, isDir, stat.size, stat.modified.millisecondsSinceEpoch, children));
  }
  return out;
}

class _Breadcrumbs extends StatefulWidget {
  const _Breadcrumbs({required this.path, required this.base, required this.root, required this.title, required this.onTap});

  final String path;
  final String base;
  final String root;
  final String? title;
  final ValueChanged<String> onTap;

  @override
  State<_Breadcrumbs> createState() => _BreadcrumbsState();
}

class _BreadcrumbsState extends State<_Breadcrumbs> {
  final _scroll = ScrollController();

  @override
  void didUpdateWidget(covariant _Breadcrumbs old) {
    super.didUpdateWidget(old);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(_scroll.position.maxScrollExtent,
            duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
      }
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Crumbs start at the storage root when we are inside it, else at base.
    final start = widget.path.startsWith(widget.root) ? widget.root : widget.base;
    final crumbs = <(String, String)>[];
    var p = widget.path;
    while (true) {
      final label = p == widget.root
          ? (widget.root == MediaService.root ? 'Storage' : MediaService.instance.volumeLabelOf(widget.root))
          : (p == widget.base && widget.title != null ? widget.title! : p.substring(p.lastIndexOf('/') + 1));
      crumbs.insert(0, (label, p));
      if (p == start || !p.contains('/') || p.length <= start.length) break;
      p = p.substring(0, p.lastIndexOf('/'));
    }
    if (crumbs.length <= 1) return const SizedBox(height: 4);

    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      height: 44,
      child: ListView.separated(
        controller: _scroll,
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        itemCount: crumbs.length,
        separatorBuilder: (_, _) => Icon(Icons.chevron_right_rounded, size: 18, color: scheme.onSurfaceVariant),
        itemBuilder: (_, i) {
          final (label, path) = crumbs[i];
          final last = i == crumbs.length - 1;
          return Material(
            color: last ? scheme.primary.withValues(alpha: 0.14) : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            child: InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: last ? null : () => widget.onTap(path),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (i == 0) ...[
                      Icon(widget.root == MediaService.root ? Icons.smartphone_rounded : Icons.sd_card_rounded, size: 15, color: last ? scheme.primary : scheme.onSurfaceVariant),
                      const SizedBox(width: 4),
                    ],
                    Text(
                      label,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: last ? FontWeight.w700 : FontWeight.w500,
                        color: last ? scheme.primary : scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
