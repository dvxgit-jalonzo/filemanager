import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// A bottom sheet of view settings. It stays open while choosing, so the
/// screen behind shows each change at once. [builder] runs again whenever
/// [listenable] changes.
Future<void> showViewOptions(
  BuildContext context, {
  required String title,
  required IconData icon,
  required Listenable listenable,
  required List<Widget> Function(BuildContext context) builder,
}) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheet) => ListenableBuilder(
      listenable: listenable,
      builder: (sheet, _) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(gradient: AppColors.brandGradient, borderRadius: BorderRadius.circular(13)),
                    child: Icon(icon, color: Colors.white, size: 22),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(title, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                  ),
                  IconButton.filledTonal(
                    onPressed: () => Navigator.pop(sheet),
                    icon: const Icon(Icons.check_rounded),
                    tooltip: 'Done',
                  ),
                ],
              ),
              ...builder(sheet),
            ],
          ),
        ),
      ),
    ),
  );
}

/// A titled part of a view options sheet.
class OptionSection extends StatelessWidget {
  const OptionSection({super.key, required this.title, required this.child});
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 10),
            child: Text(
              title.toUpperCase(),
              style: TextStyle(
                fontSize: 12,
                letterSpacing: 1.1,
                fontWeight: FontWeight.w700,
                color: Theme.of(context).colorScheme.primary,
              ),
            ),
          ),
          child,
        ],
      ),
    );
  }
}

/// One choice in a [ChoiceGrid]: a picture (or icon) and a label.
class Choice<T> {
  const Choice(this.value, this.label, {this.icon, this.picture});
  final T value;
  final String label;
  final IconData? icon;

  /// Drawn instead of [icon]; gets whether this choice is picked.
  final Widget Function(bool selected)? picture;
}

/// Cards in a row; the chosen one fills with the brand gradient.
class ChoiceGrid<T> extends StatelessWidget {
  const ChoiceGrid({super.key, required this.choices, required this.value, required this.onChanged});

  final List<Choice<T>> choices;
  final T value;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      children: [
        for (final (i, c) in choices.indexed) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(
            child: GestureDetector(
              onTap: () => onChanged(c.value),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOut,
                padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
                decoration: BoxDecoration(
                  gradient: c.value == value ? AppColors.brandGradient : null,
                  color: c.value == value ? null : scheme.surfaceContainerHigh,
                  borderRadius: BorderRadius.circular(18),
                  boxShadow: c.value == value
                      ? [BoxShadow(color: AppColors.brand.withValues(alpha: 0.35), blurRadius: 12, offset: const Offset(0, 4))]
                      : null,
                ),
                child: Column(
                  children: [
                    SizedBox(
                      height: 30,
                      child: Center(
                        child: c.picture?.call(c.value == value) ??
                            Icon(c.icon, size: 24, color: c.value == value ? Colors.white : scheme.onSurfaceVariant),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      c.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: c.value == value ? Colors.white : scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// A tiny n×n grid of squares, to picture a grid size.
class GridPicture extends StatelessWidget {
  const GridPicture({super.key, required this.columns, required this.selected});
  final int columns;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final color = selected ? Colors.white : Theme.of(context).colorScheme.onSurfaceVariant.withValues(alpha: 0.7);
    const size = 30.0;
    const gap = 2.0;
    final cell = (size - gap * (columns - 1)) / columns;
    return SizedBox(
      width: size,
      height: size,
      child: Wrap(
        spacing: gap,
        runSpacing: gap,
        children: [
          for (var i = 0; i < columns * columns; i++)
            Container(
              width: cell,
              height: cell,
              decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(columns <= 3 ? 3 : 1.5)),
            ),
        ],
      ),
    );
  }
}

/// A row with a switch, styled to match the sheet.
class OptionSwitch extends StatelessWidget {
  const OptionSwitch({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => onChanged(!value),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 10, 10),
          child: Row(
            children: [
              Icon(icon, color: scheme.primary),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
                    Text(subtitle, style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
                  ],
                ),
              ),
              Switch(value: value, onChanged: onChanged),
            ],
          ),
        ),
      ),
    );
  }
}
