import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// A round check mark that fills with the brand colors and pops when
/// chosen.
class RoundCheck extends StatelessWidget {
  const RoundCheck({super.key, required this.value, this.onChanged, this.size = 26});

  final bool value;
  final ValueChanged<bool>? onChanged;
  final double size;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final check = AnimatedScale(
      scale: value ? 1 : 0.88,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutBack,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: value ? AppColors.brandGradient : null,
          border: value ? null : Border.all(color: scheme.outline.withValues(alpha: 0.7), width: 2),
          boxShadow: value
              ? [BoxShadow(color: AppColors.brand.withValues(alpha: 0.35), blurRadius: 8, offset: const Offset(0, 2))]
              : null,
        ),
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 150),
          transitionBuilder: (child, anim) => ScaleTransition(scale: anim, child: child),
          child: value
              ? Icon(Icons.check_rounded, key: const ValueKey(true), size: size * 0.66, color: Colors.white)
              : const SizedBox.shrink(key: ValueKey(false)),
        ),
      ),
    );
    if (onChanged == null) return check;
    // A bigger tap area than the circle itself.
    return Semantics(
      checked: value,
      button: true,
      child: InkResponse(
        onTap: () => onChanged!(!value),
        radius: size,
        child: Padding(padding: const EdgeInsets.all(10), child: check),
      ),
    );
  }
}
