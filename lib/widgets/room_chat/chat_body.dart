import "package:fast_immutable_collections/fast_immutable_collections.dart";
import "package:flutter_hooks/flutter_hooks.dart";
import "package:hooks_riverpod/hooks_riverpod.dart";
import "package:material_ui/material_ui.dart";
import "package:measure_size/measure_size.dart";
import "package:nexus/controllers/power_level.dart";
import "package:nexus/controllers/room_chat.dart";
import "package:nexus/controllers/settings.dart";
import "package:nexus/controllers/tombstone.dart";
import "package:nexus/helpers/hooks/chat_composer.dart";
import "package:nexus/helpers/hooks/chat_scroll.dart";
import "package:nexus/main.dart";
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

  /// Whether to show the composer under the timeline, rather than leaving it
  /// to the parent to show as a [ChatComposerArea], e.g. in a pane of its own.
  final bool showComposer = true,
  super.key,
}) extends HookConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final roomId = chat.roomId;

    final composerSize = useState<double>(64);
    final composerHeight = showComposer ? composerSize.value : 8.0;
    final typingIndicatorSize = useState<double>(0);

    final controllerProvider = RoomChatController.provider(chat);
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

    return LayoutBuilder(
      builder: (context, constraints) => Stack(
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
                  composerHeight: composerHeight,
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
            bottom: composerHeight,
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
            bottom: composerHeight,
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
          if (showComposer)
            Positioned(
              bottom: 0,
              left: 0,
              right: 0,
              child: MeasureSize(
                onChange: (size) => composerSize.value = size.height,
                // Bounded so that its suggestions shrink rather than overflow
                // when the screen is short
                child: ConstrainedBox(
                  constraints: .new(maxHeight: constraints.maxHeight),
                  child: ChatComposerArea(chat: chat, composer: composer),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// The composer for [chat], or why there isn't one if the room was replaced.
class const ChatComposerArea({
  required final ChatParams chat,
  required final ChatComposer composer,

  /// Whether it's a pane of its own, rather than under the timeline.
  final bool isPane = false,
  super.key,
}) extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final roomId = chat.roomId;
    final repliedEventRowId = composer.repliedEventRowId;
    final notifier = ref.watch(RoomChatController.provider(chat).notifier);
    final tombstone = ref.watch(TombstoneController.provider(roomId));

    return switch (tombstone) {
      final tombstone? => TombstoneBanner(tombstone),
      null => Composer(
        roomId,
        threadRoot: chat.threadRoot,
        node: composer.node,
        isPane: isPane,
        onSend: (text, {required shouldMention}) => notifier
            .send(
              text,
              relationType: composer.relationType,
              shouldMention: shouldMention,
              relatedEventRowId: composer.relatedEvent,
            )
            .onError(showError),
        onSendSticker: (shortcode, image, {required shouldMention}) => notifier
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
        onSendLocation: (location, {required shouldMention}) => notifier
            .sendLocation(
              location,
              shouldMention: shouldMention,
              repliedEventRowId: repliedEventRowId,
            )
            .onError(showError),
        onSendBotCommand: (draft) => notifier
            .sendBotCommand(draft, repliedEventRowId: repliedEventRowId)
            .onError(showError),
      ),
    };
  }
}
