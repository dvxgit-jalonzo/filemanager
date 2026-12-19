import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../models/file_kind.dart';
import '../services/clipboard_service.dart';
import '../services/file_ops.dart';
import '../services/media_service.dart';
import '../services/settings_service.dart';
import '../services/trash_service.dart';
import '../utils/format.dart';
import 'thumbnail.dart';
import 'toast.dart';

export 'toast.dart' show ToastKind;

/// A short message in a pop-up at the top (see [Toast]).
void showSnack(BuildContext context, String message, {ToastKind kind = ToastKind.info}) =>
    Toast.show(context, message, kind: kind);

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key, this.trailing, this.padding = const EdgeInsets.fromLTRB(20, 24, 12, 10)});

  final String text;
  final Widget? trailing;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding,
      child: Row(
        children: [
          Expanded(
            child: Text(text, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.icon, required this.title, this.subtitle, this.action});

  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(40),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 96,
              height: 96,
              decoration: BoxDecoration(
                color: scheme.primary.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 44, color: scheme.primary),
            ),
            const SizedBox(height: 20),
            Text(title, style: Theme.of(context).textTheme.titleMedium, textAlign: TextAlign.center),
            if (subtitle != null) ...[
              const SizedBox(height: 6),
              Text(
                subtitle!,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
                textAlign: TextAlign.center,
              ),
            ],
            if (action != null) ...[const SizedBox(height: 20), action!],
          ],
        ),
      ),
    );
  }
}

Future<bool> confirmDelete(BuildContext context, int count, {String? name}) async {
  final what = count == 1 && name != null ? '"$name"' : '$count item${count == 1 ? '' : 's'}';
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) {
      final scheme = Theme.of(context).colorScheme;
      return AlertDialog(
        icon: Icon(Icons.delete_forever_rounded, color: scheme.error, size: 32),
        title: const Text('Delete permanently?'),
        content: Text('$what will be deleted. This cannot be undone.', textAlign: TextAlign.center),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: scheme.error, foregroundColor: scheme.onError),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      );
    },
  );
  return ok ?? false;
}

/// Deletes [paths]: to the Trash with an Undo button, or (Trash off, or
/// already in the Trash) for good after a confirmation. Returns true if
/// anything was removed.
/// Puts trashed files back, with progress when there are many.
Future<void> _undo(BuildContext context, List<TrashEntry> entries) async {
  if (!context.mounted) return FileOps.restore(entries);
  await runWithProgress(context, 'Restoring…', (p) => FileOps.restore(entries, onProgress: p),
      delay: const Duration(milliseconds: 300));
}

Future<bool> removeWithUndo(BuildContext context, List<String> paths, {String? name}) async {
  if (paths.isEmpty) return false;
  final permanent = !SettingsService.instance.useTrash || paths.every(TrashService.isInTrash);
  if (permanent && !await confirmDelete(context, paths.length, name: name)) return false;
  if (!context.mounted) return false;

  // Taken before the await: the screen may close (e.g. the viewer's last photo).
  final navigator = Navigator.of(context, rootNavigator: true);
  final overlay = navigator.overlay!;
  final navigatorContext = navigator.context;
  final toTrash = !permanent;
  final result = await runWithProgress(
        context,
        toTrash ? 'Moving to Trash…' : 'Deleting…',
        (progress) => FileOps.remove(paths, onProgress: progress),
        delay: const Duration(milliseconds: 300),
      ) ??
      const RemoveResult(failed: 0, count: 0);
  final what = result.count == 1 && name != null ? '"$name"' : '${result.count} item${result.count == 1 ? '' : 's'}';

  if (result.count == 0) {
    Toast.showOn(overlay, 'Could not delete', kind: ToastKind.error);
  } else if (result.toTrash) {
    Toast.showOn(
      overlay,
      'Moved $what to Trash${result.failed > 0 ? ' · ${result.failed} failed' : ''}',
      kind: ToastKind.trash,
      actionLabel: 'Undo',
      onAction: () => _undo(navigatorContext, result.trashed),
    );
  } else {
    Toast.showOn(
      overlay,
      'Deleted $what${result.failed > 0 ? ' · ${result.failed} failed' : ''}',
      kind: ToastKind.success,
    );
  }
  return result.count > 0;
}

/// Shows a blocking "working…" dialog while [task] runs.
/// Runs [task] behind a dialog that cannot be dismissed. When the task
/// reports progress, the dialog shows "34 of 120" and a bar; until then it
/// spins. With [delay], quick tasks finish without the dialog flashing.
Future<T?> runWithProgress<T>(
  BuildContext context,
  String label,
  Future<T> Function(Progress progress) task, {
  Duration delay = Duration.zero,
}) async {
  final navigator = Navigator.of(context, rootNavigator: true);
  final progress = ValueNotifier<(int, int)?>(null);
  var finished = false;
  var shown = false;

  void show() {
    if (finished || !navigator.mounted) return;
    shown = true;
    showDialog<void>(
      context: navigator.context,
      barrierDismissible: false,
      builder: (dialog) => PopScope(
        canPop: false,
        child: AlertDialog(
          content: ValueListenableBuilder(
            valueListenable: progress,
            builder: (_, p, _) {
              final scheme = Theme.of(dialog).colorScheme;
              if (p == null || p.$2 <= 1) {
                return Row(
                  children: [
                    const SizedBox(width: 28, height: 28, child: CircularProgressIndicator(strokeWidth: 3)),
                    const SizedBox(width: 20),
                    Expanded(child: Text(label)),
                  ],
                );
              }
              final (done, total) = p;
              final finishing = done >= total;
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(finishing ? 'Finishing up…' : label,
                            style: const TextStyle(fontWeight: FontWeight.w600)),
                      ),
                      Text('${done.clamp(0, total)} of $total',
                          style: TextStyle(color: scheme.onSurfaceVariant, fontFeatures: const [FontFeature.tabularFigures()])),
                    ],
                  ),
                  const SizedBox(height: 14),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(end: finishing ? 1 : done / total),
                      duration: const Duration(milliseconds: 180),
                      builder: (_, v, _) => LinearProgressIndicator(value: finishing ? null : v, minHeight: 8),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    finishing ? 'Updating the media library' : '${(done * 100 / total).round()}%',
                    style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  final timer = delay == Duration.zero ? null : Timer(delay, show);
  if (timer == null) show();
  try {
    return await task((done, total) => progress.value = (done, total));
  } finally {
    finished = true;
    timer?.cancel();
    if (shown && navigator.mounted) navigator.pop();
  }
}

Future<void> extractArchive(BuildContext context, String path) async {
  try {
    final folder = await runWithProgress(context, 'Extracting…', (_) => FileOps.extract(path));
    if (context.mounted && folder != null) showSnack(context, 'Extracted to "${FileOps.nameOf(folder)}"');
  } catch (e) {
    if (context.mounted) showSnack(context, "Couldn't extract: it may be damaged or password-protected");
  }
}

Future<void> compressToZip(BuildContext context, List<String> paths) async {
  if (paths.isEmpty) return;
  final dest = paths.first.substring(0, paths.first.lastIndexOf('/'));
  try {
    final zip = await runWithProgress(context, 'Compressing…', (_) => FileOps.compress(paths, dest));
    if (context.mounted && zip != null) showSnack(context, 'Created "${FileOps.nameOf(zip)}"');
  } catch (e) {
    if (context.mounted) showSnack(context, "Couldn't create the zip");
  }
}

/// Asks for a file or folder name. With [selectBase], the extension is
/// left unselected so typing replaces only the name.
Future<String?> askName(
  BuildContext context, {
  required String title,
  required String action,
  String initial = '',
  bool selectBase = false,
}) {
  final ctrl = TextEditingController(text: initial);
  final dot = initial.lastIndexOf('.');
  ctrl.selection = TextSelection(baseOffset: 0, extentOffset: selectBase && dot > 0 ? dot : initial.length);

  return showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: ctrl,
        autofocus: true,
        textInputAction: TextInputAction.done,
        decoration: const InputDecoration(hintText: 'Name'),
        onSubmitted: (v) => Navigator.pop(context, v),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(context, ctrl.text), child: Text(action)),
      ],
    ),
  ).whenComplete(ctrl.dispose);
}

Future<void> showDetails(BuildContext context, String path) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    builder: (_) => _DetailsSheet(path: path),
  );
}

class _DetailsSheet extends StatelessWidget {
  const _DetailsSheet({required this.path});
  final String path;

  @override
  Widget build(BuildContext context) {
    final isDir = FileSystemEntity.isDirectorySync(path);
    final kind = isDir ? FileKind.folder : FileKind.fromPath(path);
    final stat = FileStat.statSync(path);
    final name = FileOps.nameOf(path);

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                SizedBox(
                  width: 64,
                  height: 64,
                  child: isDir ? const KindIcon(FileKind.folder, size: 64) : FileThumb(path: path, kind: kind, showVideoBadge: false),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(name, style: Theme.of(context).textTheme.titleMedium, maxLines: 2, overflow: TextOverflow.ellipsis),
                      const SizedBox(height: 4),
                      Text(kind.label, style: TextStyle(color: kind.color, fontWeight: FontWeight.w600)),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            if (isDir)
              FutureBuilder(
                future: FileOps.folderSize(path),
                builder: (context, snap) => _Row(
                  'Size',
                  snap.data == null ? 'Counting…' : '${formatBytes(snap.data!.$1)} · ${snap.data!.$2} files',
                ),
              )
            else
              _Row('Size', '${formatBytes(stat.size)}  (${NumberFormatter.digits(stat.size)} bytes)'),
            _Row('Modified', fullDate(stat.modified)),
            _Row('Location', path.substring(0, path.lastIndexOf('/'))),
          ],
        ),
      ),
    );
  }
}

/// Groups digits with commas without pulling in a locale.
class NumberFormatter {
  static String digits(int n) =>
      n.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');
}

class _Row extends StatelessWidget {
  const _Row(this.label, this.value);
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 90, child: Text(label, style: TextStyle(color: scheme.onSurfaceVariant))),
          Expanded(child: SelectableText(value, style: const TextStyle(fontWeight: FontWeight.w500))),
        ],
      ),
    );
  }
}

/// The "⋮" sheet for one file or folder. Does the action itself and calls
/// [onRenamed] with the new path after a rename.
Future<void> showFileActions(
  BuildContext context,
  String path, {
  ValueChanged<String>? onRenamed,
  VoidCallback? onDeleted,
}) {
  final isDir = FileSystemEntity.isDirectorySync(path);
  final kind = isDir ? FileKind.folder : FileKind.fromPath(path);
  final name = FileOps.nameOf(path);

  return showModalBottomSheet(
    context: context,
    builder: (sheet) {
      final scheme = Theme.of(sheet).colorScheme;
      void close() => Navigator.pop(sheet);

      Widget tile(IconData icon, String label, VoidCallback onTap, {Color? color}) => ListTile(
            leading: Icon(icon, color: color),
            title: Text(label, style: color == null ? null : TextStyle(color: color)),
            onTap: () {
              close();
              onTap();
            },
          );

      return SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Row(
                  children: [
                    SizedBox(
                      width: 44,
                      height: 44,
                      child: isDir ? const KindIcon(FileKind.folder) : FileThumb(path: path, kind: kind, radius: 12, showVideoBadge: false),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Text(name, style: Theme.of(sheet).textTheme.titleSmall, maxLines: 2, overflow: TextOverflow.ellipsis),
                    ),
                  ],
                ),
              ),
              const Divider(indent: 20, endIndent: 20),
              if (!isDir)
                tile(Icons.open_in_new_rounded, 'Open with…', () async {
                  final err = await FileOps.openExternal(path);
                  if (err != null && context.mounted) showSnack(context, err);
                }),
              tile(Icons.share_rounded, 'Share', () async {
                final err = await FileOps.share([path]);
                if (err != null && context.mounted) showSnack(context, err, kind: ToastKind.error);
              }),
              if (kind == FileKind.image)
                tile(Icons.wallpaper_rounded, 'Set as wallpaper…', () async {
                  final ok = await MediaService.instance.setAs(path);
                  if (!ok && context.mounted) {
                    showSnack(context, 'No app can set this picture', kind: ToastKind.error);
                  }
                }),
              if (SettingsService.instance.isFavorite(path))
                tile(Icons.star_rounded, 'Remove from favorites', () => SettingsService.instance.toggleFavorite(path))
              else
                tile(Icons.star_outline_rounded, 'Add to favorites', () => SettingsService.instance.toggleFavorite(path)),
              if (!isDir && FileOps.canExtract(path))
                tile(Icons.unarchive_rounded, 'Extract here', () => extractArchive(context, path)),
              tile(Icons.folder_zip_rounded, 'Compress to ZIP', () => compressToZip(context, [path])),
              tile(Icons.copy_rounded, 'Copy', () {
                ClipboardService.instance.copy([path]);
                showSnack(context, 'Copied. Open a folder and tap Paste.');
              }),
              tile(Icons.drive_file_move_rounded, 'Move', () {
                ClipboardService.instance.cut([path]);
                showSnack(context, 'Open the destination folder and tap Move here.');
              }),
              tile(Icons.edit_rounded, 'Rename', () async {
                final newName = await askName(context, title: 'Rename', action: 'Rename', initial: name, selectBase: !isDir);
                if (newName == null || newName.trim() == name) return;
                try {
                  final newPath = await FileOps.rename(path, newName);
                  onRenamed?.call(newPath);
                } catch (e) {
                  if (context.mounted) showSnack(context, e is FormatException ? e.message : 'Rename failed: $e');
                }
              }),
              tile(Icons.info_outline_rounded, 'Details', () => showDetails(context, path)),
              tile(Icons.delete_outline_rounded, 'Delete', () async {
                if (await removeWithUndo(context, [path], name: name)) onDeleted?.call();
              }, color: scheme.error),
            ],
          ),
        ),
      );
    },
  );
}
