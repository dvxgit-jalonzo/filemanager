import 'package:flutter/material.dart';
import 'dart:io';
import 'package:open_filex/open_filex.dart';
import 'package:share_plus/share_plus.dart';
import '../services/settings_service.dart';
import '../services/clipboard_service.dart';

class BrowserScreen extends StatefulWidget {
  final String path;
  final String title;

  const BrowserScreen({super.key, required this.path, required this.title});

  @override
  State<BrowserScreen> createState() => _BrowserScreenState();
}

class _BrowserScreenState extends State<BrowserScreen> {
  final _settings = SettingsService.instance;
  final _clipboard = ClipboardService.instance;

  late String _currentPath;
  List<FileSystemEntity> _entities = [];
  bool _loading = true;
  String? _error;
  late bool _showHidden;
  late SortBy _sortBy;

  final Set<String> _selected = {};
  bool get _isSelecting => _selected.isNotEmpty;

  @override
  void initState() {
    super.initState();
    _currentPath = widget.path;
    _showHidden = _settings.showHidden;
    _sortBy = _parseSortBy(_settings.sortBy);
    _loadDirectory(_currentPath);
  }

  SortBy _parseSortBy(String s) {
    switch (s) {
      case 'date': return SortBy.date;
      case 'size': return SortBy.size;
      default: return SortBy.name;
    }
  }

  Future<void> _loadDirectory(String path) async {
    setState(() { _loading = true; _error = null; });

    try {
      final list = await Directory(path).list().toList();

      list.sort((a, b) {
        final aIsDir = a is Directory;
        final bIsDir = b is Directory;
        if (aIsDir && !bIsDir) return -1;
        if (!aIsDir && bIsDir) return 1;
        switch (_sortBy) {
          case SortBy.name:
            return a.path.split('/').last.toLowerCase()
                .compareTo(b.path.split('/').last.toLowerCase());
          case SortBy.date:
            return b.statSync().modified.compareTo(a.statSync().modified);
          case SortBy.size:
            return b.statSync().size.compareTo(a.statSync().size);
        }
      });

      setState(() {
        _entities = _showHidden
            ? list
            : list.where((e) => !e.path.split('/').last.startsWith('.')).toList();
        _currentPath = path;
        _loading = false;
        _selected.clear();
      });
    } catch (e) {
      setState(() { _error = e.toString(); _loading = false; });
    }
  }

  List<_Crumb> get _breadcrumbs {
    final base = widget.path;
    final crumbs = <_Crumb>[];
    var p = _currentPath;
    while (p.length >= base.length) {
      crumbs.insert(0, _Crumb(
        label: p == base ? widget.title : p.split('/').last,
        path: p,
      ));
      if (p == base) break;
      p = p.substring(0, p.lastIndexOf('/'));
    }
    return crumbs;
  }

  void _onEntityTap(FileSystemEntity entity) {
    if (_isSelecting) { _toggleSelect(entity.path); return; }
    if (entity is Directory) {
      _loadDirectory(entity.path);
    } else {
      OpenFilex.open(entity.path);
    }
  }

  void _toggleSelect(String path) {
    setState(() {
      if (_selected.contains(path)) _selected.remove(path);
      else _selected.add(path);
    });
  }

  void _selectAll() {
    setState(() {
      if (_selected.length == _entities.length) {
        _selected.clear();
      } else {
        _selected.addAll(_entities.map((e) => e.path));
      }
    });
  }

  Future<bool> _onBackPressed() async {
    if (_isSelecting) { setState(() => _selected.clear()); return false; }
    if (_currentPath != widget.path) {
      final parent = _currentPath.substring(0, _currentPath.lastIndexOf('/'));
      _loadDirectory(parent);
      return false;
    }
    return true;
  }

  // ── Clipboard actions ──────────────────────────────────────────

  void _copySelected() {
    final entities = _selectedEntities;
    _clipboard.copy(entities);
    setState(() => _selected.clear());
    _showSnack('${entities.length} item(s) copied');
  }

  void _cutSelected() {
    final entities = _selectedEntities;
    _clipboard.cut(entities);
    setState(() => _selected.clear());
    _showSnack('${entities.length} item(s) cut');
  }

  Future<void> _paste() async {
    if (!_clipboard.hasItem) return;

    final action = _clipboard.item!.action;
    final count = _clipboard.item!.entities.length;

    // Confirm if cut (move)
    if (action == ClipboardAction.cut) {
      final confirm = await showDialog<bool>(
        context: context,
        builder: (_) => AlertDialog(
          title: const Text('Move files'),
          content: Text('Move $count item(s) to this folder?'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Move')),
          ],
        ),
      );
      if (confirm != true) return;
    }

    _showSnack(action == ClipboardAction.cut ? 'Moving...' : 'Copying...');

    final result = await _clipboard.paste(_currentPath);
    _loadDirectory(_currentPath);
    _showSnack(result.message);
  }

  List<FileSystemEntity> get _selectedEntities =>
      _entities.where((e) => _selected.contains(e.path)).toList();

  // ── File options ───────────────────────────────────────────────

  void _showFileOptions(FileSystemEntity entity) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (_) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // File name header
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Row(
                children: [
                  Icon(
                    entity is Directory ? Icons.folder_outlined : _fileIcon(entity.path.split('/').last),
                    color: entity is Directory ? const Color(0xFF7C6AF7) : Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(entity.path.split('/').last,
                        style: Theme.of(context).textTheme.titleSmall,
                        overflow: TextOverflow.ellipsis),
                  ),
                ],
              ),
            ),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.copy_outlined),
              title: const Text('Copy'),
              onTap: () { Navigator.pop(context); _clipboard.copy([entity]); _showSnack('Copied'); },
            ),
            ListTile(
              leading: const Icon(Icons.cut_outlined),
              title: const Text('Cut'),
              onTap: () { Navigator.pop(context); _clipboard.cut([entity]); _showSnack('Cut — navigate to destination and paste'); },
            ),
            if (entity is File) ListTile(
              leading: const Icon(Icons.share_outlined),
              title: const Text('Share'),
              onTap: () { Navigator.pop(context); Share.shareXFiles([XFile(entity.path)]); },
            ),
            ListTile(
              leading: const Icon(Icons.drive_file_rename_outline),
              title: const Text('Rename'),
              onTap: () { Navigator.pop(context); _showRenameDialog(entity); },
            ),
            ListTile(
              leading: const Icon(Icons.info_outline),
              title: const Text('Properties'),
              onTap: () { Navigator.pop(context); _showProperties(entity); },
            ),
            ListTile(
              leading: Icon(Icons.delete_outline, color: Theme.of(context).colorScheme.error),
              title: Text('Delete', style: TextStyle(color: Theme.of(context).colorScheme.error)),
              onTap: () { Navigator.pop(context); _confirmDelete([entity]); },
            ),
          ],
        ),
      ),
    );
  }

  void _showSortMenu() {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (_) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: const Text('Sort by Name'),
              leading: const Icon(Icons.sort_by_alpha_outlined),
              selected: _sortBy == SortBy.name,
              onTap: () { Navigator.pop(context); setState(() => _sortBy = SortBy.name); _loadDirectory(_currentPath); },
            ),
            ListTile(
              title: const Text('Sort by Date'),
              leading: const Icon(Icons.calendar_today_outlined),
              selected: _sortBy == SortBy.date,
              onTap: () { Navigator.pop(context); setState(() => _sortBy = SortBy.date); _loadDirectory(_currentPath); },
            ),
            ListTile(
              title: const Text('Sort by Size'),
              leading: const Icon(Icons.data_usage_outlined),
              selected: _sortBy == SortBy.size,
              onTap: () { Navigator.pop(context); setState(() => _sortBy = SortBy.size); _loadDirectory(_currentPath); },
            ),
            const Divider(),
            SwitchListTile(
              title: const Text('Show hidden files'),
              secondary: const Icon(Icons.visibility_outlined),
              value: _showHidden,
              onChanged: (v) {
                Navigator.pop(context);
                setState(() => _showHidden = v);
                _settings.setShowHidden(v);
                _loadDirectory(_currentPath);
              },
            ),
          ],
        ),
      ),
    );
  }

  void _showProperties(FileSystemEntity entity) {
    final stat = entity.statSync();
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(entity.path.split('/').last),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _PropRow('Type', entity is Directory ? 'Folder' : 'File'),
            _PropRow('Path', entity.path),
            _PropRow('Size', _formatSize(stat.size)),
            _PropRow('Modified', stat.modified.toString()),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close'))
        ],
      ),
    );
  }

  void _showRenameDialog(FileSystemEntity entity) {
    final ctrl = TextEditingController(text: entity.path.split('/').last);
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Rename'),
        content: TextField(
            controller: ctrl,
            decoration: const InputDecoration(labelText: 'New name'),
            autofocus: true),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(
            onPressed: () async {
              final newPath = '${entity.parent.path}/${ctrl.text.trim()}';
              try {
                await entity.rename(newPath);
                Navigator.pop(context);
                _loadDirectory(_currentPath);
              } catch (e) {
                Navigator.pop(context);
                _showSnack('Rename failed: $e');
              }
            },
            child: const Text('Rename'),
          ),
        ],
      ),
    );
  }

  void _confirmDelete(List<FileSystemEntity> entities) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Delete'),
        content: Text('Delete ${entities.length} item(s)? This cannot be undone.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(
                backgroundColor: Theme.of(context).colorScheme.error),
            onPressed: () async {
              Navigator.pop(context);
              for (final e in entities) {
                try {
                  if (e is Directory) await e.delete(recursive: true);
                  else await e.delete();
                } catch (_) {}
              }
              _loadDirectory(_currentPath);
            },
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }

  void _showCreateFolderDialog() {
    final ctrl = TextEditingController();
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('New Folder'),
        content: TextField(
            controller: ctrl,
            decoration: const InputDecoration(labelText: 'Folder name'),
            autofocus: true),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(
            onPressed: () async {
              final name = ctrl.text.trim();
              if (name.isEmpty) return;
              try {
                await Directory('$_currentPath/$name').create();
                Navigator.pop(context);
                _loadDirectory(_currentPath);
              } catch (e) {
                Navigator.pop(context);
                _showSnack('Failed: $e');
              }
            },
            child: const Text('Create'),
          ),
        ],
      ),
    );
  }

  void _showSnack(String msg) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));

  String _formatSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    if (bytes < 1024 * 1024 * 1024) return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }

  IconData _fileIcon(String name) {
    final ext = name.contains('.') ? name.split('.').last.toLowerCase() : '';
    switch (ext) {
      case 'jpg': case 'jpeg': case 'png': case 'gif': case 'webp': return Icons.image_outlined;
      case 'mp4': case 'mkv': case 'avi': case 'mov': return Icons.videocam_outlined;
      case 'mp3': case 'wav': case 'flac': case 'm4a': return Icons.music_note_outlined;
      case 'pdf': return Icons.picture_as_pdf_outlined;
      case 'zip': case 'rar': case '7z': case 'tar': case 'gz': return Icons.archive_outlined;
      case 'apk': return Icons.android_outlined;
      case 'txt': case 'md': return Icons.article_outlined;
      case 'doc': case 'docx': return Icons.description_outlined;
      case 'xls': case 'xlsx': return Icons.table_chart_outlined;
      default: return Icons.insert_drive_file_outlined;
    }
  }

  // ── Build ──────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final hasClipboard = _clipboard.hasItem;
    final isCut = hasClipboard && _clipboard.item!.action == ClipboardAction.cut;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final should = await _onBackPressed();
        if (should && context.mounted) Navigator.pop(context);
      },
      child: Scaffold(
        appBar: _isSelecting
            ? AppBar(
          leading: IconButton(
            icon: const Icon(Icons.close),
            onPressed: () => setState(() => _selected.clear()),
          ),
          title: Text('${_selected.length} selected'),
          actions: [
            IconButton(
              icon: const Icon(Icons.select_all_outlined),
              tooltip: 'Select all',
              onPressed: _selectAll,
            ),
            IconButton(
              icon: const Icon(Icons.copy_outlined),
              tooltip: 'Copy',
              onPressed: _copySelected,
            ),
            IconButton(
              icon: const Icon(Icons.cut_outlined),
              tooltip: 'Cut',
              onPressed: _cutSelected,
            ),
            IconButton(
              icon: Icon(Icons.delete_outline, color: scheme.error),
              tooltip: 'Delete',
              onPressed: () => _confirmDelete(_selectedEntities),
            ),
          ],
        )
            : AppBar(
          title: Text(widget.title),
          actions: [
            // Paste button — only visible when clipboard has something
            if (hasClipboard)
              TextButton.icon(
                icon: const Icon(Icons.content_paste_outlined),
                label: Text(isCut ? 'Move here' : 'Paste'),
                onPressed: _paste,
              ),
            IconButton(
              icon: const Icon(Icons.sort_outlined),
              onPressed: _showSortMenu,
            ),
          ],
        ),

        // Clipboard banner
        body: Column(
          children: [
            if (hasClipboard)
              MaterialBanner(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                content: Text(
                  '${_clipboard.item!.entities.length} item(s) ${isCut ? "cut" : "copied"} — navigate to destination and tap "${isCut ? "Move here" : "Paste"}"',
                  style: const TextStyle(fontSize: 13),
                ),
                actions: [
                  TextButton(
                    onPressed: () { _clipboard.clear(); setState(() {}); },
                    child: const Text('Clear'),
                  ),
                ],
              ),

            // Breadcrumb
            if (_breadcrumbs.length > 1)
              Container(
                height: 40,
                color: scheme.surfaceContainerHighest.withOpacity(0.4),
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  itemCount: _breadcrumbs.length,
                  separatorBuilder: (_, __) => const Icon(Icons.chevron_right, size: 16),
                  itemBuilder: (_, i) {
                    final crumb = _breadcrumbs[i];
                    final isLast = i == _breadcrumbs.length - 1;
                    return Center(
                      child: TextButton(
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        onPressed: isLast ? null : () => _loadDirectory(crumb.path),
                        child: Text(crumb.label,
                            style: TextStyle(
                              fontSize: 13,
                              color: isLast ? scheme.onSurface : scheme.primary,
                              fontWeight: isLast ? FontWeight.w500 : FontWeight.normal,
                            )),
                      ),
                    );
                  },
                ),
              ),

            // File list
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _error != null
                  ? Center(child: Text('Error: $_error'))
                  : _entities.isEmpty
                  ? const Center(child: Text('Empty folder'))
                  : ListView.builder(
                itemCount: _entities.length,
                itemBuilder: (_, i) {
                  final entity = _entities[i];
                  final name = entity.path.split('/').last;
                  final isDir = entity is Directory;
                  final isSelected = _selected.contains(entity.path);
                  final isCutItem = isCut &&
                      (_clipboard.item?.entities.any((e) => e.path == entity.path) ?? false);

                  return Opacity(
                    opacity: isCutItem ? 0.4 : 1.0,
                    child: ListTile(
                      selected: isSelected,
                      selectedTileColor: scheme.primaryContainer.withOpacity(0.4),
                      leading: isSelected
                          ? CircleAvatar(
                        backgroundColor: scheme.primary,
                        child: const Icon(Icons.check, color: Colors.white, size: 18),
                      )
                          : Icon(
                        isDir ? Icons.folder_outlined : _fileIcon(name),
                        color: isDir ? const Color(0xFF7C6AF7) : scheme.onSurfaceVariant,
                      ),
                      title: Text(name, overflow: TextOverflow.ellipsis),
                      subtitle: isDir
                          ? null
                          : Text(_formatSize(entity.statSync().size),
                          style: const TextStyle(fontSize: 12)),
                      onTap: () => _onEntityTap(entity),
                      onLongPress: () => _toggleSelect(entity.path),
                      trailing: _isSelecting
                          ? null
                          : IconButton(
                        icon: const Icon(Icons.more_vert, size: 20),
                        onPressed: () => _showFileOptions(entity),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),

        floatingActionButton: FloatingActionButton(
          onPressed: _showCreateFolderDialog,
          child: const Icon(Icons.create_new_folder_outlined),
        ),
      ),
    );
  }
}

class _Crumb {
  final String label, path;
  _Crumb({required this.label, required this.path});
}

class _PropRow extends StatelessWidget {
  final String label, value;
  const _PropRow(this.label, this.value);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 70, child: Text(label, style: const TextStyle(fontWeight: FontWeight.w500))),
          Expanded(child: Text(value, style: const TextStyle(fontSize: 13))),
        ],
      ),
    );
  }
}

enum SortBy { name, date, size }