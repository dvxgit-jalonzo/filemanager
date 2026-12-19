import 'dart:io';

import 'file_kind.dart';

/// One file, as listed by MediaStore or read from a folder.
class MediaItem {
  MediaItem({
    required this.path,
    required this.size,
    required this.modified,
    this.mime,
    this.duration,
    this.width,
    this.height,
    this.childCount,
    FileKind? kind,
  }) : kind = kind ?? FileKind.fromPath(path);

  final String path;
  final int size;
  final DateTime modified;
  final String? mime;
  final Duration? duration;
  final int? width;
  final int? height;

  /// For a folder: how many entries it holds.
  final int? childCount;
  final FileKind kind;

  bool get isFolder => kind == FileKind.folder;

  String get name => path.substring(path.lastIndexOf('/') + 1);
  String get parentPath => path.substring(0, path.lastIndexOf('/'));
  String get parentName {
    final parent = parentPath;
    return parent.substring(parent.lastIndexOf('/') + 1);
  }

  String get extension {
    final dot = name.lastIndexOf('.');
    return dot <= 0 ? '' : name.substring(dot + 1).toUpperCase();
  }

  factory MediaItem.fromMap(Map<dynamic, dynamic> m) => MediaItem(
        path: m['path'] as String,
        size: (m['size'] as num?)?.toInt() ?? 0,
        modified: DateTime.fromMillisecondsSinceEpoch((m['modified'] as num?)?.toInt() ?? 0),
        mime: m['mime'] as String?,
        duration: m['duration'] == null ? null : Duration(milliseconds: (m['duration'] as num).toInt()),
        width: (m['width'] as num?)?.toInt(),
        height: (m['height'] as num?)?.toInt(),
      );

  factory MediaItem.fromFile(File file, FileStat stat) => MediaItem(
        path: file.path,
        size: stat.size,
        modified: stat.modified,
      );

  @override
  bool operator ==(Object other) => other is MediaItem && other.path == path;

  @override
  int get hashCode => path.hashCode;
}
