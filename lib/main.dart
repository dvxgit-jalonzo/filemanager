import 'package:audio_service/audio_service.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';

import 'screens/home_screen.dart';
import 'services/audio_controller.dart';
import 'services/audio_handler.dart';
import 'services/media_service.dart';
import 'services/settings_service.dart';
import 'theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  await Future.wait([SettingsService.init(), MediaService.instance.loadDeviceInfo()]);
  MediaService.instance.listen(); // picture-in-picture and SD card events

  // Music notification and lock-screen controls. The app still works if
  // this fails, just without them.
  try {
    await AudioService.init(
      builder: () => AppAudioHandler(AudioController.instance),
      config: const AudioServiceConfig(
        androidNotificationChannelId: 'net.alonzosystem.filemanager.music',
        androidNotificationChannelName: 'Music playback',
        androidNotificationIcon: 'drawable/ic_stat_music',
        androidNotificationOngoing: true,
        androidStopForegroundOnPause: true,
      ),
    );
  } catch (e) {
    debugPrint('Music notification unavailable: $e');
  }

  // Weak phones: keep fewer decoded pictures in memory.
  final cache = PaintingBinding.instance.imageCache;
  if (MediaService.instance.device.lowRam) {
    cache.maximumSize = 200;
    cache.maximumSizeBytes = 40 << 20;
  } else {
    cache.maximumSize = 500;
    cache.maximumSizeBytes = 120 << 20;
  }

  runApp(const FileManagerApp());
}

class FileManagerApp extends StatelessWidget {
  const FileManagerApp({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = SettingsService.instance;
    return ListenableBuilder(
      listenable: settings,
      builder: (context, _) => MaterialApp(
        title: 'File Manager',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        themeMode: switch (settings.themeMode) {
          'light' => ThemeMode.light,
          'dark' => ThemeMode.dark,
          _ => ThemeMode.system,
        },
        home: const PermissionGate(),
      ),
    );
  }
}

/// Asks for storage access before showing the app: "All files access" on
/// Android 11+, the older storage permission on Android 8–10.
class PermissionGate extends StatefulWidget {
  const PermissionGate({super.key});

  @override
  State<PermissionGate> createState() => _PermissionGateState();
}

class _PermissionGateState extends State<PermissionGate> {
  bool? _granted;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _check();
    // The permission is granted on a system settings page; check again on return.
    _lifecycle = AppLifecycleListener(onResume: _check);
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  Permission get _permission =>
      MediaService.instance.device.hasAllFilesAccess ? Permission.manageExternalStorage : Permission.storage;

  Future<void> _check() async {
    final status = await _permission.status;
    if (mounted) setState(() => _granted = status.isGranted);
  }

  Future<void> _request() async {
    final status = await _permission.request();
    if (status.isPermanentlyDenied) await openAppSettings();
    await _check();
  }

  @override
  Widget build(BuildContext context) {
    final granted = _granted;
    if (granted == null) return const Scaffold(body: SizedBox.shrink());
    if (granted) return const HomeScreen();

    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            children: [
              const Spacer(),
              Container(
                width: 132,
                height: 132,
                decoration: BoxDecoration(
                  gradient: AppColors.brandGradient,
                  borderRadius: BorderRadius.circular(40),
                  boxShadow: [
                    BoxShadow(color: AppColors.brand.withValues(alpha: 0.45), blurRadius: 40, offset: const Offset(0, 18)),
                  ],
                ),
                child: const Icon(Icons.folder_special_rounded, size: 68, color: Colors.white),
              ),
              const SizedBox(height: 40),
              Text('All your files,\nbeautifully organized',
                  textAlign: TextAlign.center, style: Theme.of(context).textTheme.headlineSmall),
              const SizedBox(height: 14),
              Text(
                'To show your photos, videos, music and documents, '
                'File Manager needs access to all files on this phone.',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant, height: 1.5),
              ),
              const Spacer(),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 18),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                  ),
                  onPressed: _request,
                  child: const Text('Allow access', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                ),
              ),
              const SizedBox(height: 12),
              Text('Your files stay on your phone.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
            ],
          ),
        ),
      ),
    );
  }
}
