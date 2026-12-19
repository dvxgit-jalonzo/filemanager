import 'dart:async';

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../models/media_item.dart';
import '../services/media_service.dart';
import '../services/settings_service.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';

/// A handle on the right edge of a long list. It shows while scrolling;
/// drag it to jump anywhere, the bottom included, with a bubble that says
/// where you are ([labelFor] gets 0.0 at the top to 1.0 at the bottom).
///
/// Wrap any vertical scroll view: the position comes from its scroll
/// notifications, so no controller is needed.
class FastScroller extends StatefulWidget {
  const FastScroller({
    super.key,
    required this.child,
    this.labelFor,
    this.padding = const EdgeInsets.symmetric(vertical: 8),
  });

  final Widget child;
  final String? Function(double fraction)? labelFor;

  /// Space kept free above and below the handle's track.
  final EdgeInsets padding;

  @override
  State<FastScroller> createState() => _FastScrollerState();
}

class _FastScrollerState extends State<FastScroller> {
  static const _thumbHeight = 52.0; // the round handle
  static const _thumbWidth = 52.0;
  static const _margin = 12.0; // floats off the edge

  ScrollPosition? _position;
  double _fraction = 0;
  bool _visible = false;
  bool _dragging = false;
  Timer? _hide;

  /// Thumbnails are made when the finger rests a moment, not on every
  /// tile it flies past.
  Timer? _rest;

  @override
  void dispose() {
    _hide?.cancel();
    _rest?.cancel();
    if (_dragging) MediaService.instance.fastScrolling.value = false;
    super.dispose();
  }

  /// Only lists worth it: more than about four screens long.
  bool _isLong(ScrollMetrics m) => m.maxScrollExtent > m.viewportDimension * 3;

  bool _onScroll(ScrollNotification n) {
    if (n.depth != 0 || n.metrics.axis != Axis.vertical) return false;
    final context = n.context;
    if (context != null) _position = Scrollable.maybeOf(context)?.position ?? _position;

    final m = n.metrics;
    if (!_isLong(m)) {
      if (_visible) setState(() => _visible = false);
      return false;
    }
    final fraction = m.maxScrollExtent <= 0 ? 0.0 : (m.pixels / m.maxScrollExtent).clamp(0.0, 1.0);
    if (n is ScrollUpdateNotification || n is ScrollStartNotification) {
      _hide?.cancel();
      if (!_dragging) _scheduleHide();
      setState(() {
        _visible = true;
        if (!_dragging) _fraction = fraction;
      });
    }
    return false;
  }

  void _scheduleHide() {
    _hide?.cancel();
    _hide = Timer(const Duration(milliseconds: 1500), () {
      if (mounted && !_dragging) setState(() => _visible = false);
    });
  }

  bool _jumpScheduled = false;

  void _dragTo(double y, double track) {
    final fraction = ((y - _thumbHeight / 2) / track).clamp(0.0, 1.0);
    setState(() => _fraction = fraction);
    final fast = MediaService.instance.fastScrolling;
    fast.value = true;
    _rest?.cancel();
    _rest = Timer(const Duration(milliseconds: 150), () => fast.value = false);
    // A finger moves many times per frame; jump once, at the next frame.
    if (_jumpScheduled) return;
    _jumpScheduled = true;
    WidgetsBinding.instance.scheduleFrameCallback((_) {
      _jumpScheduled = false;
      final position = _position;
      if (!mounted || position == null || !position.hasContentDimensions) return;
      position.jumpTo(_fraction * position.maxScrollExtent);
      // In a lazy list the end is only an estimate until reached: settle
      // on the real end.
      if (_fraction == 1) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (position.hasContentDimensions) position.jumpTo(position.maxScrollExtent);
        });
      }
    });
  }

  void _setDragging(bool dragging) {
    setState(() => _dragging = dragging);
    if (!dragging) {
      _rest?.cancel();
      MediaService.instance.fastScrolling.value = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return NotificationListener<ScrollNotification>(
      onNotification: _onScroll,
      child: Stack(
        children: [
          widget.child,
          Positioned.fill(
            top: widget.padding.top,
            bottom: widget.padding.bottom,
            left: null,
            child: LayoutBuilder(
              builder: (context, box) {
                final track = (box.maxHeight - _thumbHeight).clamp(1.0, double.infinity);
                final top = _fraction * track;
                final label = _dragging ? widget.labelFor?.call(_fraction) : null;
                return IgnorePointer(
                  ignoring: !_visible,
                  child: AnimatedOpacity(
                    opacity: _visible ? 1 : 0,
                    duration: const Duration(milliseconds: 200),
                    child: SizedBox(
                      width: 240,
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          // A faint track while dragging.
                          Positioned(
                            right: _margin + _thumbWidth / 2 - 2,
                            top: _thumbHeight / 2,
                            bottom: _thumbHeight / 2,
                            child: AnimatedOpacity(
                              opacity: _dragging ? 1 : 0,
                              duration: const Duration(milliseconds: 150),
                              child: Container(
                                width: 4,
                                decoration: BoxDecoration(
                                  color: scheme.onSurface.withValues(alpha: 0.10),
                                  borderRadius: BorderRadius.circular(2),
                                ),
                              ),
                            ),
                          ),
                          if (label != null && label.isNotEmpty)
                            Positioned(
                              right: _margin + _thumbWidth + 12,
                              top: top + _thumbHeight / 2 - 24,
                              child: Container(
                                height: 48,
                                padding: const EdgeInsets.symmetric(horizontal: 20),
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  gradient: AppColors.brandGradient,
                                  borderRadius: BorderRadius.circular(24),
                                  boxShadow: [
                                    BoxShadow(color: AppColors.brand.withValues(alpha: 0.4), blurRadius: 14, offset: const Offset(0, 4)),
                                  ],
                                ),
                                child: Text(
                                  label,
                                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16),
                                ),
                              ),
                            ),
                          Positioned(
                            right: _margin,
                            top: top,
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onVerticalDragStart: (d) {
                                _hide?.cancel();
                                _setDragging(true);
                                _dragTo(top + d.localPosition.dy, track);
                              },
                              onVerticalDragUpdate: (d) => _dragTo(_fraction * track + _thumbHeight / 2 + d.delta.dy, track),
                              onVerticalDragEnd: (_) {
                                _setDragging(false);
                                _scheduleHide();
                              },
                              onVerticalDragCancel: () {
                                _setDragging(false);
                                _scheduleHide();
                              },
                              child: AnimatedScale(
                                scale: _dragging ? 1.12 : 1,
                                duration: const Duration(milliseconds: 160),
                                curve: Curves.easeOutBack,
                                child: Container(
                                  width: _thumbWidth,
                                  height: _thumbHeight,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    gradient: AppColors.brandGradient,
                                    border: Border.all(color: Colors.white.withValues(alpha: 0.9), width: 2.5),
                                    boxShadow: [
                                      BoxShadow(
                                        color: AppColors.brand.withValues(alpha: _dragging ? 0.55 : 0.35),
                                        blurRadius: _dragging ? 16 : 10,
                                        offset: const Offset(0, 4),
                                      ),
                                    ],
                                  ),
                                  child: const Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(Icons.keyboard_arrow_up_rounded, size: 20, color: Colors.white),
                                      SizedBox(height: 2),
                                      Icon(Icons.keyboard_arrow_down_rounded, size: 20, color: Colors.white),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// The item at [fraction] of a list, for a scroller label.
T? itemAt<T>(List<T> items, double fraction) =>
    items.isEmpty ? null : items[(fraction * (items.length - 1)).round().clamp(0, items.length - 1)];

/// The scroller bubble for a file list in [sort] order: a letter, a month
/// or a size.
String? sortLabel(MediaItem? m, SortBy sort) {
  if (m == null) return null;
  return switch (sort) {
    SortBy.name => m.name.isEmpty ? null : m.name.substring(0, 1).toUpperCase(),
    SortBy.date => DateFormat.yMMM().format(m.modified),
    SortBy.size => m.isFolder ? m.name.substring(0, 1).toUpperCase() : formatBytes(m.size),
  };
}
