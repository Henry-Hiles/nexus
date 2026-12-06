import "dart:async";

import "package:m3e_buttons/m3e_buttons.dart";
import "package:material_ui/material_ui.dart";
import "package:flutter_hooks/flutter_hooks.dart";
import "package:hooks_riverpod/hooks_riverpod.dart";
import "package:nexus/controllers/notification_request.dart";
import "package:nexus/controllers/notifications.dart";
import "package:nexus/helpers/extensions/focus_room.dart";
import "package:nexus/helpers/hooks/pusk_list_controller.dart";
import "package:nexus/models/event.dart";
import "package:nexus/models/nav_page.dart";
import "package:nexus/widgets/common/error_dialog.dart";
import "package:nexus/widgets/common/highlight_wrapper.dart";
import "package:nexus/widgets/common/loading.dart";
import "package:nexus/widgets/renderers/event.dart";
import "package:pusk_list/pusk_list.dart";

class const NotificationsList({super.key})
    extends HookConsumerWidget
    implements NavPage {
  @override
  String get title => "Notifications";

  @override
  IconData get icon => Icons.notifications;

  @override
  Null badgeCount(_) => null;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final options = <M3EToggleButtonGroupAction, UnreadType>{
      M3EToggleButtonGroupAction(
        checkedLabel: Text("Mentions"),
        icon: Icon(Icons.alternate_email),
      ): .highlight,
      M3EToggleButtonGroupAction(
        checkedLabel: Text("All Notifications"),
        icon: Icon(Icons.notifications),
      ): .notify,
    };
    final allNotificationsIndex = options.values.toList().indexOf(.notify);

    final initialRequest = useMemoized(
      () => ref.read(NotificationRequestController.provider),
    );
    final unreadTypeIndex = useState(
      initialRequest == null ? 0 : allNotificationsIndex,
    );
    final highlightedId = useState(initialRequest);
    final listController = usePuskListController();
    final scrollController = useScrollController();
    final scrolledTo = useRef<int?>(null);
    final unhighlightTimer = useRef<Timer?>(null);
    useEffect(
      () =>
          () => unhighlightTimer.value?.cancel(),
      [],
    );

    final provider = NotificationsController.provider((
      options.values.toList()[unreadTypeIndex.value],
      null,
    ));
    final notifications = ref.watch(provider);
    final notifier = ref.watch(provider.notifier);

    void consumeRequest() => Future.microtask(
      ref.read(NotificationRequestController.provider.notifier).consume,
    );

    useEffect(() {
      if (initialRequest != null) consumeRequest();
      return null;
    }, []);

    ref.listen(NotificationRequestController.provider, (_, next) {
      if (next == null) return;
      unreadTypeIndex.value = allNotificationsIndex;
      highlightedId.value = next;
      consumeRequest();
    });

    // Retried whenever the notifications change, until the target is loaded
    useEffect(() {
      final target = highlightedId.value;
      if (target == null || scrolledTo.value == target) return null;

      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!context.mounted ||
            highlightedId.value != target ||
            scrolledTo.value == target ||
            !listController.isAttached ||
            listController.indexOfKey(target) == null) {
          return;
        }
        scrolledTo.value = target;

        listController.animateToKey(
          target,
          alignment: 0.5,
          duration: Durations.extralong1,
          curve: Curves.easeInOut,
        );
        unhighlightTimer.value?.cancel();
        unhighlightTimer.value = Timer(Durations.extralong4, () {
          highlightedId.value = null;
          scrolledTo.value = null;
        });
      });

      return null;
    }, [highlightedId.value, notifications.value]);

    useEffect(() {
      Future<void> listener() async {
        if (!scrollController.hasClients || notifications.isLoading) return;

        if (scrollController.position.pixels >=
            scrollController.position.maxScrollExtent) {
          await notifier.loadOlder();
        }
      }

      scrollController.addListener(listener);
      return () => scrollController.removeListener(listener);
    }, [scrollController, notifications]);

    return Stack(
      children: [
        Column(
          children: [
            if (notifications is AsyncLoading && notifications.value != null)
              const LinearProgressIndicator(minHeight: 2),
            Expanded(
              child: switch (notifications) {
                AsyncData(:final value) || AsyncLoading(:final value?) =>
                  value.isEmpty
                      ? Center(
                          child: Text(
                            "No notifications yet",
                            style: Theme.of(context).textTheme.headlineMedium,
                          ),
                        )
                      : PuskList(
                          controller: listController,
                          scrollController: scrollController,
                          itemCount: value.length,
                          itemKey: (index) => value[index].$1,
                          estimatedExtent: 80,
                          padding: const .symmetric(
                            horizontal: 8,
                            vertical: 12,
                          ),
                          reverse: true,
                          itemBuilder: (context, index) {
                            final (rowId, roomId) = value[index];
                            final isHighlighted = rowId == highlightedId.value;

                            return Padding(
                              padding: .only(top: 8),
                              child: HighlightWrapper(
                                InkWell(
                                  onTap: () async {
                                    final navigator = Navigator.of(context);
                                    if (navigator.canPop()) navigator.pop();

                                    await ref.focusRoom(roomId, rowId);
                                  },
                                  child: Padding(
                                    padding: .symmetric(horizontal: 4),
                                    child: IgnorePointer(
                                      child: EventRenderer(
                                        rowId,
                                        roomId: roomId,
                                      ),
                                    ),
                                  ),
                                ),
                                isHighlighted: isHighlighted,
                              ),
                            );
                          },
                        ),
                AsyncLoading() => const Loading(),
                AsyncError(:final error, :final stackTrace) => ErrorDialog(
                  error,
                  stackTrace,
                ),
              },
            ),
          ],
        ),
        Align(
          alignment: .topRight,
          child: Padding(
            padding: .all(16),
            child: M3EToggleButtonGroup(
              selectedIndex: unreadTypeIndex.value,
              onSelectedIndexChanged: (index) =>
                  unreadTypeIndex.value = index ?? unreadTypeIndex.value,
              actions: options.keys.toList(),
            ),
          ),
        ),
      ],
    );
  }
}
