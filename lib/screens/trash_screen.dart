import 'package:material_ui/material_ui.dart';

import '../widgets/fast_scroller.dart';
import '../models/file_kind.dart';
import '../services/file_ops.dart';
import '../services/settings_service.dart';
import '../services/trash_service.dart';
import '../utils/format.dart';
import '../widgets/common.dart';
import '../widgets/thumbnail.dart';

/// What was deleted in the last 30 days: restore it or delete it for good.
class TrashScreen extends StatefulWidget {
  const TrashScreen({super.key});

  @override
  State<TrashScreen> createState() => _TrashScreenState();
}

class _TrashScreenState extends State<TrashScreen> {
  final _trash = TrashService.instance;
  List<TrashEntry>? _entries;
  final Set<String> _selected = {};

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
    final entries = await _trash.list();
    if (!mounted) return;
    setState(() {
      _entries = entries;
      _selected.removeWhere((id) => !entries.any((e) => e.id == id));
    });
  }

  List<TrashEntry> get _chosen => (_entries ?? []).where((e) => _selected.contains(e.id)).toList();

  void _toggle(TrashEntry e) => setState(() => _selected.contains(e.id) ? _selected.remove(e.id) : _selected.add(e.id));

  Future<void> _restore(List<TrashEntry> entries) async {
    await runWithProgress(
      context,
      'Restoring…',
      (p) => FileOps.restore(entries, onProgress: p),
      delay: const Duration(milliseconds: 300),
    );
    if (!mounted) return;
    setState(_selected.clear);
    showSnack(context, 'Restored ${entries.length} item${entries.length == 1 ? '' : 's'}', kind: ToastKind.success);
  }

  Future<void> _deleteForever(List<TrashEntry> entries) async {
    if (!await confirmDelete(context, entries.length, name: entries.length == 1 ? entries.first.name : null)) return;
    if (!mounted) return;
    await runWithProgress(
      context,
      'Deleting…',
      (p) => _trash.deleteForever(entries, onProgress: p),
      delay: const Duration(milliseconds: 300),
    );
    FileEvents.instance.bump();
    if (!mounted) return;
    setState(_selected.clear);
    showSnack(context, 'Deleted for good', kind: ToastKind.success);
  }

  Future<void> _emptyTrash() async {
    final entries = _entries ?? [];
    if (entries.isEmpty) return;
    await _deleteForever(entries);
  }

  @override
  Widget build(BuildContext context) {
    final entries = _entries;
    final scheme = Theme.of(context).colorScheme;
    final selecting = _selected.isNotEmpty;
    final total = entries?.fold<int>(0, (s, e) => s + e.size) ?? 0;

    return PopScope(
      canPop: !selecting,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(_selected.clear);
      },
      child: Scaffold(
        appBar: selecting
            ? AppBar(
                backgroundColor: scheme.primaryContainer,
                foregroundColor: scheme.onPrimaryContainer,
                leading: IconButton(icon: const Icon(Icons.close_rounded), onPressed: () => setState(_selected.clear)),
                title: Text('${_selected.length} selected'),
                actions: [
                  IconButton(
                    icon: const Icon(Icons.select_all_rounded),
                    tooltip: 'Select all',
                    onPressed: () => setState(() => _selected.addAll(entries!.map((e) => e.id))),
                  ),
                ],
              )
            : AppBar(
                title: const Text('Trash'),
                actions: [
                  if (entries != null && entries.isNotEmpty)
                    TextButton(onPressed: _emptyTrash, child: const Text('Empty')),
                ],
              ),
        bottomNavigationBar: selecting
            ? SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                  child: Row(
                    children: [
                      Expanded(
                        child: FilledButton.tonalIcon(
                          onPressed: () => _restore(_chosen),
                          icon: const Icon(Icons.restore_rounded),
                          label: const Text('Restore'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(backgroundColor: scheme.error, foregroundColor: scheme.onError),
                          onPressed: () => _deleteForever(_chosen),
                          icon: const Icon(Icons.delete_forever_rounded),
                          label: const Text('Delete'),
                        ),
                      ),
                    ],
                  ),
                ),
              )
            : null,
        body: entries == null
            ? const Center(child: CircularProgressIndicator())
            : entries.isEmpty
            ? EmptyState(
                icon: Icons.delete_outline_rounded,
                title: 'Trash is empty',
                subtitle: SettingsService.instance.useTrash
                    ? 'Deleted files stay here for 30 days, so you can get them back.'
                    : 'Trash is off in Settings: deleted files are removed at once.',
              )
            : FastScroller(
                child: ListView(
                  padding: const EdgeInsets.only(bottom: 24),
                  children: [
                    Container(
                      margin: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: scheme.surfaceContainerHigh,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.info_outline_rounded, color: scheme.primary),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              '${entries.length} item${entries.length == 1 ? '' : 's'}'
                              '${total > 0 ? ' · ${formatBytes(total)}' : ''}. '
                              'Items are deleted for good after 30 days.',
                              style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 13),
                            ),
                          ),
                        ],
                      ),
                    ),
                    for (final e in entries) _tile(e, selecting),
                  ],
                ),
              ),
      ),
    );
  }

  Widget _tile(TrashEntry e, bool selecting) {
    final scheme = Theme.of(context).colorScheme;
    final selected = _selected.contains(e.id);
    final kind = e.isDir ? FileKind.folder : FileKind.fromPath(e.name);
    final from = e.originalPath.substring(0, e.originalPath.lastIndexOf('/')).split('/').last;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
      child: ListTile(
        selected: selected,
        selectedTileColor: scheme.primary.withValues(alpha: 0.12),
        leading: SizedBox(
          width: 48,
          height: 48,
          child: selected
              ? Container(
                  decoration: BoxDecoration(color: scheme.primary, borderRadius: BorderRadius.circular(14)),
                  child: Icon(Icons.check_rounded, color: scheme.onPrimary),
                )
              : e.isDir
              ? const KindIcon(FileKind.folder, size: 48)
              // The trashed file has no extension in its name, so say the kind.
              : FileThumb(key: ValueKey(e.trashPath), path: e.trashPath, kind: kind, radius: 14, showVideoBadge: false),
        ),
        title: Text(e.name, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text(
          'From $from · ${e.daysLeft} day${e.daysLeft == 1 ? '' : 's'} left',
          style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
        ),
        trailing: selecting
            ? null
            : IconButton(icon: const Icon(Icons.restore_rounded), tooltip: 'Restore', onPressed: () => _restore([e])),
        onTap: () => _toggle(e),
        onLongPress: () => _toggle(e),
      ),
    );
  }
}
