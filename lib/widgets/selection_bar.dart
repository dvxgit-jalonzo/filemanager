import 'package:material_ui/material_ui.dart';

import '../services/clipboard_service.dart';
import '../services/file_ops.dart';
import '../services/settings_service.dart';
import 'common.dart';

/// The app bar shown while items are selected: count, select all, and
/// share / copy / move / delete for the selection.
class SelectionAppBar extends StatelessWidget implements PreferredSizeWidget {
  const SelectionAppBar({
    super.key,
    required this.selected,
    required this.total,
    required this.onClear,
    required this.onSelectAll,
    this.onDeleted,
  });

  final Set<String> selected;
  final int total;
  final VoidCallback onClear;
  final VoidCallback onSelectAll;
  /// Called with the deleted paths.
  final ValueChanged<List<String>>? onDeleted;

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final count = selected.length;

    return AppBar(
      backgroundColor: scheme.primaryContainer,
      foregroundColor: scheme.onPrimaryContainer,
      leading: IconButton(icon: const Icon(Icons.close_rounded), onPressed: onClear),
      title: Text('$count selected'),
      actions: [
        IconButton(
          tooltip: count == total ? 'Select none' : 'Select all',
          icon: Icon(count == total ? Icons.deselect_rounded : Icons.select_all_rounded),
          onPressed: onSelectAll,
        ),
        IconButton(
          tooltip: 'Share',
          icon: const Icon(Icons.share_rounded),
          onPressed: () async {
            final err = await FileOps.share(selected.toList());
            if (err != null && context.mounted) showSnack(context, err, kind: ToastKind.error);
          },
        ),
        IconButton(
          tooltip: 'Delete',
          icon: const Icon(Icons.delete_outline_rounded),
          onPressed: () async {
            final paths = selected.toList();
            if (!await removeWithUndo(context, paths)) return;
            onDeleted?.call(paths);
            onClear();
          },
        ),
        PopupMenuButton<String>(
          onSelected: (v) {
            final paths = selected.toList();
            if (v == 'zip') {
              compressToZip(context, paths);
            } else if (v == 'fav') {
              for (final p in paths) {
                if (!SettingsService.instance.isFavorite(p)) SettingsService.instance.toggleFavorite(p);
              }
              showSnack(context, 'Added ${paths.length} to favorites');
            } else if (v == 'copy') {
              ClipboardService.instance.copy(paths);
              showSnack(context, 'Copied ${paths.length}. Open a folder and tap Paste.');
            } else {
              ClipboardService.instance.cut(paths);
              showSnack(context, 'Open the destination folder and tap Move here.');
            }
            onClear();
          },
          itemBuilder: (_) => const [
            PopupMenuItem(value: 'copy', child: ListTile(leading: Icon(Icons.copy_rounded), title: Text('Copy'))),
            PopupMenuItem(value: 'move', child: ListTile(leading: Icon(Icons.drive_file_move_rounded), title: Text('Move'))),
            PopupMenuItem(value: 'fav', child: ListTile(leading: Icon(Icons.star_outline_rounded), title: Text('Add to favorites'))),
            PopupMenuItem(value: 'zip', child: ListTile(leading: Icon(Icons.folder_zip_rounded), title: Text('Compress to ZIP'))),
          ],
        ),
      ],
    );
  }
}
