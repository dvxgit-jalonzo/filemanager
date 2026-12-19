import 'package:material_ui/material_ui.dart';

import '../models/file_kind.dart';
import '../models/media_item.dart';
import '../services/audio_controller.dart';
import '../services/file_ops.dart';
import '../widgets/common.dart';
import 'player_screen.dart';
import 'viewer_screen.dart';

/// Opens a file the best way: photos and videos in the built-in viewer
/// (swipe through [siblings]), music in the built-in player, everything
/// else in another app.
/// With [previewOnly], photos and videos open without Delete or More.
Future<void> openFile(BuildContext context, MediaItem item,
    {List<MediaItem> siblings = const [], bool previewOnly = false}) async {
  switch (item.kind) {
    case FileKind.image || FileKind.video:
      final visual = siblings.where((m) => m.kind.isVisual).toList();
      if (!visual.contains(item)) visual.insert(0, item);
      await Navigator.of(context).push(ViewerScreen.route(visual, visual.indexOf(item), previewOnly: previewOnly));
    case FileKind.audio:
      final songs = siblings.where((m) => m.kind == FileKind.audio).toList();
      if (!songs.contains(item)) songs.insert(0, item);
      await AudioController.instance.playQueue(songs, songs.indexOf(item));
      if (context.mounted) await Navigator.of(context).push(PlayerScreen.route());
    case FileKind.archive when FileOps.canExtract(item.path):
      final choice = await showModalBottomSheet<String>(
        context: context,
        builder: (sheet) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.unarchive_rounded),
                title: const Text('Extract here'),
                subtitle: Text(item.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                onTap: () => Navigator.pop(sheet, 'extract'),
              ),
              ListTile(
                leading: const Icon(Icons.open_in_new_rounded),
                title: const Text('Open with another app'),
                onTap: () => Navigator.pop(sheet, 'open'),
              ),
            ],
          ),
        ),
      );
      if (!context.mounted || choice == null) return;
      if (choice == 'extract') return extractArchive(context, item.path);
      final error = await FileOps.openExternal(item.path);
      if (error != null && context.mounted) showSnack(context, 'No app can open this file');
    default:
      final error = await FileOps.openExternal(item.path);
      if (error != null && context.mounted) showSnack(context, 'No app can open this file');
  }
}
