import 'package:material_ui/material_ui.dart';

import '../models/file_kind.dart';
import '../services/audio_controller.dart';
import '../utils/format.dart';
import '../widgets/thumbnail.dart';

/// "Now playing": big cover art, seek bar and transport controls.
class PlayerScreen extends StatelessWidget {
  const PlayerScreen({super.key});

  static Route<void> route() => PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 320),
        pageBuilder: (_, _, _) => const PlayerScreen(),
        transitionsBuilder: (_, anim, _, child) => SlideTransition(
          position: Tween(begin: const Offset(0, 1), end: Offset.zero)
              .animate(CurvedAnimation(parent: anim, curve: Curves.easeOutCubic)),
          child: child,
        ),
      );

  @override
  Widget build(BuildContext context) {
    final audio = AudioController.instance;
    final scheme = Theme.of(context).colorScheme;

    return ListenableBuilder(
      listenable: audio,
      builder: (context, _) {
        final track = audio.current;
        if (track == null) {
          return Scaffold(appBar: AppBar(), body: const Center(child: Text('Nothing playing')));
        }
        final total = audio.duration.inMilliseconds.toDouble();
        final pos = audio.position.inMilliseconds.toDouble().clamp(0.0, total > 0 ? total : 1.0);
        final title = track.name.contains('.') ? track.name.substring(0, track.name.lastIndexOf('.')) : track.name;

        return Scaffold(
          body: Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [FileKind.audio.colors.last.withValues(alpha: 0.35), scheme.surface, scheme.surface],
              ),
            ),
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 28),
                child: Column(
                  children: [
                    Row(
                      children: [
                        IconButton(
                          icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 32),
                          onPressed: () => Navigator.pop(context),
                        ),
                        Expanded(
                          child: Text('Now playing',
                              textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleSmall),
                        ),
                        IconButton(
                          icon: const Icon(Icons.stop_circle_outlined),
                          tooltip: 'Stop',
                          onPressed: () {
                            audio.stop();
                            Navigator.pop(context);
                          },
                        ),
                      ],
                    ),
                    const Spacer(),
                    AspectRatio(
                      aspectRatio: 1,
                      child: AnimatedScale(
                        scale: audio.isPlaying ? 1 : 0.9,
                        duration: const Duration(milliseconds: 350),
                        curve: Curves.easeOutBack,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(32),
                            boxShadow: [
                              BoxShadow(
                                color: FileKind.audio.colors.last.withValues(alpha: 0.35),
                                blurRadius: 40,
                                offset: const Offset(0, 16),
                              ),
                            ],
                          ),
                          child: FileThumb(
                            key: ValueKey(track.path),
                            path: track.path,
                            kind: FileKind.audio,
                            radius: 32,
                            iconScale: 0.35,
                          ),
                        ),
                      ),
                    ),
                    const Spacer(),
                    Text(title,
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.headlineSmall),
                    const SizedBox(height: 6),
                    Text(track.parentName,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant)),
                    const SizedBox(height: 20),
                    Slider(
                      value: pos,
                      max: total > 0 ? total : 1,
                      onChanged: total > 0 ? (v) => audio.seek(Duration(milliseconds: v.round())) : null,
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 24),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(formatDuration(audio.position), style: Theme.of(context).textTheme.bodySmall),
                          Text(formatDuration(audio.duration), style: Theme.of(context).textTheme.bodySmall),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        IconButton(
                          icon: Icon(Icons.shuffle_rounded, color: audio.shuffle ? scheme.primary : null),
                          onPressed: audio.toggleShuffle,
                        ),
                        IconButton(iconSize: 40, icon: const Icon(Icons.skip_previous_rounded), onPressed: audio.previous),
                        DecoratedBox(
                          decoration: BoxDecoration(gradient: FileKind.audio.gradient, shape: BoxShape.circle),
                          child: IconButton(
                            iconSize: 44,
                            padding: const EdgeInsets.all(14),
                            color: Colors.white,
                            icon: Icon(audio.isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded),
                            onPressed: audio.toggle,
                          ),
                        ),
                        IconButton(iconSize: 40, icon: const Icon(Icons.skip_next_rounded), onPressed: audio.next),
                        IconButton(
                          icon: Icon(audio.repeatOne ? Icons.repeat_one_rounded : Icons.repeat_rounded,
                              color: audio.repeatOne ? scheme.primary : null),
                          onPressed: audio.toggleRepeat,
                        ),
                      ],
                    ),
                    const Spacer(),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Small bar with the current song, shown at the bottom of screens.
class MiniPlayer extends StatelessWidget {
  const MiniPlayer({super.key});

  @override
  Widget build(BuildContext context) {
    final audio = AudioController.instance;
    return ListenableBuilder(
      listenable: audio,
      builder: (context, _) {
        final track = audio.current;
        if (track == null) return const SizedBox.shrink();
        final scheme = Theme.of(context).colorScheme;
        final total = audio.duration.inMilliseconds;
        final progress = total > 0 ? audio.position.inMilliseconds / total : 0.0;

        return SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
            child: Material(
              color: scheme.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(20),
              clipBehavior: Clip.antiAlias,
              elevation: 6,
              shadowColor: Colors.black38,
              child: InkWell(
                onTap: () => Navigator.of(context).push(PlayerScreen.route()),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(10, 10, 4, 8),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 44,
                            height: 44,
                            child: FileThumb(key: ValueKey(track.path), path: track.path, kind: FileKind.audio, radius: 12),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(track.name, maxLines: 1, overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontWeight: FontWeight.w600)),
                                Text(track.parentName, maxLines: 1,
                                    style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
                              ],
                            ),
                          ),
                          IconButton(
                            icon: Icon(audio.isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded),
                            onPressed: audio.toggle,
                          ),
                          IconButton(icon: const Icon(Icons.skip_next_rounded), onPressed: audio.next),
                        ],
                      ),
                    ),
                    LinearProgressIndicator(value: progress.clamp(0.0, 1.0), minHeight: 2),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
