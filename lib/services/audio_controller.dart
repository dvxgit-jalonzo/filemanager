import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:flutter/foundation.dart';

import '../models/media_item.dart';

/// One shared music player for the whole app, so a song keeps playing
/// while the user browses.
class AudioController extends ChangeNotifier {
  AudioController._() {
    _subs = [
      _player.onPlayerStateChanged.listen((s) {
        _state = s;
        notifyListeners();
      }),
      _player.onDurationChanged.listen((d) {
        _duration = d;
        notifyListeners();
      }),
      _player.onPositionChanged.listen((p) {
        _position = p;
        notifyListeners();
      }),
      _player.onPlayerComplete.listen((_) => next(auto: true)),
    ];
  }

  static final instance = AudioController._();

  final _player = AudioPlayer();
  late final List<StreamSubscription<Object?>> _subs;

  List<MediaItem> _queue = [];
  int _index = -1;
  PlayerState _state = PlayerState.stopped;
  Duration _duration = Duration.zero;
  Duration _position = Duration.zero;
  bool _shuffle = false;
  bool _repeatOne = false;

  List<MediaItem> get queue => _queue;
  MediaItem? get current => _index >= 0 && _index < _queue.length ? _queue[_index] : null;
  bool get isPlaying => _state == PlayerState.playing;
  bool get hasTrack => current != null;
  Duration get duration => _duration > Duration.zero ? _duration : (current?.duration ?? Duration.zero);
  Duration get position => _position;
  bool get shuffle => _shuffle;
  bool get repeatOne => _repeatOne;

  bool _askedNotifications = false;

  Future<void> playQueue(List<MediaItem> queue, int index) async {
    // Android 13+: the music notification needs this permission. Asked once.
    if (!_askedNotifications) {
      _askedNotifications = true;
      Permission.notification.request();
    }
    _queue = List.of(queue);
    await _playAt(index);
  }

  Future<void> _playAt(int index) async {
    if (index < 0 || index >= _queue.length) return;
    _index = index;
    _position = Duration.zero;
    _duration = _queue[index].duration ?? Duration.zero;
    notifyListeners();
    await _player.stop();
    await _player.play(DeviceFileSource(_queue[index].path));
  }

  Future<void> toggle() async {
    if (!hasTrack) return;
    if (isPlaying) {
      await _player.pause();
    } else if (_state == PlayerState.completed || _state == PlayerState.stopped) {
      await _playAt(_index);
    } else {
      await _player.resume();
    }
  }

  Future<void> seek(Duration to) async {
    _position = to;
    notifyListeners();
    await _player.seek(to);
  }

  Future<void> next({bool auto = false}) async {
    if (_queue.isEmpty) return;
    if (auto && _repeatOne) return _playAt(_index);
    if (_shuffle && _queue.length > 1) {
      var i = _index;
      final rnd = DateTime.now().microsecondsSinceEpoch;
      i = (i + 1 + rnd % (_queue.length - 1)) % _queue.length;
      return _playAt(i);
    }
    if (_index + 1 < _queue.length) return _playAt(_index + 1);
    if (!auto) return _playAt(0);
    _state = PlayerState.completed;
    notifyListeners();
  }

  Future<void> previous() async {
    if (_queue.isEmpty) return;
    if (_position > const Duration(seconds: 3)) return seek(Duration.zero);
    await _playAt(_index > 0 ? _index - 1 : _queue.length - 1);
  }

  void toggleShuffle() {
    _shuffle = !_shuffle;
    notifyListeners();
  }

  void toggleRepeat() {
    _repeatOne = !_repeatOne;
    notifyListeners();
  }

  Future<void> stop() async {
    await _player.stop();
    _queue = [];
    _index = -1;
    _position = Duration.zero;
    notifyListeners();
  }

  /// Drop a deleted file from the queue.
  Future<void> remove(String path) async {
    final i = _queue.indexWhere((m) => m.path == path);
    if (i < 0) return;
    final wasCurrent = i == _index;
    _queue.removeAt(i);
    if (i < _index) _index--;
    if (_queue.isEmpty) return stop();
    if (wasCurrent) {
      await _playAt(_index.clamp(0, _queue.length - 1));
    } else {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    _player.dispose();
    super.dispose();
  }
}
