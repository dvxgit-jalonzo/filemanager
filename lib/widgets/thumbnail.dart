import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../models/file_kind.dart';
import '../services/media_service.dart';
import '../utils/format.dart';

/// Shared by the grid tiles and the viewer, so a photo flies between them.
String heroTag(String path) => 'media:$path';

/// A rounded square with a gradient and a white icon, for a kind of file.
class KindIcon extends StatelessWidget {
  const KindIcon(this.kind, {super.key, this.size = 44, this.radius, this.icon});

  final FileKind kind;
  final double size;
  final double? radius;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: kind.gradient,
        borderRadius: BorderRadius.circular(radius ?? size * 0.3),
      ),
      child: Icon(icon ?? kind.icon, color: Colors.white, size: size * 0.52),
    );
  }
}

/// Preview of a file: the picture itself, a video frame, a song's cover
/// art, or a [KindIcon] when there is nothing to show.
class FileThumb extends StatelessWidget {
  const FileThumb({
    super.key,
    required this.path,
    required this.kind,
    this.duration,
    this.radius = 14,
    this.showVideoBadge = true,
    this.iconScale = 0.42,
  });

  final String path;
  final FileKind kind;
  final Duration? duration;
  final double radius;
  final bool showVideoBadge;
  final double iconScale;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: LayoutBuilder(builder: (context, box) {
        final dpr = MediaQuery.devicePixelRatioOf(context);
        final px = ((box.maxWidth.isFinite ? box.maxWidth : 120) * dpr).round().clamp(64, 720);
        final shortest = box.biggest.shortestSide.isFinite ? box.biggest.shortestSide : 48.0;

        Widget fallback() => Container(
              decoration: BoxDecoration(gradient: kind.gradient),
              alignment: Alignment.center,
              child: Icon(kind.icon, color: Colors.white, size: shortest * iconScale),
            );

        final Widget content = switch (kind) {
          // Native thumbnails for photos too: Flutter would decode the whole
          // (often 50 MP) photo first, which ran the app out of memory.
          FileKind.image || FileKind.video || FileKind.audio => _NativeThumb(
              path: path,
              kind: kind,
              size: px > 400 ? 640 : 320,
              fallback: fallback,
            ),
          _ => fallback(),
        };

        return Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(color: Theme.of(context).colorScheme.surfaceContainerHigh),
            content,
            if (kind == FileKind.video && showVideoBadge) _VideoBadge(duration: duration, compact: shortest < 90),
          ],
        );
      }),
    );
  }

  static Widget _fadeIn(BuildContext context, Widget child, int? frame, bool sync) {
    if (sync) return child;
    return AnimatedOpacity(
      opacity: frame == null ? 0 : 1,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOut,
      child: child,
    );
  }
}

class _NativeThumb extends StatefulWidget {
  const _NativeThumb({required this.path, required this.kind, required this.size, required this.fallback});

  final String path;
  final FileKind kind;
  final int size;
  final Widget Function() fallback;

  @override
  State<_NativeThumb> createState() => _NativeThumbState();
}

class _NativeThumbState extends State<_NativeThumb> {
  late ThumbRequest _request;
  late Future<String?> _future;

  void _ask() {
    _request = MediaService.instance.requestThumbnail(widget.path, widget.kind, size: widget.size);
    _future = _request.future;
  }

  @override
  void initState() {
    super.initState();
    _ask();
  }

  @override
  void didUpdateWidget(covariant _NativeThumb old) {
    super.didUpdateWidget(old);
    if (old.path != widget.path || old.size != widget.size) {
      _request.cancel();
      _ask();
    }
  }

  @override
  void dispose() {
    _request.cancel(); // scrolled away before it was made
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<String?>(
      future: _future,
      initialData: _request.ready,
      builder: (context, snap) {
        final thumb = snap.data;
        if (thumb == null) {
          // Audio without art: show the gradient right away. Photo and
          // video: keep the plain background while the thumbnail is made.
          if (widget.kind == FileKind.audio || _request.done || snap.connectionState == ConnectionState.done) {
            return widget.fallback();
          }
          return const SizedBox.shrink();
        }
        return Image.file(
          File(thumb),
          fit: BoxFit.cover,
          gaplessPlayback: true,
          frameBuilder: FileThumb._fadeIn,
          errorBuilder: (_, _, _) => widget.fallback(),
        );
      },
    );
  }
}

class _VideoBadge extends StatelessWidget {
  const _VideoBadge({this.duration, required this.compact});

  final Duration? duration;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: compact ? 4 : 6,
      bottom: compact ? 4 : 6,
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: compact ? 4 : 6, vertical: 2),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.55),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.play_arrow_rounded, color: Colors.white, size: compact ? 12 : 14),
            if (duration != null && duration! > Duration.zero) ...[
              const SizedBox(width: 2),
              Text(
                formatDuration(duration!),
                style: TextStyle(color: Colors.white, fontSize: compact ? 10 : 11, fontWeight: FontWeight.w600),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
