import "package:fast_immutable_collections/fast_immutable_collections.dart";
import "package:flutter_hooks/flutter_hooks.dart";
import "package:material_ui/material_ui.dart";
import "package:nexus/controllers/room_chat.dart";
import "package:nexus/helpers/hooks/chat_scroll.dart";
import "package:nexus/models/event.dart";
import "package:nexus/models/swipe_to_reply.dart";
import "package:nexus/widgets/renderers/event.dart";
import "package:nexus/widgets/common/highlight_wrapper.dart";
import "package:pusk_list/pusk_list.dart";

class const ChatTimeline({
  required final ChatParams chat,
  required final ChatScroll scroll,
  required final JumpToEvent jumpToEvent,
  required final IList<PopupMenuEntry> Function(Event) getEventOptions,
  required final double composerHeight,

  /// The typing indicator's height, or zero while it's hidden.
  required final double typingIndicatorHeight,
  final void Function(int rowId)? onSwipe,
  final SwipeToReplyDirection swipeDirection = .right,
  final void Function(String threadRoot)? onOpenThread,
  super.key,
}) extends HookWidget {
  @override
  Widget build(BuildContext context) {
    final latest = useRef(this)..value = this;

    final rows = useMemoized(
      () => <int, ({int? previous, bool highlighted, Widget row})>{},
      [chat, onSwipe == null, swipeDirection, onOpenThread == null],
    );
    if (rows.length > scroll.rows.length * 2) rows.clear();

    Widget eventRow(int eventRowId, int? previousEventRowId) {
      final highlighted = scroll.highlightedEvent == eventRowId;
      if (rows[eventRowId]
          case (:final previous, highlighted: final wasHighlighted, :final row)
          when previous == previousEventRowId &&
              wasHighlighted == highlighted) {
        return row;
      }

      final row = Padding(
        // Spacing at the edges, outside events' focus highlight
        padding: .symmetric(horizontal: 4),
        child: HighlightWrapper(
          EventRenderer(
            eventRowId,
            previousEventRowId: previousEventRowId,
            roomId: chat.roomId,
            jumpToEvent: (rowId) => latest.value.jumpToEvent(rowId),
            onOpenThread: onOpenThread == null
                ? null
                : (threadRoot) => latest.value.onOpenThread?.call(threadRoot),
            getEventOptions: (event) => latest.value.getEventOptions(event),
            onSwipe: onSwipe == null
                ? null
                : () => latest.value.onSwipe?.call(eventRowId),
            swipeDirection: swipeDirection,
            readReceiptsChat: chat,
            threadRoot: chat.threadRoot,
          ),
          isHighlighted: highlighted,
        ),
      );
      rows[eventRowId] = (
        previous: previousEventRowId,
        highlighted: highlighted,
        row: row,
      );
      return row;
    }

    return TweenAnimationBuilder(
      // Makes room for the typing indicator, with a small gap above it, so it
      // doesn't cover messages
      tween: .new(
        end: typingIndicatorHeight == 0 ? 0.0 : typingIndicatorHeight + 4,
      ),
      duration: Durations.medium2,
      curve: Curves.easeInOutCubicEmphasized,
      builder: (context, typingIndicatorGap, _) {
        final bottomPadding = composerHeight + typingIndicatorGap;

        return CustomScrollView(
          reverse: true,
          keyboardDismissBehavior: .onDrag,
          controller: scroll.scrollController,
          slivers: [
            SliverToBoxAdapter(child: SizedBox(height: bottomPadding)),
            PuskSliverList(
              controller: scroll.listController,
              itemCount: scroll.rows.length,
              itemKey: (index) => scroll.rows[index],
              estimatedExtent: 60,
              anchoring: PuskAnchoring(stickToStartEdge: scroll.stickToBottom),
              // Jumps center events in the part the composer doesn't cover
              obscuredInsets: .only(bottom: bottomPadding),
              itemBuilder: (_, index) => eventRow(
                scroll.rows[index],
                scroll.rows.getOrNull(index + 1),
              ),
            ),
          ],
        );
      },
    );
  }
}
