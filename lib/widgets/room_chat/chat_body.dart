import "package:desktop_drop/desktop_drop.dart";
import "package:fast_immutable_collections/fast_immutable_collections.dart";
import "package:flutter_hooks/flutter_hooks.dart";
import "package:hooks_riverpod/hooks_riverpod.dart";
import "package:material_ui/material_ui.dart";
import "package:measure_size/measure_size.dart";
import "package:nexus/controllers/attachment.dart";
import "package:nexus/controllers/composer_draft.dart";
import "package:nexus/controllers/power_level.dart";
import "package:nexus/controllers/room_chat.dart";
import "package:nexus/controllers/settings.dart";
import "package:nexus/controllers/tombstone.dart";
import "package:nexus/helpers/hooks/chat_composer.dart";
import "package:nexus/helpers/hooks/chat_scroll.dart";
import "package:nexus/main.dart";
import "package:nexus/models/composer_params.dart";
import "package:nexus/models/event.dart";
import "package:nexus/widgets/composer/composer.dart";
import "package:nexus/widgets/composer/typing_indicator.dart";
import "package:nexus/widgets/common/error_dialog.dart";
import "package:nexus/widgets/common/loading.dart";
import "package:nexus/widgets/room_chat/chat_timeline.dart";
import "package:nexus/widgets/room_chat/tombstone_banner.dart";

final class const ChatBody({
  required final ChatParams chat,
  required final ChatScroll scroll,
  required final JumpToEvent jumpToEvent,
  required final IList<PopupMenuEntry> Function(Event event) getEventOptions,
  required final ChatComposer composer,
  final void Function(String threadRoot)? onOpenThread,
  super.key,
}) extends HookConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final roomId = chat.roomId;
    final repliedEventRowId = composer.repliedEventRowId;

    final composerSize = useState<double>(64);
    final typingIndicatorSize = useState<double>(0);

    final controllerProvider = RoomChatController.provider(chat);
    final notifier = ref.watch(controllerProvider.notifier);
    final controllerData = ref.watch(controllerProvider);

    final swipeToReply = ref.watch(
      SettingsController.provider.select(
        (settings) => settings.value?.swipeToReply ?? .off,
      ),
    );
    final tombstone = ref.watch(TombstoneController.provider(roomId));
    final canReply =
        tombstone == null &&
        ref.watch(
          PowerLevelController.provider(
            .new(eventType: .message, roomId: roomId),
          ),
        );

    // The same attachment as the composer's, so dropped files show there
    final ComposerParams composerParams = (
      roomId: roomId,
      threadRoot: chat.threadRoot,
    );
    final editingEvent = ref.watch(
      ComposerDraftController.provider(composerParams)
          .select((draft) => draft.isEditing ? draft.relatedEvent : null),
    );
    final attachmentProvider = AttachmentController.provider((
      composer: composerParams,
      editingRowId: editingEvent,
    ));
    // Only one attachment is supported at a time
    final canAttach =
        canReply && ref.watch(attachmentProvider.select((it) => it == null));
    final isDragging = useState(false);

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
          Positioned.fill(
            child: Padding(
              padding: .symmetric(horizontal: 4),
              child: switch (controllerData) {
                AsyncLoading(value: _?) || AsyncData(value: _) => ChatTimeline(
                  scroll: scroll,
                  jumpToEvent: jumpToEvent,
                  chat: chat,
                  getEventOptions: getEventOptions,
                  onSwipe: swipeToReply != .off && canReply
                      ? (rowId) => composer.relate(rowId, .reply)
                      : null,
                  swipeDirection: swipeToReply,
                  onOpenThread: onOpenThread,
                  composerHeight: composerSize.value,
                  typingIndicatorHeight: typingIndicatorSize.value,
                ),
                AsyncLoading _ => Loading(),
                AsyncError(:final error, :final stackTrace) => ErrorDialog(
                  error,
                  stackTrace,
                ),
              },
            ),
          ),
          AnimatedPositioned(
            duration: Durations.short4,
            bottom: composerSize.value,
            left: 12,
            // Leaves room for the jump to bottom button when it's shown
            right: scroll.atBottom ? 12 : 72,
            child: MeasureSize(
              onChange: (size) => typingIndicatorSize.value = size.height,
              child: TypingIndicator(roomId),
            ),
          ),
          Positioned(
            right: 16,
            bottom: composerSize.value,
            child: IgnorePointer(
              ignoring: scroll.atBottom,
              child: AnimatedOpacity(
                opacity: scroll.atBottom ? 0 : 1,
                duration: Durations.short4,
                child: FloatingActionButton.small(
                  onPressed: scroll.jumpToBottom,
                  child: const Icon(Icons.keyboard_arrow_down),
                ),
              ),
            ),
          ),
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            child: MeasureSize(
              onChange: (size) => composerSize.value = size.height,
              child: switch (tombstone) {
                final tombstone? => TombstoneBanner(tombstone),
                null => Composer(
                  roomId,
                  threadRoot: chat.threadRoot,
                  node: composer.node,
                  onSend: (text, {required shouldMention, required tags}) =>
                      notifier
                          .send(
                            text,
                            tags: tags,
                            relationType: composer.relationType,
                            shouldMention: shouldMention,
                            relatedEventRowId: composer.relatedEvent,
                          )
                          .onError(showError),
                  onSendSticker: (shortcode, image, {required shouldMention}) =>
                      notifier
                          .sendSticker(
                            shortcode,
                            image,
                            shouldMention: shouldMention,
                            repliedEventRowId: repliedEventRowId,
                          )
                          .onError(showError),
                  onSendPoll: (poll, {required shouldMention}) => notifier
                      .sendPoll(
                        poll,
                        shouldMention: shouldMention,
                        repliedEventRowId: repliedEventRowId,
                      )
                      .onError(showError),
                  onSendLocation: (location, {required shouldMention}) =>
                      notifier
                          .sendLocation(
                            location,
                            shouldMention: shouldMention,
                            repliedEventRowId: repliedEventRowId,
                          )
                          .onError(showError),
                  onSendBotCommand: (draft) => notifier
                      .sendBotCommand(
                        draft,
                        repliedEventRowId: repliedEventRowId,
                      )
                      .onError(showError),
                ),
              },
            ),
          ),
          if (isDragging.value)
            Positioned.fill(
              child: IgnorePointer(
                child: ColoredBox(
                  color: Theme.of(context).colorScheme.surface
                      .withValues(alpha: 0.85),
                  child: Center(
                    child: Column(
                      mainAxisSize: .min,
                      spacing: 8,
                      children: [
                        Icon(
                          Icons.upload_file,
                          size: 48,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                        Text(
                          "Drop to attach",
                          style: Theme.of(context).textTheme.titleLarge,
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
