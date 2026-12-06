import "package:desktop_drop/desktop_drop.dart";
import "package:flutter_hooks/flutter_hooks.dart";
import "package:hooks_riverpod/hooks_riverpod.dart";
import "package:material_ui/material_ui.dart";
import "package:nexus/controllers/attachment.dart";
import "package:nexus/controllers/composer_draft.dart";
import "package:nexus/controllers/power_level.dart";
import "package:nexus/controllers/tombstone.dart";
import "package:nexus/main.dart";
import "package:nexus/models/composer_params.dart";
import "package:nexus/widgets/common/pane.dart";

/// Attaches files dropped anywhere on [child] to [composer]'s message.
final class const ChatDropTarget(
  final ComposerParams composer, {
  required final Widget child,

  /// Whether [child] is made of panes, so the overlay is rounded like them.
  final bool isPane = false,
  super.key,
}) extends HookConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final roomId = composer.roomId;
    final canReply =
        ref.watch(TombstoneController.provider(roomId)) == null &&
        ref.watch(
          PowerLevelController.provider(
            .new(eventType: .message, roomId: roomId),
          ),
        );

    // The same attachment as the composer's, so dropped files show there
    final editingEvent = ref.watch(
      ComposerDraftController.provider(composer)
          .select((draft) => draft.isEditing ? draft.relatedEvent : null),
    );
    final attachmentProvider = AttachmentController.provider((
      composer: composer,
      editingRowId: editingEvent,
    ));
    // Only one attachment is supported at a time
    final canAttach =
        canReply && ref.watch(attachmentProvider.select((it) => it == null));
    final isDragging = useState(false);

    final theme = Theme.of(context);

    return DropTarget(
      enable: canAttach,
      onDragEntered: (_) => isDragging.value = true,
      onDragExited: (_) => isDragging.value = false,
      onDragDone: (details) {
        isDragging.value = false;

        final file = details.files
            .where((item) => item is! DropItemDirectory)
            .firstOrNull;
        if (file == null) return;
        ref.read(attachmentProvider.notifier).add(file).onError(showError);
      },
      child: Stack(
        children: [
          child,
          if (isDragging.value)
            Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surface.withValues(alpha: 0.85),
                    borderRadius: isPane ? .circular(Pane.radius) : null,
                  ),
                  child: Center(
                    child: Column(
                      mainAxisSize: .min,
                      spacing: 8,
                      children: [
                        Icon(
                          Icons.upload_file,
                          size: 48,
                          color: theme.colorScheme.primary,
                        ),
                        Text(
                          "Drop to attach",
                          style: theme.textTheme.titleLarge,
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
