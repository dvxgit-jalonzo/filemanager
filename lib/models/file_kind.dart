import 'package:material_ui/material_ui.dart';

/// What a file is, judged from its extension. Drives icons, colors and
/// which viewer opens it.
enum FileKind {
  folder('Folder', Icons.folder_rounded, [Color(0xFF8B7BFF), Color(0xFF5B47E0)]),
  image('Image', Icons.image_rounded, [Color(0xFFFFA45C), Color(0xFFFF5C8A)]),
  video('Video', Icons.play_circle_rounded, [Color(0xFFFF5C8A), Color(0xFFB45CF0)]),
  audio('Audio', Icons.music_note_rounded, [Color(0xFF3DD9B8), Color(0xFF2B8CF0)]),
  pdf('PDF', Icons.picture_as_pdf_rounded, [Color(0xFFFF6B6B), Color(0xFFE0365A)]),
  document('Document', Icons.description_rounded, [Color(0xFF4FA3FF), Color(0xFF3567E8)]),
  spreadsheet('Spreadsheet', Icons.table_chart_rounded, [Color(0xFF34C77B), Color(0xFF1E9E61)]),
  presentation('Slides', Icons.slideshow_rounded, [Color(0xFFFFB547), Color(0xFFF07B2B)]),
  text('Text', Icons.article_rounded, [Color(0xFF9AA4C0), Color(0xFF6B7491)]),
  archive('Archive', Icons.inventory_2_rounded, [Color(0xFFC9A26B), Color(0xFF9C7440)]),
  apk('App', Icons.android_rounded, [Color(0xFF7BD96A), Color(0xFF3DAA4E)]),
  other('File', Icons.insert_drive_file_rounded, [Color(0xFF9AA4C0), Color(0xFF6B7491)]);

  const FileKind(this.label, this.icon, this.colors);

  final String label;
  final IconData icon;
  final List<Color> colors;

  Color get color => colors.first;

  LinearGradient get gradient => LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: colors,
      );

  bool get isVisual => this == image || this == video;

  static FileKind fromPath(String path) {
    final name = path.split('/').last;
    final dot = name.lastIndexOf('.');
    if (dot <= 0) return other;
    return _byExt[name.substring(dot + 1).toLowerCase()] ?? other;
  }

  static final Map<String, FileKind> _byExt = {
    for (final e in ['jpg', 'jpeg', 'png', 'gif', 'webp', 'bmp', 'heic', 'heif', 'avif']) e: image,
    for (final e in ['mp4', 'mkv', 'avi', 'mov', 'webm', '3gp', 'm4v', 'ts']) e: video,
    for (final e in ['mp3', 'wav', 'flac', 'm4a', 'aac', 'ogg', 'opus', 'amr', 'wma']) e: audio,
    'pdf': pdf,
    for (final e in ['doc', 'docx', 'odt', 'rtf', 'epub']) e: document,
    for (final e in ['xls', 'xlsx', 'ods', 'csv']) e: spreadsheet,
    for (final e in ['ppt', 'pptx', 'odp']) e: presentation,
    for (final e in ['txt', 'md', 'json', 'xml', 'html', 'log', 'yaml', 'yml']) e: text,
    for (final e in ['zip', 'rar', '7z', 'tar', 'gz', 'bz2', 'xz']) e: archive,
    for (final e in ['apk', 'apks', 'xapk']) e: apk,
  };
}

/// The sections on the home screen, each backed by a MediaStore query.
enum Category {
  images('Images', 'images', FileKind.image, Icons.photo_library_rounded),
  videos('Videos', 'videos', FileKind.video, Icons.video_library_rounded),
  audio('Music', 'audio', FileKind.audio, Icons.library_music_rounded),
  documents('Documents', 'documents', FileKind.document, Icons.description_rounded),
  downloads('Downloads', 'downloads', FileKind.folder, Icons.download_rounded),
  apks('Apps', 'apks', FileKind.apk, Icons.android_rounded),
  archives('Archives', 'archives', FileKind.archive, Icons.inventory_2_rounded),

  /// Newest files that are not photos or videos (those have their own strip).
  recent('Recent files', 'recent', FileKind.other, Icons.history_rounded);

  /// The tiles on the home screen.
  static const grid = [images, videos, audio, documents, downloads, apks, archives];

  const Category(this.label, this.key, this.kind, this.icon);

  final String label;

  /// The name the native side knows this category by.
  final String key;
  final FileKind kind;
  final IconData icon;

  LinearGradient get gradient => this == downloads
      ? const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF5CC8FF), Color(0xFF4C6FFF)],
        )
      : kind.gradient;

  Color get color => gradient.colors.first;
}
