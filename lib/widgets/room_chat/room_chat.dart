import "dart:math";

import "package:fast_immutable_collections/fast_immutable_collections.dart";
import "package:flutter/services.dart";
import "package:material_ui/material_ui.dart";
import "package:flutter_hooks/flutter_hooks.dart";
import "package:hooks_riverpod/hooks_riverpod.dart";
import "package:nexus/widgets/common/empty_state.dart";
import "package:nexus/widgets/common/pane.dart";
import "package:nexus/controllers/call.dart";
import "package:nexus/controllers/client.dart";
import "package:nexus/controllers/client_state.dart";
import "package:nexus/controllers/member_list_opened.dart";
import "package:nexus/controllers/rooms.dart";
import "package:nexus/controllers/room_chat.dart";
import "package:nexus/helpers/hooks/chat_composer.dart";
import "package:nexus/helpers/hooks/chat_scroll.dart";
import "package:nexus/models/event.dart";
import "package:nexus/widgets/call/call_panel.dart";
import "package:nexus/widgets/call/call_preview.dart";
import "package:nexus/widgets/common/vertical_split.dart";
import "package:nexus/widgets/room_chat/pinned_events_drawer.dart";
import "package:nexus/widgets/room_chat/member_list.dart";
import "package:nexus/widgets/room_chat/room_appbar.dart";
import "package:nexus/widgets/room_chat/search_drawer.dart";
import "package:nexus/widgets/common/sync_status_banner.dart";
import "package:nexus/widgets/threads/thread_drawer.dart";
import "package:nexus/widgets/threads/threads_drawer.dart";
import "package:nexus/widgets/room_chat/chat_body.dart";
import "package:nexus/widgets/room_chat/chat_drop_target.dart";
import "package:nexus/models/composer_params.dart";
import "package:nexus/helpers/extensions/build_event_options.dart";
import "package:nexus/controllers/jump_request.dart";
import "package:nexus/main.dart";

final class const RoomChat({
  required final String? roomId,
  required final bool isDesktop,
  required final bool showMembersByDefault,

  /// Opens [drawer] at the end of the app, over everything.
  required final void Function(Widget drawer) openEndDrawer,
  super.key,
}) extends HookConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pendingJump = ref.read(JumpRequestController.provider);
    final contextualEvent = useState<int?>(switch (pendingJump) {
      // Threaded events open their thread instead, leaving the timeline
      (:final roomId, :final rowId)
          when roomId == this.roomId &&
              ref
                      .read(RoomsController.provider)[roomId]
                      ?.events[rowId]
                      ?.threadRoot ==
                  null =>
        rowId,
      _ => null,
    });

    // Set further down, once what it needs is
    final openSearch = useRef<VoidCallback?>(null);

    useEffect(() {
      bool onKey(KeyEvent event) {
        final keyboard = HardwareKeyboard.instance;
        final search = openSearch.value;
        if (event is! KeyDownEvent ||
            event.logicalKey != .keyF ||
            !(keyboard.isControlPressed || keyboard.isMetaPressed) ||
            search == null ||
            !context.mounted ||
            !(ModalRoute.of(context)?.isCurrent ?? true)) {
          return false;
        }

        search();
        return true;
      }

      HardwareKeyboard.instance.addHandler(onKey);
      return () => HardwareKeyboard.instance.removeHandler(onKey);
    }, []);

    final userId = ref.watch(ClientStateController.provider)?.userId;
    final memberListOpened = ref
        .watch(MemberListOpenedController.provider)
        .requireValue;

    const nothing = EmptyState(Icons.forum_outlined, "Nothing to see here...");
    if (userId == null || this.roomId == null) {
      final appBar = RoomAppbar(
        roomId: this.roomId,
        isDesktop: isDesktop,
        onOpenDrawer: Scaffold.of(context).openDrawer,
      );
      return isDesktop
          ? Column(
              children: [
                Padding(
                  padding: const .only(bottom: Pane.spacing),
                  child: Pane(
                    height: appBar.preferredSize.height,
                    child: appBar,
                  ),
                ),
                const SyncStatusBanner(isPane: true),
                const Expanded(child: Pane(child: nothing)),
              ],
            )
          : Scaffold(
              appBar: appBar,
              body: const Column(
                children: [
                  SyncStatusBanner(),
                  Expanded(child: nothing),
                ],
              ),
            );
    }

    final roomId = this.roomId!;
    final composer = ChatComposer.use(ref, (roomId: roomId, threadRoot: null));

    final jumpRowId = ref.watch(
      JumpRequestController.provider.select(
        (request) => request?.roomId == roomId ? request?.rowId : null,
      ),
    );

    final ChatParams chat = (
      roomId: roomId,
      contextualEvent: contextualEvent.value,
      threadRoot: null,
    );
    final controllerProvider = RoomChatController.provider(chat);
    final notifier = ref.watch(controllerProvider.notifier);

    final client = ref.read(ClientController.provider.notifier);
    final inCall = ref.watch(
      CallController.provider.select((callRoom) => callRoom == roomId),
    );

    final controllerData = ref.watch(controllerProvider);

    final scroll = ChatScroll.use(
      controllerData: controllerData,
      paginate: notifier.paginate,
      contextualEvent: contextualEvent,
      markRead: () async {
        final room = ref.read(
          RoomsController.provider.select((rooms) => rooms[roomId]),
        );

        if (room != null) {
          await client.markRead(room);
        }
      },
    );

    late final Future<void> Function(int rowId) jumpToEvent;
    void openThread(String root, {int? event}) => openEndDrawer(
      ThreadDrawer(
        roomId,
        threadRoot: root,
        initialEvent: event,
        jumpToRoomEvent: jumpToEvent,
        userId: userId,
        key: ValueKey((roomId, root, event)),
      ),
    );

    // Threaded events aren't in the timeline, only their thread
    jumpToEvent = (rowId) async {
      final threadRoot = ref
          .read(RoomsController.provider)[roomId]
          ?.events[rowId]
          ?.threadRoot;

      if (threadRoot == null) return scroll.jumpToEvent(rowId);
      openThread(threadRoot, event: rowId);
    };

    useEffect(() {
      if (jumpRowId == null) return null;

      void check() {
        if (!context.mounted) return;

        if (scroll.scrollController.hasClients) {
          jumpToEvent(jumpRowId);
          Future.microtask(
            () => ref.read(JumpRequestController.provider.notifier).consume(),
          );
        } else {
          WidgetsBinding.instance.addPostFrameCallback((_) => check());
        }
      }

      WidgetsBinding.instance.addPostFrameCallback((_) => check());

      return null;
    }, [jumpRowId]);

    IList<PopupMenuEntry> getEventOptions(Event event) =>
        event.buildEventOptions(
          context: context,
          ref: ref,
          roomId: roomId,
          userId: userId,
          onRelation: composer.relate,
          onStartThread: openThread,
        );

    final chatBodyKey = useMemoized(GlobalKey.new);

    final chatColumn = Column(
      children: [
        if (!inCall && !isDesktop) CallPreview(roomId),
        Expanded(
          child: ChatBody(
            key: chatBodyKey,
            chat: chat,
            scroll: scroll,
            jumpToEvent: jumpToEvent,
            getEventOptions: getEventOptions,
            composer: composer,
            onOpenThread: openThread,
            // In its own pane on desktop
            showComposer: !isDesktop,
          ),
        ),
      ],
    );

    final appBar = RoomAppbar(
      roomId: roomId,
      isDesktop: isDesktop,
      onOpenDrawer: Scaffold.of(context).openDrawer,
      onOpenMemberList: (_) {
        if (!showMembersByDefault) return openEndDrawer(MemberList(roomId));

        ref
            .read(MemberListOpenedController.provider.notifier)
            .set(!memberListOpened)
            .onError(showError);
      },
      onOpenPinnedMessagesList: () => openEndDrawer(
        PinnedEventsDrawer(
          roomId,
          getEventOptions: getEventOptions,
          jumpToEvent: jumpToEvent,
        ),
      ),
      onOpenSearch: () => openSearch.value?.call(),
      onOpenThreads: () =>
          openEndDrawer(ThreadsDrawer(roomId, onOpenThread: openThread)),
    );

    openSearch.value = () => openEndDrawer(
      SearchDrawer(
        roomId,
        getEventOptions: getEventOptions,
        jumpToEvent: jumpToEvent,
      ),
    );

    final chatScaffold = Scaffold(
      // In its own pane on desktop
      appBar: isDesktop ? null : appBar,
      // Both in their own panes on desktop
      body: isDesktop
          ? chatColumn
          : Column(
              children: [
                const SyncStatusBanner(),
                Expanded(
                  child: inCall
                      ? VerticalSplit(
                          top: CallPanel(roomId),
                          bottom: chatColumn,
                        )
                      : chatColumn,
                ),
              ],
            ),
    );

    final showMembers = memberListOpened && showMembersByDefault;
    final ComposerParams composerParams = (roomId: roomId, threadRoot: null);
    // Over the composer's pane too
    final chatPane = ChatDropTarget(
      composerParams,
      isPane: true,
      child: LayoutBuilder(
        builder: (context, constraints) => Column(
          spacing: Pane.spacing,
          children: [
            Expanded(child: Pane(child: chatScaffold)),
            // Shaped like a pane itself, and bounded so that its suggestions
            // shrink rather than overflow when the window is short
            ConstrainedBox(
              constraints: .new(
                maxHeight: max(0, constraints.maxHeight - Pane.spacing),
              ),
              child: ChatComposerArea(
                chat: chat,
                composer: composer,
                isPane: true,
              ),
            ),
          ],
        ),
      ),
    );

    return isDesktop
        ? Column(
            spacing: Pane.spacing,
            children: [
              // Over the member list too, as its button toggles it
              Pane(height: appBar.preferredSize.height, child: appBar),
              Expanded(
                child: Row(
                  spacing: Pane.spacing,
                  children: [
                    Expanded(
                      child: Column(
                        children: [
                          const SyncStatusBanner(isPane: true),
                          if (!inCall) CallPreview(roomId, isPane: true),
                          Expanded(
                            child: inCall
                                ? VerticalSplit(
                                    gap: Pane.spacing,
                                    top: Pane(child: CallPanel(roomId)),
                                    bottom: chatPane,
                                  )
                                : chatPane,
                          ),
                        ],
                      ),
                    ),
                    if (showMembers)
                      Pane(
                        width: 304,
                        isDrawer: true,
                        child: MemberList(roomId),
                      ),
                  ],
                ),
              ),
            ],
          )
        : Row(
            children: [
              Expanded(
                child: ChatDropTarget(composerParams, child: chatScaffold),
              ),
              if (showMembers) MemberList(roomId),
            ],
          );
  }
}
