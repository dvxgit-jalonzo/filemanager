import 'package:material_ui/material_ui.dart';

import '../widgets/fast_scroller.dart';
import '../models/file_kind.dart';
import '../models/media_item.dart';
import '../services/audio_controller.dart';
import '../services/file_ops.dart';
import '../services/media_service.dart';
import '../services/settings_service.dart';
import '../widgets/common.dart';
import '../widgets/file_tile.dart';
import '../widgets/selection_bar.dart';
import 'open_file.dart';
import 'player_screen.dart';

/// A list of files from one category (music, documents, apps, archives,
/// downloads), with filter chips by kind and a sort menu.
class FilesScreen extends StatefulWidget {
  const FilesScreen({super.key, required this.category});

  final Category category;

  @override
  State<FilesScreen> createState() => _FilesScreenState();
}

class _FilesScreenState extends State<FilesScreen> {
  List<MediaItem>? _items;
  FileKind? _filter;
  late SortBy _sort = widget.category == Category.recent || SettingsService.instance.sortBy == SortBy.name
      ? SortBy.date
      : SettingsService.instance.sortBy;
  final Set<String> _selected = {};

  bool get _isMusic => widget.category == Category.audio;

  @override
  void initState() {
    super.initState();
    _load();
    FileEvents.instance.addListener(_load);
  }

  @override
  void dispose() {
    FileEvents.instance.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    final items = await MediaService.instance.query(widget.category);
    if (!mounted) return;
    setState(() {
      _items = items;
      _selected.removeWhere((p) => !items.any((m) => m.path == p));
    });
  }

  List<MediaItem> get _visible {
    final list = (_items ?? []).where((m) => _filter == null || m.kind == _filter).toList();
    switch (_sort) {
      case SortBy.name:
        list.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
      case SortBy.date:
        list.sort((a, b) => b.modified.compareTo(a.modified));
      case SortBy.size:
        list.sort((a, b) => b.size.compareTo(a.size));
    }
    return list;
  }

  void _toggle(MediaItem m) => setState(() => _selected.contains(m.path) ? _selected.remove(m.path) : _selected.add(m.path));

  @override
  Widget build(BuildContext context) {
    final items = _items;
    final visible = _visible;
    final selecting = _selected.isNotEmpty;
    final kinds = {for (final m in items ?? <MediaItem>[]) m.kind}.toList()..sort((a, b) => a.index.compareTo(b.index));

    return PopScope(
      canPop: !selecting,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(_selected.clear);
      },
      child: Scaffold(
        appBar: selecting
            ? SelectionAppBar(
                selected: _selected,
                total: visible.length,
                onClear: () => setState(_selected.clear),
                onSelectAll: () => setState(() {
                  if (_selected.length == visible.length) {
                    _selected.clear();
                  } else {
                    _selected.addAll(visible.map((m) => m.path));
                  }
                }),
                onDeleted: (paths) {
                  for (final p in paths) {
                    AudioController.instance.remove(p);
                  }
                },
              )
            : AppBar(
                title: Text(widget.category.label),
                actions: [
                  PopupMenuButton<SortBy>(
                    icon: const Icon(Icons.sort_rounded),
                    tooltip: 'Sort',
                    initialValue: _sort,
                    onSelected: (s) => setState(() => _sort = s),
                    itemBuilder: (_) => const [
                      PopupMenuItem(value: SortBy.date, child: Text('Newest first')),
                      PopupMenuItem(value: SortBy.name, child: Text('Name')),
                      PopupMenuItem(value: SortBy.size, child: Text('Largest first')),
                    ],
                  ),
                ],
              ),
        bottomNavigationBar: const MiniPlayer(),
        body: items == null
            ? const Center(child: CircularProgressIndicator())
            : items.isEmpty
                ? EmptyState(
                    icon: widget.category.icon,
                    title: 'No ${widget.category.label.toLowerCase()} found',
                    subtitle: 'Files you add will show up here.',
                  )
                : RefreshIndicator(
                    onRefresh: _load,
                    child: FastScroller(
                      labelFor: (f) => sortLabel(itemAt(visible, f), _sort),
                      child: CustomScrollView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      slivers: [
                        if (_isMusic)
                          SliverToBoxAdapter(child: _PlayButtons(songs: visible))
                        else if (kinds.length > 1)
                          SliverToBoxAdapter(
                            child: SizedBox(
                              height: 52,
                              child: ListView(
                                scrollDirection: Axis.horizontal,
                                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                                children: [
                                  _chip(null, 'All', items.length),
                                  for (final k in kinds) _chip(k, k.label, items.where((m) => m.kind == k).length),
                                ],
                              ),
                            ),
                          ),
                        SliverPrototypeExtentList.builder(
                          // Every row is as tall as this one: no guessing when jumping far.
                          prototypeItem: visible.isEmpty ? const SizedBox(height: 72) : FileTile(item: visible.first, onTap: () {}),
                          itemCount: visible.length,
                          itemBuilder: (context, i) {
                            final m = visible[i];
                            return FileTile(
                              item: m,
                              selected: _selected.contains(m.path),
                              selecting: selecting,
                              onTap: () => selecting ? _toggle(m) : openFile(context, m, siblings: visible),
                              onLongPress: () => _toggle(m),
                              onMore: () => showFileActions(
                                context,
                                m.path,
                                onDeleted: () => AudioController.instance.remove(m.path),
                              ),
                            );
                          },
                        ),
                        const SliverToBoxAdapter(child: SizedBox(height: 24)),
                      ],
                    ),
                    ),
                  ),
      ),
    );
  }

  Widget _chip(FileKind? kind, String label, int count) {
    final selected = _filter == kind;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: FilterChip(
        selected: selected,
        showCheckmark: false,
        avatar: kind == null ? null : Icon(kind.icon, size: 18, color: selected ? null : kind.color),
        label: Text('$label  $count'),
        onSelected: (_) => setState(() => _filter = kind),
      ),
    );
  }
}

class _PlayButtons extends StatelessWidget {
  const _PlayButtons({required this.songs});
  final List<MediaItem> songs;

  @override
  Widget build(BuildContext context) {
    Future<void> play({required bool shuffle}) async {
      final audio = AudioController.instance;
      if (audio.shuffle != shuffle) audio.toggleShuffle();
      final start = shuffle ? DateTime.now().millisecondsSinceEpoch % songs.length : 0;
      await audio.playQueue(songs, start);
      if (context.mounted) await Navigator.of(context).push(PlayerScreen.route());
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: Row(
        children: [
          Expanded(
            child: FilledButton.icon(
              style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14)),
              onPressed: () => play(shuffle: false),
              icon: const Icon(Icons.play_arrow_rounded),
              label: Text('Play all (${songs.length})'),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: FilledButton.tonalIcon(
              style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14)),
              onPressed: () => play(shuffle: true),
              icon: const Icon(Icons.shuffle_rounded),
              label: const Text('Shuffle'),
            ),
          ),
        ],
      ),
    );
  }
}
