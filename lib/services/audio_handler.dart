import 'package:audio_service/audio_service.dart' as svc;

import '../models/file_kind.dart';
import 'audio_controller.dart';
import 'media_service.dart';

/// Connects the app's music player to Android: the media notification,
/// lock-screen controls, headset and Bluetooth buttons, and a foreground
/// service so playback is not killed in the background.
class AppAudioHandler extends svc.BaseAudioHandler with svc.SeekHandler {
  AppAudioHandler(this._audio) {
    _audio.addListener(_sync);
  }

  final AudioController _audio;

  // What was last sent, so position ticks do not flood the system.
  String? _lastPath;
  bool? _lastPlaying;
  Duration? _lastDuration;

  void _sync() {
    final track = _audio.current;
    if (track == null) {
      if (_lastPath == null) return;
      _lastPath = null;
      _lastPlaying = null;
      mediaItem.add(null);
      playbackState.add(svc.PlaybackState(processingState: svc.AudioProcessingState.idle));
      return;
    }

    final duration = _audio.duration;
    if (track.path != _lastPath || duration != _lastDuration) {
      final title = track.name.contains('.') ? track.name.substring(0, track.name.lastIndexOf('.')) : track.name;
      final item = svc.MediaItem(
        id: track.path,
        title: title,
        album: track.parentName,
        duration: duration > Duration.zero ? duration : null,
        artUri: mediaItem.value?.id == track.path ? mediaItem.value?.artUri : null,
      );
      mediaItem.add(item);
      if (track.path != _lastPath) {
        MediaService.instance.thumbnail(track.path, FileKind.audio, size: 512).then((art) {
          final now = mediaItem.value;
          if (art != null && now != null && now.id == track.path) mediaItem.add(now.copyWith(artUri: Uri.file(art)));
        });
      }
      _lastDuration = duration;
    }

    if (track.path != _lastPath || _audio.isPlaying != _lastPlaying) {
      _pushState();
    }
    _lastPath = track.path;
    _lastPlaying = _audio.isPlaying;
  }

  void _pushState() {
    final playing = _audio.isPlaying;
    playbackState.add(svc.PlaybackState(
      controls: [
        svc.MediaControl.skipToPrevious,
        playing ? svc.MediaControl.pause : svc.MediaControl.play,
        svc.MediaControl.skipToNext,
        svc.MediaControl.stop,
      ],
      systemActions: const {svc.MediaAction.seek},
      androidCompactActionIndices: const [0, 1, 2],
      processingState: svc.AudioProcessingState.ready,
      playing: playing,
      updatePosition: _audio.position,
      queueIndex: _audio.queue.indexWhere((m) => m.path == _audio.current?.path),
    ));
  }

  @override
  Future<void> play() async {
    if (!_audio.isPlaying) await _audio.toggle();
  }

  @override
  Future<void> pause() async {
    if (_audio.isPlaying) await _audio.toggle();
  }

  @override
  Future<void> skipToNext() => _audio.next();

  @override
  Future<void> skipToPrevious() => _audio.previous();

  @override
  Future<void> seek(Duration position) async {
    await _audio.seek(position);
    _pushState();
  }

  @override
  Future<void> stop() async {
    await _audio.stop();
    await super.stop();
  }
}
