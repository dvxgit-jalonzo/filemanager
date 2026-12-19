import 'dart:io';

import 'package:filemanager/services/settings_service.dart';
import 'package:filemanager/services/trash_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late Directory tmp;

  setUp(() async {
    // A temp dir like /tmp/abc is its own "volume", so the trash goes inside it.
    tmp = await Directory.systemTemp.createTemp('fm_test');
  });

  tearDown(() async {
    if (await tmp.exists()) await tmp.delete(recursive: true);
  });

  test('move to trash, then restore to the same place', () async {
    final file = File('${tmp.path}/photos/cat.jpg')..createSync(recursive: true);
    file.writeAsStringSync('meow');

    final entries = await TrashService.instance.moveToTrash([file.path]);
    expect(entries, hasLength(1));
    expect(file.existsSync(), isFalse);
    expect(TrashService.isInTrash(entries.single.trashPath), isTrue);
    expect(File('${tmp.path}/${TrashService.folderName}/.nomedia').existsSync(), isTrue);

    await TrashService.instance.restore(entries);
    expect(file.readAsStringSync(), 'meow');
  });

  test('restore does not overwrite a new file with the same name', () async {
    final file = File('${tmp.path}/notes.txt')..writeAsStringSync('old');
    final entries = await TrashService.instance.moveToTrash([file.path]);
    file.writeAsStringSync('new');

    final restored = await TrashService.instance.restore(entries);
    expect(file.readAsStringSync(), 'new');
    expect(restored.single, '${tmp.path}/notes (1).txt');
    expect(File(restored.single).readAsStringSync(), 'old');
  });

  test('folders go to the trash and come back whole', () async {
    File('${tmp.path}/album/a.jpg').createSync(recursive: true);
    File('${tmp.path}/album/sub/b.jpg').createSync(recursive: true);

    final entries = await TrashService.instance.moveToTrash(['${tmp.path}/album']);
    expect(Directory('${tmp.path}/album').existsSync(), isFalse);

    await TrashService.instance.restore(entries);
    expect(File('${tmp.path}/album/sub/b.jpg').existsSync(), isTrue);
  });

  test('favorites follow renames and moves, and drop deleted files', () async {
    SharedPreferences.setMockInitialValues({});
    await SettingsService.init();
    final s = SettingsService.instance;
    await s.toggleFavorite('/s/a.jpg');
    await s.toggleFavorite('/s/Album/b.jpg');
    await s.toggleFavorite('/s/gone.txt');

    await s.favoritesMoved({'/s/a.jpg': '/s/x.jpg', '/s/Album': '/s/Trip', '/s/gone.txt': null});
    expect(s.favorites.toSet(), {'/s/x.jpg', '/s/Trip/b.jpg'});
  });

  test('video positions are remembered and forgotten', () async {
    SharedPreferences.setMockInitialValues({});
    await SettingsService.init();
    final s = SettingsService.instance;
    await s.setVideoPosition('/v.mp4', const Duration(seconds: 42));
    expect(s.videoPosition('/v.mp4'), const Duration(seconds: 42));
    await s.setVideoPosition('/v.mp4', null);
    expect(s.videoPosition('/v.mp4'), isNull);
  });
}
