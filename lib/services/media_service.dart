import 'dart:async';

import 'package:flutter/foundation.dart' show ValueNotifier;
import 'package:flutter/services.dart';

import '../models/file_kind.dart';
import '../models/media_item.dart';

/// A pending thumbnail: [future] gives the JPEG path; [cancel] drops the
/// request if it has not started (the tile scrolled away).
class ThumbRequest {
  ThumbRequest(this.future, this.cancel, {this.done = false, this.ready});
  final Future<String?> future;
  final void Function() cancel;

  /// Already made: [ready] can be drawn in this very frame (null: there is
  /// no thumbnail), with no blank frame while a future resolves.
  final bool done;
  final String? ready;
}

class _ThumbJob {
  _ThumbJob(this.key, this.args);
  final String key;
  final Map<String, Object> args;
  final completer = Completer<String?>();
  int listeners = 1;
}

class CleanerScan {
  const CleanerScan({required this.screenshots, required this.oldDownloads, required this.duplicates});

  /// Screenshots older than 30 days.
  final List<MediaItem> screenshots;

  /// Files in Download older than 90 days.
  final List<MediaItem> oldDownloads;

  /// Copies of the same file, each group oldest first.
  final List<List<MediaItem>> duplicates;
}

class StorageStats {
  const StorageStats({required this.total, required this.free});
  final int total;
  final int free;
  int get used => total - free;
  double get usedRatio => total == 0 ? 0 : used / total;
}

/// What kind of phone we run on, to go easier on weak ones.
class DeviceInfo {
  const DeviceInfo({required this.sdk, required this.lowRam, this.pip = false});
  final int sdk;
  final bool lowRam;

  /// The phone supports picture-in-picture.
  final bool pip;

  /// "All files access" exists from Android 11 (API 30).
  bool get hasAllFilesAccess => sdk >= 30;
}

/// A storage volume: internal storage, an SD card or a USB drive.
class StorageVolume {
  const StorageVolume({
    required this.path,
    required this.label,
    required this.removable,
    required this.total,
    required this.free,
  });

  final String path;
  final String label;
  final bool removable;
  final int total;
  final int free;
  int get used => total - free;
  double get usedRatio => total == 0 ? 0 : used / total;
  bool get isPrimary => path == MediaService.root;
}

class CategoryInfo {
  const CategoryInfo({required this.count, required this.bytes});
  final int count;
  final int bytes;
}

/// Talks to the native side (MainActivity.kt): MediaStore queries,
/// thumbnails and storage stats.
class MediaService {
  MediaService._();
  static final instance = MediaService._();

  static const _channel = MethodChannel('net.alonzosystem.filemanager/media');

  static const root = '/storage/emulated/0';

  /// Set by [loadDeviceInfo] before the app starts.
  DeviceInfo device = const DeviceInfo(sdk: 30, lowRam: false);

  /// True while the app is a picture-in-picture window.
  final inPip = ValueNotifier<bool>(false);

  /// Ticks when an SD card or USB drive is put in or taken out.
  final volumesChanged = ValueNotifier<int>(0);

  /// Listen to events from the native side. Call once at start.
  void listen() {
    _channel.setMethodCallHandler((call) async {
      switch (call.method) {
        case 'pipChanged':
          inPip.value = call.arguments == true;
        case 'volumesChanged':
          await loadVolumes();
          volumesChanged.value++;
      }
    });
  }

  /// Picture-in-picture: enter now, or on leaving the app while a video plays.
  Future<bool> enterPip() async {
    try {
      return await _channel.invokeMethod<bool>('enterPip') ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<void> setAutoPip(bool enabled, {int width = 16, int height = 9}) async {
    try {
      await _channel.invokeMethod('setAutoPip', {'enabled': enabled, 'width': width, 'height': height});
    } catch (_) {}
  }

  // ── Cleaner ──

  Future<List<MediaItem>> largeFiles({int minBytes = 50 << 20}) =>
      _list('largeFiles', {'minBytes': minBytes, 'limit': 300});

  /// App name and version per APK path.
  Future<Map<String, (String?, String?)>> apkInfo(List<String> paths) async {
    try {
      final raw = await _channel.invokeListMethod<Map<dynamic, dynamic>>('apkInfo', {'paths': paths}) ?? [];
      return {for (final m in raw) m['path'] as String: (m['label'] as String?, m['version'] as String?)};
    } catch (_) {
      return {};
    }
  }

  Future<int> thumbCacheSize() async {
    try {
      return (await _channel.invokeMethod<num>('thumbCacheSize'))?.toInt() ?? 0;
    } catch (_) {
      return 0;
    }
  }

  Future<void> clearThumbCache() async {
    _thumbs.clear();
    _done.clear();
    try {
      await _channel.invokeMethod('clearThumbCache');
    } catch (_) {}
  }

  /// Other storage (SD cards, USB drives), refreshed by [loadVolumes].
  List<StorageVolume> volumes = const [];

  Future<List<StorageVolume>> loadVolumes() async {
    try {
      final raw = await _channel.invokeListMethod<Map<dynamic, dynamic>>('storageVolumes') ?? [];
      volumes = [
        for (final m in raw)
          if (m['path'] != root)
            StorageVolume(
              path: m['path'] as String,
              label: m['label'] as String? ?? 'External storage',
              removable: m['removable'] == true,
              total: (m['total'] as num?)?.toInt() ?? 0,
              free: (m['free'] as num?)?.toInt() ?? 0,
            ),
      ];
    } catch (_) {
      volumes = const [];
    }
    return volumes;
  }

  /// The storage root that holds [path].
  String volumeRootOf(String path) {
    for (final v in volumes) {
      if (path == v.path || path.startsWith('${v.path}/')) return v.path;
    }
    return root;
  }

  String volumeLabelOf(String root) {
    if (root == MediaService.root) return 'Internal storage';
    for (final v in volumes) {
      if (v.path == root) return v.label;
    }
    return 'Storage';
  }

  Future<void> loadDeviceInfo() async {
    try {
      final m = await _channel.invokeMapMethod<String, dynamic>('deviceInfo');
      if (m != null) {
        device = DeviceInfo(sdk: (m['sdk'] as num).toInt(), lowRam: m['lowRam'] == true, pip: m['pip'] == true);
      }
    } catch (_) {
      // keep the defaults
    }
  }

  /// Thumbnail paths already made in this run, keyed by "path|kind|size".
  final Map<String, Future<String?>> _thumbs = {};

  /// Thumbnails already made, readable without waiting.
  final Map<String, String?> _done = {};

  /// True while the fast scroller is dragged; thumbnails wait for it.
  final fastScrolling = ValueNotifier<bool>(false);

  Future<StorageStats?> storageStats() async {
    try {
      final m = await _channel.invokeMapMethod<String, dynamic>('storageStats');
      if (m == null) return null;
      return StorageStats(total: (m['total'] as num).toInt(), free: (m['free'] as num).toInt());
    } on PlatformException {
      return null;
    }
  }

  Future<List<MediaItem>> query(Category category, {int limit = 0}) =>
      _list('queryMedia', {'category': category.key, 'limit': limit});

  /// Newest photos and videos together.
  Future<List<MediaItem>> recentVisual({int limit = 24}) =>
      _list('queryMedia', {'category': 'visual', 'limit': limit});

  Future<List<MediaItem>> search(String text) => _list('search', {'query': text});

  Future<Map<Category, CategoryInfo>> summary() async {
    final raw = await _channel.invokeMapMethod<String, dynamic>('categorySummary') ?? {};
    return {
      for (final c in Category.values)
        if (raw[c.key] case final Map m)
          c: CategoryInfo(count: (m['count'] as num).toInt(), bytes: (m['bytes'] as num).toInt()),
    };
  }

  /// Opens this app's page in the Play Store (to rate it).
  Future<bool> openStorePage() async {
    try {
      return await _channel.invokeMethod<bool>('openStorePage') ?? false;
    } on PlatformException {
      return false;
    }
  }

  /// Opens Android's "Set as" menu for a picture: wallpaper (home, lock
  /// screen or both), contact photo, and whatever else the phone offers.
  Future<bool> setAs(String path) async {
    try {
      return await _channel.invokeMethod<bool>('setAs', {'path': path}) ?? false;
    } on PlatformException {
      return false;
    }
  }

  /// Clean up's groups, found on a background thread in native code.
  Future<CleanerScan> cleanerScan() async {
    final raw = await _channel.invokeMapMethod<String, dynamic>('cleanerScan') ?? {};
    List<MediaItem> items(Object? l) => [for (final m in (l as List? ?? const [])) MediaItem.fromMap(m as Map)];
    return CleanerScan(
      screenshots: items(raw['screenshots']),
      oldDownloads: items(raw['oldDownloads']),
      duplicates: [for (final g in (raw['duplicates'] as List? ?? const [])) items(g)],
    );
  }

  Future<List<MediaItem>> _list(String method, Map<String, Object?> args) async {
    final raw = await _channel.invokeListMethod<Map<dynamic, dynamic>>(method, args) ?? [];
    return raw.map(MediaItem.fromMap).toList();
  }

  // Thumbnails wait in a queue, newest request first: when the user flings
  // through a grid, the tiles now on screen are made before the ones that
  // already scrolled away (and those are cancelled).
  final List<_ThumbJob> _queue = [];
  final Map<String, _ThumbJob> _waiting = {};
  int _running = 0;
  int get _maxRunning => device.lowRam ? 2 : 4;

  /// A cached JPEG for a photo, a video frame or a song's cover art, or null
  /// if there is none.
  Future<String?> thumbnail(String path, FileKind kind, {int size = 320}) =>
      requestThumbnail(path, kind, size: size).future;

  ThumbRequest requestThumbnail(String path, FileKind kind, {int size = 320}) {
    final k = switch (kind) {
      FileKind.audio => 'audio',
      FileKind.image => 'image',
      _ => 'video',
    };
    final key = '$path|$k|$size';
    if (_done.containsKey(key)) {
      final made = _done[key];
      return ThumbRequest(Future.value(made), () {}, done: true, ready: made);
    }
    final ready = _thumbs[key];
    if (ready != null) return ThumbRequest(ready, () {});

    // Dragging the fast scroller flies past thousands of tiles: make only
    // the ones still on screen once the finger lets go.
    if (fastScrolling.value) {
      final result = Completer<String?>();
      ThumbRequest? inner;
      void go() {
        if (fastScrolling.value) return;
        fastScrolling.removeListener(go);
        inner = requestThumbnail(path, kind, size: size);
        result.complete(inner!.future);
      }

      fastScrolling.addListener(go);
      return ThumbRequest(result.future, () {
        fastScrolling.removeListener(go);
        inner?.cancel();
      });
    }

    var job = _waiting[key];
    if (job != null) {
      job.listeners++;
      _queue
        ..remove(job)
        ..add(job); // asked again: move to the front
    } else {
      job = _ThumbJob(key, {'path': path, 'kind': k, 'size': size});
      _waiting[key] = job;
      _queue.add(job);
    }
    _pump();
    final j = job;
    return ThumbRequest(j.completer.future, () => _cancel(j));
  }

  void _cancel(_ThumbJob job) {
    if (_waiting[job.key] != job) return; // already running or done
    if (--job.listeners > 0) return;
    _queue.remove(job);
    _waiting.remove(job.key);
    job.completer.complete(null);
  }

  void _pump() {
    while (_running < _maxRunning && _queue.isNotEmpty) {
      final job = _queue.removeLast();
      _waiting.remove(job.key);
      _running++;
      final future = _invokeThumbnail(job.args);
      _thumbs[job.key] = future;
      future.then((made) {
        if (identical(_thumbs[job.key], future)) _done[job.key] = made;
        job.completer.complete(made);
      }).whenComplete(() {
        _running--;
        _pump();
      });
    }
  }

  Future<String?> _invokeThumbnail(Map<String, Object> args) async {
    try {
      return await _channel.invokeMethod<String>('thumbnail', args);
    } on PlatformException {
      return null;
    }
  }

  /// Tell MediaStore about changed paths so the categories stay right.
  Future<void> scan(Iterable<String> paths) async {
    if (paths.isEmpty) return;
    for (final p in paths) {
      _thumbs.removeWhere((key, _) => key.startsWith('$p|') || key.startsWith('$p/'));
      _done.removeWhere((key, _) => key.startsWith('$p|') || key.startsWith('$p/'));
    }
    try {
      await _channel.invokeMethod('scanFiles', {'paths': paths.toList()});
    } on PlatformException {
      // Best effort only.
    }
  }
}
