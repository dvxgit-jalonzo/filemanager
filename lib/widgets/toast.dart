import 'dart:async';

import 'package:material_ui/material_ui.dart';

/// What a toast is about; sets its icon and color.
enum ToastKind { info, success, trash, error }

/// A small pop-up at the top of the screen that goes away by itself.
/// Unlike a snackbar it never covers the buttons at the bottom; swipe it
/// up to close it sooner. Only one shows at a time.
class Toast {
  Toast._();

  static OverlayEntry? _entry;

  /// Shows [message]. With [action], a button such as Undo is added and
  /// the toast stays a little longer.
  static void show(
    BuildContext context,
    String message, {
    ToastKind kind = ToastKind.info,
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    final overlay = Navigator.maybeOf(context, rootNavigator: true)?.overlay;
    if (overlay == null) return;
    showOn(overlay, message, kind: kind, actionLabel: actionLabel, onAction: onAction);
  }

  /// Like [show], for when the screen that asked may already be gone (take
  /// the overlay before an await).
  static void showOn(
    OverlayState overlay,
    String message, {
    ToastKind kind = ToastKind.info,
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    if (!overlay.mounted) return;
    _remove();
    late final OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => _ToastView(
        message: message,
        kind: kind,
        actionLabel: actionLabel,
        onAction: onAction,
        duration: Duration(milliseconds: onAction == null ? 2600 : 4500),
        onGone: () {
          if (identical(_entry, entry)) _remove();
        },
      ),
    );
    _entry = entry;
    overlay.insert(entry);
  }

  static void _remove() {
    _entry?.remove();
    _entry = null;
  }
}

class _ToastView extends StatefulWidget {
  const _ToastView({
    required this.message,
    required this.kind,
    required this.duration,
    required this.onGone,
    this.actionLabel,
    this.onAction,
  });

  final String message;
  final ToastKind kind;
  final Duration duration;
  final VoidCallback onGone;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  State<_ToastView> createState() => _ToastViewState();
}

class _ToastViewState extends State<_ToastView> with SingleTickerProviderStateMixin {
  late final AnimationController _anim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 320),
    reverseDuration: const Duration(milliseconds: 200),
  )..forward();
  Timer? _timer;
  double _dragUp = 0;

  @override
  void initState() {
    super.initState();
    _timer = Timer(widget.duration, _dismiss);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _anim.dispose();
    super.dispose();
  }

  Future<void> _dismiss() async {
    _timer?.cancel();
    if (!mounted) return;
    await _anim.reverse();
    widget.onGone();
  }

  (IconData, List<Color>) get _look => switch (widget.kind) {
        ToastKind.success => (Icons.check_rounded, const [Color(0xFF34C77B), Color(0xFF1E9E8A)]),
        ToastKind.trash => (Icons.delete_outline_rounded, const [Color(0xFF8E7CFF), Color(0xFF6A52F0)]),
        ToastKind.error => (Icons.priority_high_rounded, const [Color(0xFFFF6B6B), Color(0xFFE0365A)]),
        ToastKind.info => (Icons.info_outline_rounded, const [Color(0xFF5AA9FF), Color(0xFF3B7CF0)]),
      };

  @override
  Widget build(BuildContext context) {
    final (icon, colors) = _look;
    final top = MediaQuery.paddingOf(context).top + 10;
    final curve = CurvedAnimation(parent: _anim, curve: Curves.easeOutBack, reverseCurve: Curves.easeIn);

    return Positioned(
      top: top,
      left: 16,
      right: 16,
      child: Align(
        alignment: Alignment.topCenter,
        child: AnimatedBuilder(
          animation: curve,
          builder: (context, child) => Opacity(
            opacity: _anim.value.clamp(0.0, 1.0),
            child: Transform.translate(
              offset: Offset(0, -24 * (1 - curve.value) - _dragUp),
              child: child,
            ),
          ),
          child: GestureDetector(
            onVerticalDragUpdate: (d) => setState(() => _dragUp = (_dragUp - d.delta.dy).clamp(0, 80)),
            onVerticalDragEnd: (d) {
              if (_dragUp > 20 || d.velocity.pixelsPerSecond.dy < -300) {
                _dismiss();
              } else {
                setState(() => _dragUp = 0);
              }
            },
            child: Material(
              color: const Color(0xF0222335),
              elevation: 8,
              shadowColor: Colors.black54,
              shape: const StadiumBorder(),
              clipBehavior: Clip.antiAlias,
              child: Padding(
                padding: EdgeInsets.fromLTRB(6, 6, widget.actionLabel == null ? 18 : 6, 6),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: LinearGradient(colors: colors, begin: Alignment.topLeft, end: Alignment.bottomRight),
                      ),
                      child: Icon(icon, size: 18, color: Colors.white),
                    ),
                    const SizedBox(width: 10),
                    Flexible(
                      child: Text(
                        widget.message,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w500),
                      ),
                    ),
                    if (widget.actionLabel != null) ...[
                      const SizedBox(width: 8),
                      TextButton(
                        style: TextButton.styleFrom(
                          foregroundColor: const Color(0xFFB3A8FF),
                          backgroundColor: Colors.white.withValues(alpha: 0.08),
                          shape: const StadiumBorder(),
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          minimumSize: const Size(0, 34),
                          textStyle: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        onPressed: () {
                          widget.onAction?.call();
                          _dismiss();
                        },
                        child: Text(widget.actionLabel!),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
