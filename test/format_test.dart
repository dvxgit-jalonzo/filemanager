import 'package:filemanager/models/file_kind.dart';
import 'package:filemanager/utils/format.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('formatBytes', () {
    expect(formatBytes(512), '512 B');
    expect(formatBytes(1536), '1.5 KB');
    expect(formatBytes(5 * 1024 * 1024), '5.0 MB');
    expect(formatBytes(128 * 1024 * 1024 * 1024, decimals: 0), '128 GB');
  });

  test('formatDuration', () {
    expect(formatDuration(const Duration(seconds: 5)), '0:05');
    expect(formatDuration(const Duration(minutes: 3, seconds: 42)), '3:42');
    expect(formatDuration(const Duration(hours: 1, minutes: 2, seconds: 3)), '1:02:03');
  });

  test('dayLabel', () {
    final now = DateTime.now();
    expect(dayLabel(now), 'Today');
    expect(dayLabel(now.subtract(const Duration(days: 1))), 'Yesterday');
  });

  test('FileKind.fromPath', () {
    expect(FileKind.fromPath('/a/IMG_001.JPG'), FileKind.image);
    expect(FileKind.fromPath('/a/clip.mp4'), FileKind.video);
    expect(FileKind.fromPath('/a/song.flac'), FileKind.audio);
    expect(FileKind.fromPath('/a/report.pdf'), FileKind.pdf);
    expect(FileKind.fromPath('/a/app.apk'), FileKind.apk);
    expect(FileKind.fromPath('/a/.nomedia'), FileKind.other);
    expect(FileKind.fromPath('/a/README'), FileKind.other);
  });
}
