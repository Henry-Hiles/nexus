import "package:fast_immutable_collections/fast_immutable_collections.dart";
import "package:flutter_hooks/flutter_hooks.dart";
import "package:material_ui/material_ui.dart";
import "package:nexus/controllers/room_chat.dart";
import "package:nexus/helpers/hooks/chat_scroll.dart";
import "package:nexus/models/event.dart";
import "package:nexus/models/swipe_to_reply.dart";
import "package:nexus/widgets/renderers/event.dart";
import "package:nexus/widgets/common/highlight_wrapper.dart";
import "package:super_sliver_list/super_sliver_list.dart";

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
    final shown = scroll.liveRows.length + scroll.historyRows.length;
    if (rows.length > shown * 2) rows.clear();

    Widget eventRow(int eventRowId, int? previousEventRowId) {
      final highlighted = scroll.highlightedEvent == eventRowId;
      if (rows[eventRowId]
          case (:final previous, highlighted: final wasHighlighted, :final row)
          when previous == previousEventRowId &&
              wasHighlighted == highlighted) {
        return row;
      }

      final row = Padding(
        key: scroll.keyFor(eventRowId),
        // Spacing at the edges, outside events' focus highlight
        padding: .symmetric(horizontal: 4),
        child: HighlightWrapper(
          // To work around an AWFUL SuperSliverList bug
          ConstrainedBox(
            constraints: const .new(minHeight: 0.01),
            child: EventRenderer(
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

    // Built once, outside the typing indicator's animation, so its frames
    // don't rebuild every shown event
    final liveList = SuperSliverList.builder(
      itemCount: scroll.liveRows.length,
      itemBuilder: (_, index) => eventRow(
        scroll.liveRows[index],
        index > 0
            ? scroll.liveRows.getOrNull(index - 1)
            : scroll.historyRows.firstOrNull,
      ),
    );
    final historyList = SuperSliverList.builder(
      key: scroll.centerKey,
      itemCount: scroll.historyRows.length,
      itemBuilder: (_, index) => eventRow(
        scroll.historyRows[index],
        scroll.historyRows.getOrNull(index + 1),
      ),
    );

    return LayoutBuilder(
      builder: (context, constraints) => TweenAnimationBuilder(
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
            center: scroll.centerKey,
            // Offset 0 is the newest event above the padding, so short
            // timelines can't be scrolled past either end
            anchor: (bottomPadding / constraints.maxHeight).clamp(0, 1),
            keyboardDismissBehavior: .onDrag,
            controller: scroll.scrollController,
            slivers: [
              SliverToBoxAdapter(child: SizedBox(height: bottomPadding)),

              liveList,
              historyList,
            ],
          );
        },
      ),
    );
  }
}
