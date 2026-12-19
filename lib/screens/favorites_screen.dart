import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../widgets/fast_scroller.dart';
import '../models/file_kind.dart';
import '../models/media_item.dart';
import '../services/settings_service.dart';
import '../widgets/common.dart';
import '../widgets/file_tile.dart';
import 'browser_screen.dart';
import 'open_file.dart';

/// Starred files and folders.
class FavoritesScreen extends StatelessWidget {
  const FavoritesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = SettingsService.instance;
    return Scaffold(
      appBar: AppBar(title: const Text('Favorites')),
      body: ListenableBuilder(
        listenable: settings,
        builder: (context, _) {
          final items = <MediaItem>[];
          for (final path in settings.favorites) {
            final stat = FileStat.statSync(path);
            if (stat.type == FileSystemEntityType.notFound) continue;
            final isDir = stat.type == FileSystemEntityType.directory;
            items.add(
              MediaItem(path: path, size: stat.size, modified: stat.modified, kind: isDir ? FileKind.folder : null),
            );
          }
          if (items.isEmpty) {
            return const EmptyState(
              icon: Icons.star_outline_rounded,
              title: 'No favorites yet',
              subtitle: 'Tap ⋮ on any file or folder and choose "Add to favorites".',
            );
          }
          final files = items.where((m) => !m.isFolder).toList();
          return FastScroller(
            child: ListView.builder(
              padding: const EdgeInsets.symmetric(vertical: 8),
              itemCount: items.length,
              itemBuilder: (context, i) {
                final m = items[i];
                return FileTile(
                  item: m,
                  subtitle: m.parentPath.split('/').last,
                  onTap: () => m.isFolder
                      ? Navigator.of(context).push(MaterialPageRoute(builder: (_) => BrowserScreen(path: m.path)))
                      : openFile(context, m, siblings: files),
                  onMore: () => showFileActions(context, m.path),
                );
              },
            ),
          );
        },
      ),
    );
  }
}
