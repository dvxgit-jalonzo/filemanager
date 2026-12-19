import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../widgets/fast_scroller.dart';
import '../models/file_kind.dart';
import '../models/media_item.dart';
import '../services/media_service.dart';
import '../widgets/common.dart';
import '../widgets/file_tile.dart';
import 'browser_screen.dart';
import 'open_file.dart';

/// Search every file on the phone by name.
class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _ctrl = TextEditingController();
  Timer? _debounce;
  List<MediaItem>? _results;
  bool _busy = false;
  FileKind? _filter;
  int _seq = 0;

  @override
  void dispose() {
    _debounce?.cancel();
    _ctrl.dispose();
    super.dispose();
  }

  void _onChanged(String text) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () => _search(text));
    setState(() {});
  }

  Future<void> _search(String text) async {
    final seq = ++_seq;
    if (text.trim().isEmpty) {
      setState(() {
        _results = null;
        _busy = false;
      });
      return;
    }
    setState(() => _busy = true);
    final results = await MediaService.instance.search(text);
    if (!mounted || seq != _seq) return;
    setState(() {
      _results = results;
      _busy = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final results = _results;
    final shown = results?.where((m) => _filter == null || m.kind == _filter).toList();
    final kinds = {for (final m in results ?? <MediaItem>[]) m.kind}.toList()
      ..sort((a, b) => a.index.compareTo(b.index));

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: TextField(
          controller: _ctrl,
          autofocus: true,
          textInputAction: TextInputAction.search,
          onChanged: _onChanged,
          onSubmitted: _search,
          decoration: InputDecoration(
            hintText: 'Search files',
            prefixIcon: const Icon(Icons.search_rounded),
            suffixIcon: _ctrl.text.isEmpty
                ? null
                : IconButton(
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () {
                      _ctrl.clear();
                      _onChanged('');
                    },
                  ),
          ),
        ),
        actions: const [SizedBox(width: 12)],
        bottom: _busy
            ? const PreferredSize(preferredSize: Size.fromHeight(2), child: LinearProgressIndicator(minHeight: 2))
            : null,
      ),
      body: results == null
          ? EmptyState(
              icon: Icons.manage_search_rounded,
              title: 'Find anything',
              subtitle: 'Type part of a file name: photos, videos, music, documents…',
            )
          : results.isEmpty
          ? EmptyState(icon: Icons.search_off_rounded, title: 'No matches for "${_ctrl.text.trim()}"')
          : FastScroller(
              child: CustomScrollView(
                slivers: [
                  if (kinds.length > 1)
                    SliverToBoxAdapter(
                      child: SizedBox(
                        height: 52,
                        child: ListView(
                          scrollDirection: Axis.horizontal,
                          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                          children: [
                            Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: ChoiceChip(
                                label: Text('All ${results.length}'),
                                selected: _filter == null,
                                onSelected: (_) => setState(() => _filter = null),
                              ),
                            ),
                            for (final k in kinds)
                              Padding(
                                padding: const EdgeInsets.only(right: 8),
                                child: ChoiceChip(
                                  avatar: Icon(k.icon, size: 18, color: k.color),
                                  label: Text(k.label),
                                  selected: _filter == k,
                                  onSelected: (_) => setState(() => _filter = k),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  SliverList.builder(
                    itemCount: shown!.length,
                    itemBuilder: (context, i) {
                      final m = shown[i];
                      return FileTile(
                        item: m,
                        subtitle: m.parentPath.replaceFirst(MediaService.root, 'Storage'),
                        onTap: () => openFile(context, m, siblings: shown),
                        onMore: () => _showResultActions(m),
                      );
                    },
                  ),
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        results.length >= 300 ? 'Showing the first 300 matches' : '',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 12),
                      ),
                    ),
                  ),
                ],
              ),
            ),
    );
  }

  void _showResultActions(MediaItem m) {
    showModalBottomSheet(
      context: context,
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.folder_open_rounded),
              title: const Text('Show in folder'),
              onTap: () {
                Navigator.pop(sheet);
                Navigator.of(context).push(MaterialPageRoute(builder: (_) => BrowserScreen(path: m.parentPath)));
              },
            ),
            ListTile(
              leading: const Icon(Icons.more_horiz_rounded),
              title: const Text('More actions'),
              onTap: () {
                Navigator.pop(sheet);
                showFileActions(
                  context,
                  m.path,
                  onDeleted: () => _search(_ctrl.text),
                  onRenamed: (_) => _search(_ctrl.text),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
