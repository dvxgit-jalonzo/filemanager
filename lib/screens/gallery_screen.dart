import 'dart:async';

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../widgets/fast_scroller.dart';
import '../widgets/view_options_sheet.dart';
import '../models/file_kind.dart';
import '../models/media_item.dart';
import '../services/file_ops.dart';
import '../services/media_service.dart';
import '../services/settings_service.dart';
import '../utils/format.dart';
import '../widgets/common.dart';
import '../widgets/selection_bar.dart';
import '../widgets/thumbnail.dart';
import 'open_file.dart';

/// Photos or videos: a timeline grouped by day, and albums by folder.
/// With [albumPath], only that folder's items, without the Albums tab.
class GalleryScreen extends StatefulWidget {
  const GalleryScreen({super.key, required this.category, this.albumPath, this.title});

  final Category category;
  final String? albumPath;
  final String? title;

  @override
  State<GalleryScreen> createState() => _GalleryScreenState();
}

class _GalleryScreenState extends State<GalleryScreen> {
  final _settings = SettingsService.instance;
  List<MediaItem>? _items;
  final Set<String> _selected = {};

  bool get _isAlbum => widget.albumPath != null;

  @override
  void initState() {
    super.initState();
    _load();
    FileEvents.instance.addListener(_load);
    _settings.addListener(_onSettings);
  }

  void _onSettings() => setState(() {});

  @override
  void dispose() {
    FileEvents.instance.removeListener(_load);
    _settings.removeListener(_onSettings);
    super.dispose();
  }

  Future<void> _load() async {
    var items = await MediaService.instance.query(widget.category);
    if (_isAlbum) items = items.where((m) => m.parentPath == widget.albumPath).toList();
    if (!mounted) return;
    setState(() {
      _items = items;
      _selected.removeWhere((p) => !items.any((m) => m.path == p));
    });
  }

  void _toggle(MediaItem m) => setState(() => _selected.contains(m.path) ? _selected.remove(m.path) : _selected.add(m.path));

  void _showViewOptions() {
    showViewOptions(
      context,
      title: 'View',
      icon: Icons.tune_rounded,
      listenable: _settings,
      builder: (sheet) => [
        OptionSection(
          title: 'Grid size',
          child: ChoiceGrid<int>(
            value: _settings.galleryColumns,
            onChanged: _settings.setGalleryColumns,
            choices: [
              for (final (cols, label) in const [(2, 'Large'), (3, 'Medium'), (4, 'Small'), (5, 'Tiny')])
                Choice(cols, label, picture: (on) => GridPicture(columns: cols, selected: on)),
            ],
          ),
        ),
        OptionSection(
          title: 'Sort by',
          child: ChoiceGrid<GallerySort>(
            value: _settings.gallerySort,
            onChanged: _settings.setGallerySort,
            choices: const [
              Choice(GallerySort.newest, 'Newest', icon: Icons.arrow_downward_rounded),
              Choice(GallerySort.oldest, 'Oldest', icon: Icons.arrow_upward_rounded),
              Choice(GallerySort.largest, 'Largest', icon: Icons.data_usage_rounded),
              Choice(GallerySort.name, 'Name', icon: Icons.sort_by_alpha_rounded),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Text(
          'Tip: pinch the grid with two fingers to change its size.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 12, color: Theme.of(sheet).colorScheme.onSurfaceVariant),
        ),
      ],
    );
  }

  // The items in the chosen order, worked out once per list and order.
  List<MediaItem>? _sortedFrom;
  GallerySort? _sortedBy;
  List<MediaItem> _sorted = const [];

  List<MediaItem> _inOrder(List<MediaItem> items) {
    final sort = _settings.gallerySort;
    if (identical(items, _sortedFrom) && sort == _sortedBy) return _sorted;
    _sortedFrom = items;
    _sortedBy = sort;
    return _sorted = switch (sort) {
      GallerySort.newest => items, // as queried
      GallerySort.oldest => items.reversed.toList(),
      GallerySort.largest => List.of(items)..sort((a, b) => b.size.compareTo(a.size)),
      GallerySort.name => List.of(items)..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase())),
    };
  }

  String _labelFor(MediaItem m) => switch (_settings.gallerySort) {
        GallerySort.newest || GallerySort.oldest => monthLabel(m.modified),
        GallerySort.largest => formatBytes(m.size),
        GallerySort.name => m.name.isEmpty ? '' : m.name.substring(0, 1).toUpperCase(),
      };

  @override
  Widget build(BuildContext context) {
    final title = widget.title ?? widget.category.label;
    final items = _items == null ? null : _inOrder(_items!);
    final selecting = _selected.isNotEmpty;

    Widget timeline() => items == null
        ? const Center(child: CircularProgressIndicator())
        : items.isEmpty
            ? EmptyState(
                icon: widget.category.icon,
                title: 'No ${widget.category.label.toLowerCase()} yet',
                subtitle: 'They will show up here as soon as you have some.',
              )
            : RefreshIndicator(
                onRefresh: _load,
                child: _Timeline(
                  items: items,
                  byDay: _settings.gallerySort == GallerySort.newest || _settings.gallerySort == GallerySort.oldest,
                  labelOf: _labelFor,
                  columns: _settings.galleryColumns,
                  selected: _selected,
                  onTap: (m) => selecting ? _toggle(m) : openFile(context, m, siblings: items),
                  onSelectionChanged: (next) => setState(() => _selected
                    ..clear()
                    ..addAll(next)),
                  onColumnsChanged: _settings.setGalleryColumns,
                ),
              );

    final PreferredSizeWidget? appBar = selecting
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
        : null;

    final actions = [
      IconButton(icon: const Icon(Icons.tune_rounded), tooltip: 'View', onPressed: _showViewOptions),
    ];

    return PopScope(
      canPop: !selecting,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(_selected.clear);
      },
      child: _isAlbum
          ? Scaffold(
              appBar: appBar ??
                  AppBar(
                    title: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title),
                        if (items != null)
                          Text('${items.length} items', style: Theme.of(context).textTheme.bodySmall),
                      ],
                    ),
                    actions: actions,
                  ),
              body: timeline(),
            )
          : DefaultTabController(
              length: 2,
              child: Scaffold(
                appBar: appBar ??
                    AppBar(
                      title: Text(title),
                      actions: actions,
                      bottom: const TabBar(
                        tabs: [Tab(text: 'All'), Tab(text: 'Albums')],
                        dividerColor: Colors.transparent,
                      ),
                    ),
                body: TabBarView(
                  children: [
                    timeline(),
                    items == null
                        ? const Center(child: CircularProgressIndicator())
                        : _Albums(items: items, category: widget.category),
                  ],
                ),
              ),
            ),
    );
  }
}

/// The photo grid grouped by day. Pinch to change the grid size; long-press
/// and drag to select a run of photos.
class _Timeline extends StatefulWidget {
  const _Timeline({
    required this.items,
    required this.byDay,
    required this.labelOf,
    required this.columns,
    required this.selected,
    required this.onTap,
    required this.onSelectionChanged,
    required this.onColumnsChanged,
  });

  final List<MediaItem> items;

  /// Split into days with a header each (when sorted by date).
  final bool byDay;

  /// The fast scroller's bubble for an item.
  final String Function(MediaItem) labelOf;
  final int columns;
  final Set<String> selected;
  final ValueChanged<MediaItem> onTap;
  final ValueChanged<Set<String>> onSelectionChanged;
  final ValueChanged<int> onColumnsChanged;

  @override
  State<_Timeline> createState() => _TimelineState();
}

class _TimelineState extends State<_Timeline> {
  final _scroll = ScrollController();

  // Drag-to-select
  int? _anchor;
  bool _selecting = true; // the drag selects (true) or deselects (false)
  Set<String> _base = {};
  Timer? _autoScroll;
  Offset _lastPointer = Offset.zero;

  // Pinch
  bool _pinched = false;

  @override
  void dispose() {
    _autoScroll?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  /// Index of the tile under a screen position. Tiles carry their index in
  /// a [MetaData] so a hit test can find them.
  int? _indexAt(Offset global) {
    final result = HitTestResult();
    WidgetsBinding.instance.hitTestInView(result, global, View.of(context).viewId);
    for (final entry in result.path) {
      final target = entry.target;
      if (target is RenderMetaData && target.metaData is int) return target.metaData as int;
    }
    return null;
  }

  void _dragStart(LongPressStartDetails d) {
    final i = _indexAt(d.globalPosition);
    if (i == null) return;
    HapticFeedback.selectionClick();
    final path = widget.items[i].path;
    _anchor = i;
    _base = Set.of(widget.selected);
    _selecting = !_base.contains(path);
    _applyRange(i);
  }

  void _dragMove(LongPressMoveUpdateDetails d) {
    if (_anchor == null) return;
    _lastPointer = d.globalPosition;
    final i = _indexAt(d.globalPosition);
    if (i != null) _applyRange(i);
    _maybeAutoScroll();
  }

  void _dragEnd() {
    _anchor = null;
    _autoScroll?.cancel();
    _autoScroll = null;
  }

  void _applyRange(int to) {
    final a = _anchor!;
    final range = widget.items.sublist(a < to ? a : to, (a < to ? to : a) + 1).map((m) => m.path);
    final next = Set.of(_base);
    _selecting ? next.addAll(range) : next.removeAll(range);
    widget.onSelectionChanged(next);
  }

  /// While dragging near the top or bottom edge, keep scrolling.
  void _maybeAutoScroll() {
    final box = context.findRenderObject() as RenderBox?;
    if (box == null) return;
    final local = box.globalToLocal(_lastPointer);
    const edge = 72.0;
    final double speed = local.dy < edge
        ? -(edge - local.dy) / 3
        : local.dy > box.size.height - edge
            ? (local.dy - (box.size.height - edge)) / 3
            : 0.0;
    if (speed == 0) {
      _autoScroll?.cancel();
      _autoScroll = null;
      return;
    }
    _autoScroll ??= Timer.periodic(const Duration(milliseconds: 16), (_) {
      if (!_scroll.hasClients || _anchor == null) return;
      final box = context.findRenderObject() as RenderBox?;
      if (box == null) return;
      final y = box.globalToLocal(_lastPointer).dy;
      final double v = y < edge ? -(edge - y) / 3 : (y > box.size.height - edge ? (y - (box.size.height - edge)) / 3 : 0.0);
      final pos = _scroll.position;
      _scroll.jumpTo((pos.pixels + v).clamp(pos.minScrollExtent, pos.maxScrollExtent));
      final i = _indexAt(_lastPointer);
      if (i != null) _applyRange(i);
    });
  }

  void _scaleUpdate(ScaleUpdateDetails d) {
    if (d.pointerCount < 2 || _pinched) return;
    var cols = widget.columns;
    if (d.scale > 1.3) cols--;
    if (d.scale < 0.75) cols++;
    cols = cols.clamp(2, 6);
    if (cols != widget.columns) {
      _pinched = true;
      HapticFeedback.lightImpact();
      widget.onColumnsChanged(cols);
    }
  }

  // The grid is one list of rows: a day header, or up to [columns] tiles.
  // Every row's height is known up front, so jumping anywhere (the fast
  // scroller, a fling) costs the same as a small scroll, with no guessing
  // and no correcting.
  List<MediaItem>? _rowsItems;
  int _rowsColumns = 0;
  bool? _rowsByDay;
  List<_Row> _rows = const [];

  static const _headerExtent = 48.0;
  static const _footerExtent = 100.0;
  static const _gap = 3.0;
  static const _sidePadding = 4.0;

  List<_Row> _rowsFor(List<MediaItem> items, int columns, bool byDay) {
    if (identical(items, _rowsItems) && columns == _rowsColumns && byDay == _rowsByDay) return _rows;
    final rows = <_Row>[];
    if (!byDay) {
      rows.add(const _Row.spacer());
      for (var r = 0; r < items.length; r += columns) {
        rows.add(_Row.tiles(r, (r + columns).clamp(0, items.length)));
      }
    }
    var i = byDay ? 0 : items.length;
    while (i < items.length) {
      final label = dayLabel(items[i].modified);
      var end = i + 1;
      while (end < items.length && dayLabel(items[end].modified) == label) {
        end++;
      }
      rows.add(_Row.header(label, end - i));
      for (var r = i; r < end; r += columns) {
        rows.add(_Row.tiles(r, (r + columns).clamp(0, end)));
      }
      i = end;
    }
    rows.add(const _Row.footer());
    _rowsItems = items;
    _rowsColumns = columns;
    _rowsByDay = byDay;
    _offsetsWidth = -1;
    return _rows = rows;
  }

  double _tileSize(double width, int columns) => (width - _sidePadding * 2 - _gap * (columns - 1)) / columns;

  double _extentOf(_Row row, double width, int columns) => switch (row.kind) {
        _RowKind.header => _headerExtent,
        _RowKind.tiles => _tileSize(width, columns) + _gap,
        _RowKind.footer => _footerExtent,
        _RowKind.spacer => 8,
      };

  // The grid's width, as last laid out.
  double _gridWidth = 0;

  // Where each row starts, for the scroller's month label.
  double _offsetsWidth = -1;
  List<double> _offsets = const [];

  String? _labelAt(double fraction) {
    final position = _scroll.hasClients ? _scroll.position : null;
    if (position == null || !position.hasContentDimensions || _rows.isEmpty) return null;
    final width = _gridWidth;
    if (width != _offsetsWidth) {
      final offsets = <double>[];
      var y = 0.0;
      for (final r in _rows) {
        offsets.add(y);
        y += _extentOf(r, width, _rowsColumns);
      }
      _offsets = offsets;
      _offsetsWidth = width;
    }
    final target = fraction * position.maxScrollExtent;
    var lo = 0, hi = _offsets.length - 1;
    while (lo < hi) {
      final mid = (lo + hi + 1) ~/ 2;
      _offsets[mid] <= target ? lo = mid : hi = mid - 1;
    }
    // The first tile at or after that row.
    for (var r = lo; r < _rows.length; r++) {
      if (_rows[r].kind == _RowKind.tiles) return widget.labelOf(_rowsItems![_rows[r].start]);
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final items = widget.items;
    final columns = widget.columns;
    final selecting = widget.selected.isNotEmpty;
    final rows = _rowsFor(items, columns, widget.byDay);
    final theme = Theme.of(context);
    final radius = columns <= 2 ? 16.0 : (columns >= 5 ? 4.0 : 8.0);

    return GestureDetector(
      onLongPressStart: _dragStart,
      onLongPressMoveUpdate: _dragMove,
      onLongPressEnd: (_) => _dragEnd(),
      onScaleStart: (_) => _pinched = false,
      onScaleUpdate: _scaleUpdate,
      child: FastScroller(
        labelFor: _labelAt,
        child: CustomScrollView(
          controller: _scroll,
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverVariedExtentList.builder(
              itemCount: rows.length,
              itemExtentBuilder: (index, dims) {
                if (index >= rows.length) return null;
                _gridWidth = dims.crossAxisExtent;
                return _extentOf(rows[index], dims.crossAxisExtent, columns);
              },
              itemBuilder: (context, index) {
                final row = rows[index];
                switch (row.kind) {
                  case _RowKind.footer || _RowKind.spacer:
                    return const SizedBox.shrink();
                  case _RowKind.header:
                    return Padding(
                      padding: const EdgeInsets.fromLTRB(16, 18, 16, 6),
                      child: Row(
                        children: [
                          Text(row.label!, style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                          const SizedBox(width: 8),
                          Text('${row.count}',
                              style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
                        ],
                      ),
                    );
                  case _RowKind.tiles:
                    return Padding(
                      padding: const EdgeInsets.fromLTRB(_sidePadding, 0, _sidePadding, _gap),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (var c = 0; c < columns; c++) ...[
                            if (c > 0) const SizedBox(width: _gap),
                            Expanded(
                              child: row.start + c < row.end
                                  ? MetaData(
                                      metaData: row.start + c,
                                      behavior: HitTestBehavior.opaque,
                                      child: MediaTile(
                                        key: ValueKey(items[row.start + c].path),
                                        item: items[row.start + c],
                                        hero: true,
                                        selected: widget.selected.contains(items[row.start + c].path),
                                        selecting: selecting,
                                        radius: radius,
                                        onTap: () => widget.onTap(items[row.start + c]),
                                      ),
                                    )
                                  : const SizedBox.shrink(),
                            ),
                          ],
                        ],
                      ),
                    );
                }
              },
            ),
          ],
        ),
      ),
    );
  }
}

enum _RowKind { header, tiles, footer, spacer }

/// One row of the gallery grid.
class _Row {
  const _Row.header(String this.label, int this.count)
      : kind = _RowKind.header,
        start = 0,
        end = 0;
  const _Row.tiles(this.start, this.end)
      : kind = _RowKind.tiles,
        label = null,
        count = null;
  const _Row.spacer()
      : kind = _RowKind.spacer,
        start = 0,
        end = 0,
        label = null,
        count = null;
  const _Row.footer()
      : kind = _RowKind.footer,
        start = 0,
        end = 0,
        label = null,
        count = null;

  final _RowKind kind;
  final int start, end; // tiles: items[start..end)
  final String? label;
  final int? count;
}

/// A photo or video square with a selection check.
class MediaTile extends StatelessWidget {
  const MediaTile({
    super.key,
    required this.item,
    required this.selected,
    required this.selecting,
    required this.onTap,
    this.onLongPress,
    this.radius = 8,
    this.hero = false,
  });

  final MediaItem item;
  final bool selected;
  final bool selecting;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final double radius;

  /// Fly into the viewer when opened.
  final bool hero;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    Widget thumb = FileThumb(path: item.path, kind: item.kind, duration: item.duration, radius: radius);
    if (hero) thumb = Hero(tag: heroTag(item.path), child: thumb);

    return GestureDetector(
      onTap: onTap,
      onLongPress: onLongPress,
      child: Stack(
        fit: StackFit.expand,
        children: [
          AnimatedPadding(
            duration: const Duration(milliseconds: 150),
            padding: EdgeInsets.all(selected ? 8 : 0),
            child: thumb,
          ),
          if (selecting)
            Positioned(
              top: 6,
              right: 6,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: selected ? scheme.primary : Colors.black26,
                  border: Border.all(color: Colors.white, width: 2),
                ),
                child: selected ? Icon(Icons.check_rounded, size: 16, color: scheme.onPrimary) : null,
              ),
            ),
        ],
      ),
    );
  }
}

class _Albums extends StatelessWidget {
  const _Albums({required this.items, required this.category});

  final List<MediaItem> items;
  final Category category;

  @override
  Widget build(BuildContext context) {
    final albums = <String, List<MediaItem>>{};
    for (final m in items) {
      albums.putIfAbsent(m.parentPath, () => []).add(m);
    }
    final entries = albums.entries.toList()..sort((a, b) => b.value.length.compareTo(a.value.length));
    if (entries.isEmpty) {
      return const EmptyState(icon: Icons.photo_album_rounded, title: 'No albums');
    }

    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        mainAxisSpacing: 18,
        crossAxisSpacing: 14,
        childAspectRatio: 0.82,
      ),
      itemCount: entries.length,
      itemBuilder: (context, i) {
        final e = entries[i];
        final cover = e.value.first;
        return InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: () => Navigator.of(context).push(MaterialPageRoute(
            builder: (_) => GalleryScreen(category: category, albumPath: e.key, title: cover.parentName),
          )),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: FileThumb(path: cover.path, kind: cover.kind, radius: 20, showVideoBadge: false),
              ),
              const SizedBox(height: 8),
              Text(cover.parentName,
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600)),
              Text('${e.value.length}',
                  style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant)),
            ],
          ),
        );
      },
    );
  }
}
