import "package:flutter_hooks/flutter_hooks.dart";
import "package:material_ui/material_ui.dart";

/// [top] above [bottom], with a handle between them that can be dragged to
/// change how much of the height [top] takes.
class const VerticalSplit({
  required final Widget top,
  required final Widget bottom,
  final double initialFraction = 1 / 3,

  /// The space between [top] and [bottom], which the handle sits in.
  final double gap = 0,
  super.key,
}) extends HookWidget {
  @override
  Widget build(BuildContext context) {
    final fraction = useState(initialFraction);
    final theme = Theme.of(context);

    return LayoutBuilder(
      builder: (context, constraints) {
        final split = constraints.maxHeight * fraction.value;
        return Stack(
          children: [
            Column(
              spacing: gap,
              children: [
                SizedBox(height: split, child: top),
                Expanded(child: bottom),
              ],
            ),
            Positioned(
              top: split + gap / 2 - 8,
              left: 0,
              right: 0,
              height: 16,
              child: MouseRegion(
                cursor: SystemMouseCursors.resizeRow,
                child: GestureDetector(
                  behavior: .opaque,
                  onVerticalDragUpdate: (details) => fraction.value =
                      (fraction.value +
                              details.delta.dy / constraints.maxHeight)
                          .clamp(0.2, 0.8),
                  child: Center(
                    child: Container(
                      width: 32,
                      height: 4,
                      decoration: BoxDecoration(
                        color: theme.colorScheme.onSurfaceVariant.withValues(
                          alpha: 0.4,
                        ),
                        borderRadius: .circular(2),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
