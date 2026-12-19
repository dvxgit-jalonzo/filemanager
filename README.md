# File Manager

A media-first file manager for Android, built with Flutter.

- **Home**: storage usage by type, SD card / USB drives, categories (Images,
  Videos, Music, Documents, Downloads, Apps, Archives), recent photos and
  videos, recent files, common folders, and Clean up / Favorites / Trash.
- **Gallery**: photos and videos by day, or by album (folder). Pinch to change
  the grid size; long-press and drag to select many.
- **Viewer**: swipe between photos and videos, pinch or double-tap to zoom,
  swipe down to close. Video player with resume, speed and picture-in-picture.
- **Music**: play all or shuffle, mini player, notification and lock-screen
  controls (audio_service).
- **Folders**: list or grid with previews, copy / move / paste (with Undo),
  rename, share, details, new folder, favorites, zip and unzip.
- **Trash**: deleted files go to a hidden `.FileManagerTrash` folder on the same
  storage for 30 days, with Undo right after deleting.
- **Clean up**: large files, duplicates, old screenshots and downloads, APK
  files, WhatsApp media, the Trash and the preview cache.
- **Search**: every file on the phone, by name.

Android 8.0+ (min SDK 26). The app asks for "All files access" on Android 11+
and for the storage permission on Android 8–10 (where SD cards are read-only).

## Development

The Flutter version is pinned with [fvm](https://fvm.app) in `.fvmrc`:

```sh
fvm install
fvm flutter run
```

Material widgets come from the `material_ui` package
(`package:flutter/material.dart` is deprecated since Flutter 3.47).

Native code (`android/app/src/main/kotlin/.../MainActivity.kt`) lists media
through MediaStore and makes video and cover-art thumbnails, over the
`net.alonzosystem.filemanager/media` method channel.
