import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import '../models/file_kind.dart';
import '../models/media_item.dart';
import '../services/file_ops.dart';
import '../services/media_service.dart';
import '../services/settings_service.dart';
import '../utils/format.dart';
import '../widgets/common.dart';
import '../widgets/thumbnail.dart';

/// Full-screen photo and video viewer. Swipe sideways for the next item,
/// pinch or double-tap to zoom, swipe down to close.
class ViewerScreen extends StatefulWidget {
  const ViewerScreen({super.key, required this.items, required this.initialIndex, this.previewOnly = false});

  final List<MediaItem> items;
  final int initialIndex;

  /// Only to look (from Clean up): no Delete and no More menu.
  final bool previewOnly;

  static Route<void> route(List<MediaItem> items, int index, {bool previewOnly = false}) => PageRouteBuilder(
        opaque: false,
        transitionDuration: const Duration(milliseconds: 280),
        reverseTransitionDuration: const Duration(milliseconds: 220),
        pageBuilder: (_, _, _) => ViewerScreen(items: items, initialIndex: index, previewOnly: previewOnly),
        transitionsBuilder: (_, anim, _, child) => FadeTransition(opacity: anim, child: child),
      );

  @override
  State<ViewerScreen> createState() => _ViewerScreenState();
}

class _ViewerScreenState extends State<ViewerScreen> {
  late final List<MediaItem> _items = List.of(widget.items);
  late final PageController _pages = PageController(initialPage: widget.initialIndex);
  late int _index = widget.initialIndex;

  bool _chrome = true;
  bool _zoomed = false;

  /// Fingers on the screen. With two, it is a pinch: the swipes (to close,
  /// to the next photo) step aside so they do not steal it.
  int _fingers = 0;
  bool get _swipesOff => _zoomed || _fingers >= 2;

  void _fingerDown(PointerDownEvent _) {
    _fingers++;
    if (_fingers == 2) setState(() => _drag = 0);
  }

  void _fingerUp(PointerEvent _) {
    _fingers = (_fingers - 1).clamp(0, 10);
    if (_fingers == 1) setState(() {});
  }
  double _drag = 0;

  MediaItem get _current => _items[_index];

  @override
  void initState() {
    super.initState();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    MediaService.instance.inPip.addListener(_onPip);
  }

  void _onPip() => setState(() {});

  @override
  void dispose() {
    MediaService.instance.inPip.removeListener(_onPip);
    _pages.dispose();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    SystemChrome.setPreferredOrientations([]);
    super.dispose();
  }

  void _toggleChrome() {
    setState(() => _chrome = !_chrome);
    SystemChrome.setEnabledSystemUIMode(_chrome ? SystemUiMode.edgeToEdge : SystemUiMode.immersiveSticky);
  }

  Future<void> _delete() async {
    final item = _current;
    if (!await removeWithUndo(context, [item.path], name: item.name)) return;
    if (!mounted) return;
    setState(() {
      _items.removeAt(_index);
      if (_index >= _items.length) _index = _items.length - 1;
    });
    if (_items.isEmpty) Navigator.pop(context);
  }

  Future<void> _more() async {
    final item = _current;
    await showFileActions(
      context,
      item.path,
      onRenamed: (newPath) {
        final stat = FileStat.statSync(newPath);
        setState(() => _items[_index] = MediaItem.fromFile(File(newPath), stat));
      },
      onDeleted: () {
        setState(() {
          _items.removeAt(_index);
          if (_index >= _items.length) _index = _items.length - 1;
        });
        if (_items.isEmpty) Navigator.pop(context);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_items.isEmpty) return const SizedBox.shrink();
    final dragProgress = (_drag.abs() / 300).clamp(0.0, 1.0);
    // In picture-in-picture only the video shows.
    final bars = _chrome && _drag == 0 && !MediaService.instance.inPip.value;

    return Theme(
      data: ThemeData(colorScheme: const ColorScheme.dark(primary: Colors.white), useMaterial3: true),
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light,
        child: Scaffold(
          backgroundColor: Colors.black.withValues(alpha: 1 - dragProgress * 0.9),
          body: Stack(
            children: [
              Listener(
                onPointerDown: _fingerDown,
                onPointerUp: _fingerUp,
                onPointerCancel: _fingerUp,
                child: GestureDetector(
                onVerticalDragUpdate: _swipesOff ? null : (d) => setState(() => _drag += d.delta.dy),
                onVerticalDragEnd: _swipesOff
                    ? null
                    : (d) {
                        if (_drag.abs() > 120 || d.velocity.pixelsPerSecond.dy.abs() > 900) {
                          Navigator.pop(context);
                        } else {
                          setState(() => _drag = 0);
                        }
                      },
                child: Transform.translate(
                  offset: Offset(0, _drag),
                  child: Transform.scale(
                    scale: 1 - dragProgress * 0.15,
                    child: PageView.builder(
                      controller: _pages,
                      physics: _swipesOff ? const NeverScrollableScrollPhysics() : const BouncingScrollPhysics(),
                      itemCount: _items.length,
                      onPageChanged: (i) => setState(() {
                        _index = i;
                        _zoomed = false;
                      }),
                      itemBuilder: (_, i) {
                        final item = _items[i];
                        return item.kind == FileKind.video
                            ? _VideoPage(
                                key: ValueKey(item.path),
                                item: item,
                                active: i == _index,
                                chrome: _chrome,
                                onTap: _toggleChrome,
                              )
                            : _ImagePage(
                                key: ValueKey(item.path),
                                item: item,
                                onTap: _toggleChrome,
                                onZoom: (z) {
                                  if (z != _zoomed) setState(() => _zoomed = z);
                                },
                              );
                      },
                    ),
                  ),
                ),
              ),
              ),
              _TopBar(visible: bars, item: _current, position: '${_index + 1} / ${_items.length}'),
              _BottomBar(
                visible: bars,
                onShare: () => FileOps.share([_current.path]),
                favorite: SettingsService.instance.isFavorite(_current.path),
                onFavorite: () async {
                  await SettingsService.instance.toggleFavorite(_current.path);
                  setState(() {});
                },
                onInfo: () => showDetails(context, _current.path),
                onDelete: widget.previewOnly ? null : _delete,
                onMore: widget.previewOnly ? null : _more,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({required this.visible, required this.item, required this.position});

  final bool visible;
  final MediaItem item;
  final String position;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      child: IgnorePointer(
        ignoring: !visible,
        child: AnimatedOpacity(
          opacity: visible ? 1 : 0,
          duration: const Duration(milliseconds: 200),
          child: Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0xCC000000), Color(0x00000000)],
              ),
            ),
            padding: EdgeInsets.only(top: MediaQuery.paddingOf(context).top, bottom: 24),
            child: Row(
              children: [
                const BackButton(color: Colors.white),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(item.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 16)),
                      Text(
                        '${fullDate(item.modified)} · ${formatBytes(item.size)}',
                        style: const TextStyle(color: Colors.white70, fontSize: 12),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(right: 16, left: 8),
                  child: Text(position, style: const TextStyle(color: Colors.white70, fontSize: 12)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _BottomBar extends StatelessWidget {
  const _BottomBar({
    required this.visible,
    required this.onShare,
    required this.favorite,
    required this.onFavorite,
    required this.onInfo,
    required this.onDelete,
    required this.onMore,
  });

  final bool visible;
  final bool favorite;
  final VoidCallback onShare, onFavorite, onInfo;
  final VoidCallback? onDelete, onMore;

  @override
  Widget build(BuildContext context) {
    Widget action(IconData icon, String label, VoidCallback onTap) => Expanded(
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, color: Colors.white),
                  const SizedBox(height: 4),
                  Text(label, style: const TextStyle(color: Colors.white, fontSize: 11)),
                ],
              ),
            ),
          ),
        );

    return Positioned(
      bottom: 0,
      left: 0,
      right: 0,
      child: IgnorePointer(
        ignoring: !visible,
        child: AnimatedOpacity(
          opacity: visible ? 1 : 0,
          duration: const Duration(milliseconds: 200),
          child: Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.bottomCenter,
                end: Alignment.topCenter,
                colors: [Color(0xCC000000), Color(0x00000000)],
              ),
            ),
            padding: EdgeInsets.fromLTRB(12, 32, 12, MediaQuery.paddingOf(context).bottom + 8),
            child: Row(
              children: [
                action(Icons.share_rounded, 'Share', onShare),
                action(favorite ? Icons.star_rounded : Icons.star_outline_rounded, 'Favorite', onFavorite),
                action(Icons.info_outline_rounded, 'Details', onInfo),
                if (onDelete != null) action(Icons.delete_outline_rounded, 'Delete', onDelete!),
                if (onMore != null) action(Icons.more_horiz_rounded, 'More', onMore!),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ── Photo ────────────────────────────────────────────────────────────

class _ImagePage extends StatefulWidget {
  const _ImagePage({super.key, required this.item, required this.onTap, required this.onZoom});

  final MediaItem item;
  final VoidCallback onTap;
  final ValueChanged<bool> onZoom;

  @override
  State<_ImagePage> createState() => _ImagePageState();
}

class _ImagePageState extends State<_ImagePage> with SingleTickerProviderStateMixin {
  final _transform = TransformationController();
  late final AnimationController _anim = AnimationController(vsync: this, duration: const Duration(milliseconds: 240));
  Animation<Matrix4>? _zoomAnim;
  Offset _tap = Offset.zero;

  /// Set once zoomed in past 1.6x: the picture is then loaded sharper.
  final _detail = ValueNotifier(false);

  @override
  void initState() {
    super.initState();
    _anim.addListener(() {
      if (_zoomAnim != null) _transform.value = _zoomAnim!.value;
    });
    _transform.addListener(() {
      final scale = _transform.value.getMaxScaleOnAxis();
      widget.onZoom(scale > 1.01);
      if (scale > 1.6) _detail.value = true;
    });
  }

  @override
  void dispose() {
    _anim.dispose();
    _transform.dispose();
    _detail.dispose();
    super.dispose();
  }

  void _doubleTap() {
    final zoomedIn = _transform.value.getMaxScaleOnAxis() > 1.01;
    final Matrix4 end;
    if (zoomedIn) {
      end = Matrix4.identity();
    } else {
      const scale = 2.5;
      end = Matrix4.identity()
        ..translateByDouble(-_tap.dx * (scale - 1), -_tap.dy * (scale - 1), 0, 1)
        ..scaleByDouble(scale, scale, 1, 1);
    }
    _zoomAnim = Matrix4Tween(begin: _transform.value, end: end)
        .animate(CurvedAnimation(parent: _anim, curve: Curves.easeOutCubic));
    _anim.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: widget.onTap,
      onDoubleTapDown: (d) => _tap = d.localPosition,
      onDoubleTap: _doubleTap,
      child: InteractiveViewer(
        transformationController: _transform,
        minScale: 1,
        maxScale: 6,
        child: SizedBox.expand(
          child: Hero(
            tag: heroTag(widget.item.path),
            // Fly the grid's thumbnail (already loaded) rather than this page,
            // whose full picture may still be loading.
            flightShuttleBuilder: (_, _, direction, from, to) =>
                ((direction == HeroFlightDirection.push ? from : to).widget as Hero).child,
            child: _ViewerImage(path: widget.item.path, detail: _detail),
          ),
        ),
      ),
    );
  }
}

/// Shows the small grid thumbnail at once, then a 2560 px (1600 px on
/// low-RAM phones) version made on
/// the native side. Flutter decoding a 50 MP original needs ~200 MB per
/// photo, which is what made the app freeze. GIFs load as they are, so
/// they still move.
class _ViewerImage extends StatefulWidget {
  const _ViewerImage({required this.path, required this.detail});
  final String path;

  /// Turns true when zoomed in: then a sharper version is loaded.
  final ValueListenable<bool> detail;

  @override
  State<_ViewerImage> createState() => _ViewerImageState();
}

class _ViewerImageState extends State<_ViewerImage> {
  late final bool _isGif = widget.path.toLowerCase().endsWith('.gif');
  late final Future<String?> _preview = MediaService.instance.thumbnail(widget.path, FileKind.image, size: 320);
  late final Future<String?> _large = _isGif
      ? Future.value(widget.path)
      : MediaService.instance.thumbnail(
          widget.path,
          FileKind.image,
          size: MediaService.instance.device.lowRam ? 1600 : 2560,
        );

  /// The sharper picture for zooming (long side up to 4096 pixels; GPUs
  /// draw no bigger). Not on low-memory phones.
  Future<String?>? _sharp;

  @override
  void initState() {
    super.initState();
    widget.detail.addListener(_onDetail);
  }

  @override
  void dispose() {
    widget.detail.removeListener(_onDetail);
    super.dispose();
  }

  void _onDetail() {
    if (!widget.detail.value || _sharp != null || _isGif || MediaService.instance.device.lowRam) return;
    setState(() => _sharp = MediaService.instance.thumbnail(widget.path, FileKind.image, size: 4096));
  }

  Widget _error() => const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.broken_image_rounded, color: Colors.white54, size: 64),
            SizedBox(height: 8),
            Text("Can't show this picture", style: TextStyle(color: Colors.white70)),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final sharp = _sharp;
    if (sharp == null) return _base();
    // Keep showing the normal picture until the sharp one is ready.
    return FutureBuilder<String?>(
      future: sharp,
      builder: (context, snap) => snap.data == null
          ? _base()
          : Image.file(
              File(snap.data!),
              fit: BoxFit.contain,
              gaplessPlayback: true,
              filterQuality: FilterQuality.medium,
              frameBuilder: (_, child, frame, sync) => frame == null && !sync ? _base() : child,
              errorBuilder: (_, _, _) => _base(),
            ),
    );
  }

  Widget _base() {
    return FutureBuilder<String?>(
      future: _large,
      builder: (context, large) {
        if (large.hasData) {
          return Image.file(
            File(large.data!),
            fit: BoxFit.contain,
            gaplessPlayback: true,
            filterQuality: FilterQuality.medium,
            errorBuilder: (_, _, _) => _error(),
          );
        }
        if (large.connectionState == ConnectionState.done) return _error();
        return FutureBuilder<String?>(
          future: _preview,
          builder: (context, small) => small.data == null
              ? const Center(child: CircularProgressIndicator(color: Colors.white54, strokeWidth: 2))
              : Image.file(File(small.data!), fit: BoxFit.contain, gaplessPlayback: true),
        );
      },
    );
  }
}

// ── Video ────────────────────────────────────────────────────────────

class _VideoPage extends StatefulWidget {
  const _VideoPage({super.key, required this.item, required this.active, required this.chrome, required this.onTap});

  final MediaItem item;
  final bool active;
  final bool chrome;
  final VoidCallback onTap;

  @override
  State<_VideoPage> createState() => _VideoPageState();
}

class _VideoPageState extends State<_VideoPage> {
  late final VideoPlayerController _video = VideoPlayerController.file(File(widget.item.path));
  final _media = MediaService.instance;
  final _settings = SettingsService.instance;
  late final AppLifecycleListener _lifecycle;

  bool _ready = false;
  String? _error;
  bool _scrubbing = false;
  double _scrubValue = 0;
  double _speed = 1;
  bool? _wasPlaying;

  /// Set when playback picked up where it was left; shows "Start over".
  Duration? _resumedAt;
  Timer? _resumeHide;

  @override
  void initState() {
    super.initState();
    _video.initialize().then((_) {
      if (!mounted) return;
      setState(() => _ready = true);
      _video.setLooping(false);
      _resume();
      if (widget.active) _video.play();
    }).catchError((Object e) {
      if (mounted) setState(() => _error = "Can't play this video");
    });
    _video.addListener(_onTick);
    // Leaving the app (not into picture-in-picture): pause and remember.
    _lifecycle = AppLifecycleListener(onHide: () {
      if (!_media.inPip.value && _ready) {
        _video.pause();
        _savePosition();
      }
    });
  }

  void _resume() {
    final saved = _settings.videoPosition(widget.item.path);
    final total = _video.value.duration;
    if (saved == null || saved < const Duration(seconds: 5) || saved > total - const Duration(seconds: 10)) return;
    _video.seekTo(saved);
    setState(() => _resumedAt = saved);
    _resumeHide = Timer(const Duration(seconds: 5), () {
      if (mounted) setState(() => _resumedAt = null);
    });
  }

  void _savePosition() {
    if (!_ready) return;
    final v = _video.value;
    final nearStart = v.position < const Duration(seconds: 5);
    final nearEnd = v.position > v.duration - const Duration(seconds: 10);
    _settings.setVideoPosition(widget.item.path, nearStart || nearEnd ? null : v.position);
  }

  void _onTick() {
    if (!mounted) return;
    final playing = _video.value.isPlaying;
    if (playing != _wasPlaying && widget.active) {
      _wasPlaying = playing;
      // While a video plays, pressing Home turns it into a floating window.
      final size = _video.value.size;
      _media.setAutoPip(playing, width: size.width.round(), height: size.height.round());
    }
    setState(() {});
  }

  @override
  void didUpdateWidget(covariant _VideoPage old) {
    super.didUpdateWidget(old);
    if (old.active != widget.active && _ready) {
      if (widget.active) {
        _video.play();
      } else {
        _video.pause();
        _savePosition();
      }
    }
  }

  @override
  void dispose() {
    _savePosition();
    if (widget.active) _media.setAutoPip(false);
    _resumeHide?.cancel();
    _lifecycle.dispose();
    _video.removeListener(_onTick);
    _video.dispose();
    super.dispose();
  }

  void _setSpeed(double speed) {
    _video.setPlaybackSpeed(speed);
    setState(() => _speed = speed);
  }

  Future<void> _pip() async {
    final size = _video.value.size;
    await _media.setAutoPip(true, width: size.width.round(), height: size.height.round());
    if (!_video.value.isPlaying) _video.play();
    final ok = await _media.enterPip();
    if (!ok && mounted) showSnack(context, 'Picture-in-picture is not available on this phone');
  }

  void _togglePlay() {
    final v = _video.value;
    if (v.isPlaying) {
      _video.pause();
    } else {
      if (v.position >= v.duration) _video.seekTo(Duration.zero);
      _video.play();
    }
  }

  void _seekBy(int seconds) {
    final target = _video.value.position + Duration(seconds: seconds);
    _video.seekTo(target < Duration.zero ? Duration.zero : target);
  }

  void _toggleRotation() {
    final landscape = MediaQuery.orientationOf(context) == Orientation.landscape;
    SystemChrome.setPreferredOrientations(
      landscape
          ? [DeviceOrientation.portraitUp]
          : [DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight],
    );
  }

  @override
  Widget build(BuildContext context) {
    final v = _video.value;
    final inPip = _media.inPip.value;
    final showControls = !inPip && (widget.chrome || !v.isPlaying);
    final total = v.duration.inMilliseconds.toDouble();
    final pos = _scrubbing ? _scrubValue : v.position.inMilliseconds.toDouble().clamp(0, total > 0 ? total : 1).toDouble();

    return GestureDetector(
      onTap: widget.onTap,
      onDoubleTapDown: (d) => _seekBy(d.localPosition.dx < MediaQuery.sizeOf(context).width / 2 ? -10 : 10),
      onDoubleTap: () {},
      child: Stack(
        fit: StackFit.expand,
        children: [
          const ColoredBox(color: Colors.transparent),
          if (_ready)
            Center(child: AspectRatio(aspectRatio: v.aspectRatio, child: VideoPlayer(_video)))
          else if (_error != null)
            Center(child: Text(_error!, style: const TextStyle(color: Colors.white70)))
          else
            const Center(child: CircularProgressIndicator(color: Colors.white)),
          if (_ready)
            IgnorePointer(
              ignoring: !showControls,
              child: AnimatedOpacity(
                opacity: showControls ? 1 : 0,
                duration: const Duration(milliseconds: 200),
                child: Stack(
                  children: [
                    Center(
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _RoundButton(icon: Icons.replay_10_rounded, size: 52, onTap: () => _seekBy(-10)),
                          const SizedBox(width: 28),
                          _RoundButton(
                            icon: v.isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                            size: 76,
                            onTap: _togglePlay,
                          ),
                          const SizedBox(width: 28),
                          _RoundButton(icon: Icons.forward_10_rounded, size: 52, onTap: () => _seekBy(10)),
                        ],
                      ),
                    ),
                    Positioned(
                      left: 16,
                      right: 16,
                      bottom: MediaQuery.paddingOf(context).bottom + 92,
                      child: Row(
                        children: [
                          Text(formatDuration(Duration(milliseconds: pos.round())),
                              style: const TextStyle(color: Colors.white, fontSize: 12, fontFeatures: [FontFeature.tabularFigures()])),
                          Expanded(
                            child: SliderTheme(
                              data: SliderTheme.of(context).copyWith(
                                trackHeight: 3,
                                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
                                overlayShape: const RoundSliderOverlayShape(overlayRadius: 16),
                                activeTrackColor: Colors.white,
                                inactiveTrackColor: Colors.white24,
                                thumbColor: Colors.white,
                              ),
                              child: Slider(
                                value: pos,
                                max: total > 0 ? total : 1,
                                onChangeStart: (x) => setState(() {
                                  _scrubbing = true;
                                  _scrubValue = x;
                                }),
                                onChanged: (x) => setState(() => _scrubValue = x),
                                onChangeEnd: (x) async {
                                  await _video.seekTo(Duration(milliseconds: x.round()));
                                  if (mounted) setState(() => _scrubbing = false);
                                },
                              ),
                            ),
                          ),
                          Text(formatDuration(v.duration),
                              style: const TextStyle(color: Colors.white, fontSize: 12, fontFeatures: [FontFeature.tabularFigures()])),
                          IconButton(
                            icon: Icon(v.volume == 0 ? Icons.volume_off_rounded : Icons.volume_up_rounded, color: Colors.white),
                            onPressed: () => _video.setVolume(v.volume == 0 ? 1 : 0),
                          ),
                          PopupMenuButton<double>(
                            tooltip: 'Speed',
                            initialValue: _speed,
                            onSelected: _setSpeed,
                            itemBuilder: (_) => [
                              for (final sp in const [0.5, 0.75, 1.0, 1.25, 1.5, 2.0])
                                PopupMenuItem(value: sp, child: Text(sp == 1 ? 'Normal' : '${sp}x')),
                            ],
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 6),
                              child: Text(
                                '${_speed == _speed.roundToDouble() ? _speed.toInt() : _speed}x',
                                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
                              ),
                            ),
                          ),
                          if (_media.device.pip)
                            IconButton(
                              icon: const Icon(Icons.picture_in_picture_alt_rounded, color: Colors.white),
                              tooltip: 'Picture-in-picture',
                              onPressed: _pip,
                            ),
                          IconButton(
                            icon: const Icon(Icons.screen_rotation_rounded, color: Colors.white),
                            onPressed: _toggleRotation,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          if (_resumedAt != null && !inPip)
            Positioned(
              top: MediaQuery.paddingOf(context).top + 76,
              left: 0,
              right: 0,
              child: Center(
                child: Material(
                  color: Colors.black.withValues(alpha: 0.65),
                  borderRadius: BorderRadius.circular(24),
                  child: Padding(
                    padding: const EdgeInsets.only(left: 16, right: 4),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text('Resumed at ${formatDuration(_resumedAt!)}', style: const TextStyle(color: Colors.white)),
                        TextButton(
                          onPressed: () {
                            _video.seekTo(Duration.zero);
                            _settings.setVideoPosition(widget.item.path, null);
                            setState(() => _resumedAt = null);
                          },
                          child: const Text('Start over'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _RoundButton extends StatelessWidget {
  const _RoundButton({required this.icon, required this.size, required this.onTap});

  final IconData icon;
  final double size;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.black.withValues(alpha: 0.45),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(
          width: size,
          height: size,
          child: Icon(icon, color: Colors.white, size: size * 0.55),
        ),
      ),
    );
  }
}
