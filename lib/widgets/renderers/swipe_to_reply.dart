import "package:flutter/services.dart";
import "package:flutter_hooks/flutter_hooks.dart";
import "package:material_ui/material_ui.dart";
import "package:nexus/models/swipe_to_reply.dart";

class const SwipeToReply(
  final Widget child, {
  required final VoidCallback? onSwipe,
  final SwipeToReplyDirection direction = .right,
  super.key,
}) extends HookWidget {
  static const maxDrag = 64.0;
  static const threshold = 0.75;

  @override
  Widget build(BuildContext context) {
    final controller = useAnimationController(duration: Durations.short4);
    useListenable(controller);

    if (onSwipe == null || direction == .off) return child;

    // Dragging against [direction] pushes the value below 0, where it's clamped
    final sign = direction == .left ? -1 : 1;

    final progress = controller.value;

    return GestureDetector(
      onHorizontalDragUpdate: (details) {
        final previous = controller.value;
        controller.value = previous + sign * details.primaryDelta! / maxDrag;

        if (previous < threshold && controller.value >= threshold) {
          HapticFeedback.lightImpact();
        }
      },
      onHorizontalDragEnd: (_) {
        if (controller.value >= threshold) onSwipe!();
        controller.animateBack(0, curve: Curves.easeOut);
      },
      onHorizontalDragCancel: () =>
          controller.animateBack(0, curve: Curves.easeOut),
      child: Stack(
        alignment: direction == .left ? .centerRight : .centerLeft,
        children: [
          Positioned(
            left: direction == .left ? null : 16,
            right: direction == .left ? 16 : null,
            child: Opacity(
              opacity: (progress / threshold).clamp(0, 1),
              child: Transform.scale(
                scale: progress >= threshold ? 1 : 0.75,
                child: const Icon(Icons.reply),
              ),
            ),
          ),
          Transform.translate(
            offset: .new(sign * progress * maxDrag, 0),
            child: child,
          ),
        ],
      ),
    );
  }
}
