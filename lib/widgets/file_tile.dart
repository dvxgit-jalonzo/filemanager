import 'package:material_ui/material_ui.dart';

import '../models/file_kind.dart';
import '../models/media_item.dart';
import '../utils/format.dart';
import 'thumbnail.dart';

/// A row for one file: preview, name, size and date, and a "⋮" button.
class FileTile extends StatelessWidget {
  const FileTile({
    super.key,
    required this.item,
    required this.onTap,
    this.onLongPress,
    this.onMore,
    this.selected = false,
    this.selecting = false,
    this.dimmed = false,
    this.subtitle,
  });

  final MediaItem item;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final VoidCallback? onMore;
  final bool selected;
  final bool selecting;
  final bool dimmed;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDir = item.kind == FileKind.folder;
    final info = subtitle ??
        [
          if (!isDir) formatBytes(item.size),
          if (item.kind == FileKind.audio && item.duration != null) formatDuration(item.duration!),
          shortDate(item.modified),
        ].join('  ·  ');

    return Opacity(
      opacity: dimmed ? 0.45 : 1,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
        child: ListTile(
          selected: selected,
          selectedTileColor: scheme.primary.withValues(alpha: 0.12),
          contentPadding: const EdgeInsets.only(left: 12, right: 4),
          leading: SizedBox(width: 48, height: 48, child: _leading(scheme, isDir)),
          title: Text(item.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w500)),
          subtitle: Text(info, maxLines: 1, style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
          trailing: selecting || onMore == null
              ? null
              : IconButton(icon: const Icon(Icons.more_vert_rounded), onPressed: onMore),
          onTap: onTap,
          onLongPress: onLongPress,
        ),
      ),
    );
  }

  Widget _thumb(bool isDir) => isDir
      ? const KindIcon(FileKind.folder, size: 48, key: ValueKey('dir'))
      : FileThumb(key: ValueKey(item.path), path: item.path, kind: item.kind, radius: 14, showVideoBadge: false);

  /// Normal lists: a check mark takes the thumbnail's place when selected.
  Widget _leading(ColorScheme scheme, bool isDir) => AnimatedSwitcher(
        duration: const Duration(milliseconds: 150),
        child: selected
            ? Container(
                key: const ValueKey('check'),
                decoration: BoxDecoration(color: scheme.primary, borderRadius: BorderRadius.circular(14)),
                child: Icon(Icons.check_rounded, color: scheme.onPrimary),
              )
            : _thumb(isDir),
      );
}
