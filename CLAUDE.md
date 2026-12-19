# File Manager (Flutter, Android)

Media-first file manager: gallery, viewer, music, files, Trash with undo, Clean up.
Talk to the user in Taglish, simply.

## Toolchain
- Flutter is pinned with fvm (`.fvmrc`, 3.50.3). Always run `fvm flutter ...`.
- Widgets come from `package:material_ui/material_ui.dart`, not the old material import.
- Android: compileSdk 37, minSdk 26, targetSdk 36. Native code is in
  `android/app/src/main/kotlin/net/alonzosystem/filemanager/MainActivity.kt`
  (method channel `net.alonzosystem.filemanager/media`). Heavy native work runs on
  executors: since Flutter 3.29 the UI thread is the platform thread, so slow work on
  either side causes an ANR.
- Checks: `fvm flutter analyze` (keep it at "No issues found!") and `fvm flutter test`.

## Builds and signing
- Release bundle for Play: `fvm flutter build appbundle --release`
  -> `build/app/outputs/bundle/release/app-release.aab`.
- Test APK: `fvm flutter build apk --release`, then `adb install -r ...`.
- Signing reads `android/key.properties` (gitignored: storePassword, keyPassword,
  keyAlias=upload, storeFile=<absolute path to upload-keystore.jks>). The keystore and
  key.properties are NOT in git and must never be committed or printed. On a new
  machine, copy both over by hand and fix `storeFile`.
- Raise the version code in `pubspec.yaml` (`version: x.y.z+N`) for every Play upload.

## Google Play
- Play app id: `net.alonzosystem.filemanager.app` (applicationId). The code namespace
  stays `net.alonzosystem.filemanager`; don't change either.
- Play App Signing is on (Google holds the app signing key; ours is the upload key).
  A build installed with adb can't be updated by the Play build: uninstall it first.
- Status (2026-12-19): closed testing release 1.0.0+2 sent for review. Personal account
  from 2024, so production needs 12+ real testers opted in for 14 days in a row (the
  14 days start when the 12th tester opts in). The user is gathering testers.
- Play forms were answered as: no sign-in, no ads, no advertising ID, no data
  collected, no financial or health features, content rating "All other app types",
  category Tools, AI-made store assets labeled. Update them if ads, analytics,
  sign-in or payments are added.
- Privacy policy: `docs/privacy-policy.html`, served by GitHub Pages from `docs/` on
  `staging`: https://dvxgit-jalonzo.github.io/filemanager/privacy-policy.html
- Permissions: All files access, legacy storage, notifications, foreground service
  (mediaPlayback), wake lock. The `READ_MEDIA_*` ones added by open_filex are removed
  in the manifest on purpose, so Play doesn't ask for the photo and video declaration.

## Git
- Work on `staging`; PR #1 goes staging -> main. Don't merge it or push to main
  unless asked.

## Next up
1. Share fix (folders now share their files; errors show a toast) is in 1.0.0+3:
   build the `.aab` and upload it to the closed testing track.
2. Optional: use the Internal testing track for quick installs on the user's own phone.
3. Later ideas, not now: Google Drive inside the app (needs OAuth and Play form
   changes); "Support the developer" tips with Play Billing, about a year after launch.
