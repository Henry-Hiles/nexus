import "dart:async";

import "package:fast_immutable_collections/fast_immutable_collections.dart";
import "package:flutter_hooks/flutter_hooks.dart";
import "package:hooks_riverpod/hooks_riverpod.dart";
import "package:material_ui/material_ui.dart";
import "package:nexus/helpers/hooks/pusk_list_controller.dart";
import "package:nexus/models/direction.dart";
import "package:nexus/models/room_chat.dart";
import "package:pusk_list/pusk_list.dart";

typedef JumpToEvent = Future<void> Function(int rowId);

final class ChatScroll({
  /// Event row IDs, newest first
  required final IList<int> rows,
  required final PuskListController listController,
  required final ScrollController scrollController,

  /// Whether new events should be shown when at the bottom, rather than
  /// keeping the current ones in place. Off while viewing history, so
  /// loading newer events doesn't skip past them.
  required final bool stickToBottom,

  required final bool atBottom,
  required final int? highlightedEvent,

  required final JumpToEvent jumpToEvent,
  required final Future<void> Function() jumpToBottom,
}) {
  factory use({
    required AsyncValue<RoomChat?> controllerData,
    required Future<void> Function(Direction direction) paginate,
    required Future<void> Function() markRead,
    required ValueNotifier<int?> contextualEvent,
  }) {
    final atBottom = useState(true);
    final highlightedEvent = useState<int?>(null);
    final hookContext = useContext();

    final scrollController = useScrollController();
    final listController = usePuskListController();

    final timeline = controllerData.value?.timeline;
    final rows = useMemoized(
      () => timeline?.reversed.toIList() ?? const IList<int>.empty(),
      [timeline],
    );

    // A jump to an event that isn't loaded yet, done once it is. Opening the
    // chat at an event starts with one.
    final pendingJump = useState<int?>(contextualEvent.value);
    final pendingJumpDone = useRef<Completer<void>?>(null);
    void finishPendingJump() {
      pendingJumpDone.value?.complete();
      pendingJumpDone.value = null;
    }

    useEffect(() {
      final rowId = pendingJump.value;
      if (rowId == null || !rows.contains(rowId)) return null;

      // Once the list is built with the event
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!hookContext.mounted || pendingJump.value != rowId) return;
        pendingJump.value = null;

        if (listController.isAttached) {
          listController.jumpToKey(rowId, alignment: 0.5);
        }
        finishPendingJump();
      });

      return null;
    }, [rows, pendingJump.value]);

    void updateAtBottom() {
      if (!hookContext.mounted || !scrollController.hasClients) return;

      final isAtBottom = scrollController.position.extentBefore <= 0;
      if (isAtBottom != atBottom.value) atBottom.value = isAtBottom;
    }

    useEffect(
      () {
        const loadThreshold = 500.0;

        Future<void> checkPosition() async {
          if (!scrollController.hasClients) return;

          final position = scrollController.position;
          updateAtBottom();

          // contextualEvent updates immediately when jumping, but
          // controllerData is only for the historical timeline once it loads
          final isHistorical =
              contextualEvent.value != null &&
              controllerData.value?.historicalData != null;

          if (position.extentAfter <= loadThreshold) {
            await paginate(.backward);
          } else if (isHistorical && position.extentBefore <= loadThreshold) {
            await paginate(.forward);
          }

          if (!hookContext.mounted || !scrollController.hasClients) return;

          if (!isHistorical && position.extentBefore <= 0) {
            try {
              await markRead();
            } catch (_) {
              // Like when the account closed meanwhile
              if (hookContext.mounted) rethrow;
            }
          }

          if (controllerData.isLoading == false &&
              position.extentBefore <= 0 &&
              controllerData.value?.hasMoreForward == false &&
              isHistorical) {
            contextualEvent.value = null;
          }
        }

        scrollController.addListener(checkPosition);
        WidgetsBinding.instance.addPostFrameCallback((_) => checkPosition());

        return () => scrollController.removeListener(checkPosition);
      },
      [
        scrollController,
        controllerData,
        paginate,
        markRead,
        contextualEvent.value,
      ],
    );

    Future<void> scrollToEvent(int rowId) async {
      if (rows.contains(rowId) && listController.isAttached) {
        await listController.animateToKey(
          rowId,
          alignment: 0.5,
          duration: Durations.extralong1,
          curve: Curves.easeInOut,
        );
        return;
      }

      finishPendingJump();
      final done = pendingJumpDone.value = .new();
      pendingJump.value = rowId;
      if (!(controllerData.value?.timeline.contains(rowId) ?? false)) {
        contextualEvent.value = rowId;
      }
      await done.future;
    }

    return .new(
      rows: rows,
      listController: listController,
      scrollController: scrollController,
      stickToBottom: contextualEvent.value == null,
      atBottom: atBottom.value && contextualEvent.value == null,
      highlightedEvent: highlightedEvent.value,
      jumpToEvent: (int rowId) async {
        highlightedEvent.value = rowId;

        await scrollToEvent(rowId);
        await Future.delayed(Durations.extralong1, () {
          if (hookContext.mounted && highlightedEvent.value == rowId) {
            highlightedEvent.value = null;
          }
        });
      },
      jumpToBottom: () async {
        finishPendingJump();
        pendingJump.value = null;
        contextualEvent.value = null;

        if (!scrollController.hasClients) return;

        await scrollController.animateTo(
          scrollController.position.minScrollExtent,
          duration: Durations.extralong1,
          curve: Curves.easeInOut,
        );
      },
    );
  }
}
