import "package:flutter_hooks/flutter_hooks.dart";
import "package:material_ui/material_ui.dart";
import "package:hooks_riverpod/hooks_riverpod.dart";
import "package:material_adaptive_sheets/material_adaptive_sheets.dart";
import "package:nexus/controllers/call_subscriptions.dart";
import "package:nexus/controllers/init_complete.dart";
import "package:nexus/controllers/link_request.dart";
import "package:nexus/controllers/share_request.dart";
import "package:nexus/helpers/extensions/open_link_info.dart";
import "package:nexus/helpers/hooks/incoming_calls.dart";
import "package:nexus/main.dart";
import "package:nexus/controllers/selected_room.dart";
import "package:nexus/controllers/notification_request.dart";
import "package:nexus/widgets/common/appbar.dart";
import "package:nexus/widgets/sidebar/sidebar.dart";
import "package:nexus/widgets/common/sync_status_banner.dart";
import "package:nexus/widgets/room_chat/room_chat.dart";
import "package:nexus/widgets/rooms/share_sheet.dart";
import "package:nexus/widgets/common/loading.dart";
import "package:nexus/widgets/common/pane.dart";
import "package:nexus/widgets/room_chat/member_list.dart";

class const ChatPage({super.key}) extends HookConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scaffoldKey = useMemoized(GlobalKey<ScaffoldState>.new);
    final endDrawer = useState<Widget?>(null);
    final initComplete = ref.watch(InitCompleteController.provider);
    final notificationRequest = ref.watch(
      NotificationRequestController.provider,
    );

    // On mobile, open the drawer so the sidebar can show the tapped notification
    useEffect(() {
      if (notificationRequest == null || !initComplete) return null;

      WidgetsBinding.instance.addPostFrameCallback((_) {
        final scaffold = scaffoldKey.currentState;
        if (scaffold != null && scaffold.hasDrawer && !scaffold.isDrawerOpen) {
          scaffold.openDrawer();
        }
      });
      return null;
    }, [notificationRequest, initComplete]);

    final linkRequest = ref.watch(LinkRequestController.provider);

    // Open Matrix links the OS launched Nexus with, once sync has completed
    useEffect(() {
      if (linkRequest == null || !initComplete) return null;

      WidgetsBinding.instance.addPostFrameCallback((_) {
        ref.read(LinkRequestController.provider.notifier).consume();
        navigatorKey.currentState?.popUntil((route) => route.isFirst);
        final scaffoldContext = scaffoldKey.currentContext;
        if (scaffoldContext == null) return;

        ref.openLinkInfo(scaffoldContext, linkRequest).onError(showError);
      });
      return null;
    }, [linkRequest, initComplete]);

    useIncomingCalls(ref);
    // Kept connected wherever the call is shown, to hear everyone
    ref.listen(CallSubscriptionsController.provider, (_, _) {});

    final shareRequest = ref.watch(ShareRequestController.provider);

    useEffect(() {
      if (shareRequest == null || !initComplete) return null;

      WidgetsBinding.instance.addPostFrameCallback((_) {
        ref.read(ShareRequestController.provider.notifier).consume();
        navigatorKey.currentState?.popUntil((route) => route.isFirst);
        scaffoldKey.currentContext?.showAdaptiveSheet(
          (_) => ShareSheet(shareRequest),
        );
      });
      return null;
    }, [shareRequest, initComplete]);

    return LayoutBuilder(
      builder: (context, constraints) {
        final isDesktop = context.isDesktop;
        final showMembersByDefault = constraints.maxWidth > 1000;
        final roomId = ref.watch(SelectedRoomController.provider);

        return PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) scaffoldKey.currentState?.openDrawer();
          },
          child: SafeArea(
            child: Scaffold(
              key: scaffoldKey,
              // Behind the panes
              backgroundColor: isDesktop && initComplete
                  ? Theme.of(context).colorScheme.surfaceContainerLow
                  : null,
              appBar: initComplete ? null : Appbar(),
              body: initComplete
                  ? Padding(
                      padding: isDesktop ? const .all(Pane.spacing) : .zero,
                      child: Row(
                        spacing: Pane.spacing,
                        children: [
                          if (isDesktop) Sidebar(),
                          Expanded(
                            child: RoomChat(
                              key: ValueKey(roomId),
                              roomId: roomId,
                              isDesktop: isDesktop,
                              showMembersByDefault: showMembersByDefault,
                              openEndDrawer: (drawer) {
                                endDrawer.value = drawer;
                                // Only there once rebuilt with it
                                WidgetsBinding.instance.addPostFrameCallback(
                                  (_) =>
                                      scaffoldKey.currentState?.openEndDrawer(),
                                );
                              },
                            ),
                          ),
                        ],
                      ),
                    )
                  : Column(
                      children: [
                        const SyncStatusBanner(),
                        Expanded(
                          child: Center(
                            child: Column(
                              mainAxisSize: .min,
                              children: [Loading(), Text("Syncing...")],
                            ),
                          ),
                        ),
                      ],
                    ),
              drawer: isDesktop || !initComplete ? null : Sidebar(),
              endDrawer:
                  endDrawer.value ??
                  (initComplete && roomId != null && !showMembersByDefault
                      ? MemberList(roomId)
                      : null),
              onEndDrawerChanged: (opened) {
                if (!opened) endDrawer.value = null;
              },
            ),
          ),
        );
      },
    );
  }
}
