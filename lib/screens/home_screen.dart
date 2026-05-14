import 'package:flutter/material.dart';
import 'dart:io';
import 'browser_screen.dart';
import 'settings_screen.dart';


class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  List<_StorageLocation> _locations = [];
  _StorageStats? _storageStats;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    await Future.wait([_loadLocations(), _loadStorageStats()]);
  }

  Future<void> _loadStorageStats() async {
    try {
      final result = await Process.run('df', ['-k', '/storage/emulated/0']);
      if (result.exitCode == 0) {
        final lines = (result.stdout as String).trim().split('\n');
        if (lines.length >= 2) {
          final parts = lines.last.trim().split(RegExp(r'\s+'));
          if (parts.length >= 4) {
            final total = int.tryParse(parts[1]) ?? 0;
            final used = int.tryParse(parts[2]) ?? 0;
            final free = int.tryParse(parts[3]) ?? 0;
            setState(() {
              _storageStats = _StorageStats(
                totalBytes: total * 1024,
                usedBytes: used * 1024,
                freeBytes: free * 1024,
              );
            });
          }
        }
      }
    } catch (_) {}
  }

  Future<void> _loadLocations() async {
    final locations = <_StorageLocation>[];

    final internal = Directory('/storage/emulated/0');
    if (await internal.exists()) {
      locations.add(_StorageLocation(
        label: 'Internal Storage',
        path: internal.path,
        icon: Icons.smartphone_outlined,
        color: const Color(0xFF7C6AF7),
      ));
    }

    final shortcuts = [
      _StorageLocation(label: 'Downloads', path: '/storage/emulated/0/Download', icon: Icons.download_outlined, color: const Color(0xFF4CAF50)),
      _StorageLocation(label: 'Documents', path: '/storage/emulated/0/Documents', icon: Icons.description_outlined, color: const Color(0xFF2196F3)),
      _StorageLocation(label: 'Pictures', path: '/storage/emulated/0/Pictures', icon: Icons.image_outlined, color: const Color(0xFFFF9800)),
      _StorageLocation(label: 'Music', path: '/storage/emulated/0/Music', icon: Icons.music_note_outlined, color: const Color(0xFFE91E63)),
      _StorageLocation(label: 'Videos', path: '/storage/emulated/0/Movies', icon: Icons.videocam_outlined, color: const Color(0xFF009688)),
      _StorageLocation(label: 'DCIM', path: '/storage/emulated/0/DCIM', icon: Icons.camera_alt_outlined, color: const Color(0xFFF7C948)),
    ];

    for (final s in shortcuts) {
      if (await Directory(s.path).exists()) locations.add(s);
    }

    setState(() => _locations = locations);
  }

  void _navigate(String path, String label) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => BrowserScreen(path: path, title: label)),
    );
  }

  void _openSettings() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => SettingsScreen(onSettingsChanged: () => setState(() {})),
      ),
    );
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('File Manager'),
        centerTitle: false,
        actions: [
          IconButton(icon: const Icon(Icons.search_outlined), onPressed: () {}),
          IconButton(icon: const Icon(Icons.settings_outlined), onPressed: _openSettings),
        ],
      ),
      body: _locations.isEmpty
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (_storageStats != null) ...[
              _StorageInfoCard(stats: _storageStats!),
              const SizedBox(height: 20),
            ],
            Text('Storage',
                style: Theme.of(context).textTheme.labelLarge?.copyWith(color: scheme.onSurfaceVariant)),
            const SizedBox(height: 8),
            if (_locations.isNotEmpty)
              _BigStorageCard(
                location: _locations.first,
                onTap: () => _navigate(_locations.first.path, _locations.first.label),
              ),
            const SizedBox(height: 20),
            Text('Quick Access',
                style: Theme.of(context).textTheme.labelLarge?.copyWith(color: scheme.onSurfaceVariant)),
            const SizedBox(height: 8),
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
              childAspectRatio: 2.8,
              children: _locations.skip(1).map((loc) {
                return _ShortcutTile(
                  location: loc,
                  onTap: () => _navigate(loc.path, loc.label),
                );
              }).toList(),
            ),
          ],
        ),
      ),
    );
  }
}

class _StorageInfoCard extends StatelessWidget {
  final _StorageStats stats;
  const _StorageInfoCard({required this.stats});

  String _fmt(int bytes) {
    if (bytes < 1024 * 1024 * 1024) return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB';
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final usedRatio = stats.totalBytes > 0 ? stats.usedBytes / stats.totalBytes : 0.0;
    final isWarning = usedRatio > 0.85;

    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      color: scheme.surfaceContainerHighest.withOpacity(0.5),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.storage_outlined, color: scheme.primary, size: 20),
                const SizedBox(width: 8),
                Text('Storage Info', style: Theme.of(context).textTheme.titleSmall),
                const Spacer(),
                Text('${_fmt(stats.usedBytes)} / ${_fmt(stats.totalBytes)}',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
              ],
            ),
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: usedRatio.clamp(0.0, 1.0),
                minHeight: 8,
                backgroundColor: scheme.surfaceContainerHighest,
                color: isWarning ? scheme.error : scheme.primary,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                _Dot(color: isWarning ? scheme.error : scheme.primary, label: 'Used ${_fmt(stats.usedBytes)}'),
                const SizedBox(width: 16),
                _Dot(color: scheme.outline, label: 'Free ${_fmt(stats.freeBytes)}', hollow: true),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Dot extends StatelessWidget {
  final Color color;
  final String label;
  final bool hollow;
  const _Dot({required this.color, required this.label, this.hollow = false});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 10, height: 10,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: hollow ? Colors.transparent : color,
            border: hollow ? Border.all(color: color) : null,
          ),
        ),
        const SizedBox(width: 6),
        Text(label, style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }
}

class _BigStorageCard extends StatelessWidget {
  final _StorageLocation location;
  final VoidCallback onTap;
  const _BigStorageCard({required this.location, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      color: location.color.withOpacity(0.12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: location.color.withOpacity(0.2), borderRadius: BorderRadius.circular(12)),
                child: Icon(location.icon, color: location.color, size: 28),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(location.label, style: Theme.of(context).textTheme.titleMedium),
                    Text(location.path,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                        overflow: TextOverflow.ellipsis),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_outlined),
            ],
          ),
        ),
      ),
    );
  }
}

class _ShortcutTile extends StatelessWidget {
  final _StorageLocation location;
  final VoidCallback onTap;
  const _ShortcutTile({required this.location, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      color: location.color.withOpacity(0.10),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            children: [
              Icon(location.icon, color: location.color, size: 22),
              const SizedBox(width: 10),
              Expanded(
                child: Text(location.label,
                    style: Theme.of(context).textTheme.bodyMedium,
                    overflow: TextOverflow.ellipsis),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StorageLocation {
  final String label, path;
  final IconData icon;
  final Color color;
  _StorageLocation({required this.label, required this.path, required this.icon, required this.color});
}

class _StorageStats {
  final int totalBytes, usedBytes, freeBytes;
  _StorageStats({required this.totalBytes, required this.usedBytes, required this.freeBytes});
}