import "dart:math";

import "package:collection/collection.dart";
import "package:flutter_hooks/flutter_hooks.dart";
import "package:hooks_riverpod/hooks_riverpod.dart";
import "package:material_ui/material_ui.dart";
import "package:navigation_rail_m3e/navigation_rail_m3e.dart";
import "package:material_adaptive_sheets/material_adaptive_sheets.dart";
import "package:nexus/helpers/extensions/get_all_child_rooms.dart";
import "package:nexus/widgets/common/account_switcher.dart";
import "package:nexus/widgets/avatars/avatar_or_hash.dart";
import "package:nexus/widgets/rooms/create_room_sheet.dart";
import "package:nexus/widgets/users/start_dm_sheet.dart";
import "package:nexus/widgets/pages/explore.dart";
import "package:nexus/widgets/pages/settings.dart";
import "package:nexus/widgets/rooms/join_sheet.dart";
import "package:nexus/widgets/common/m3e_rail_theme.dart";
import "package:nexus/controllers/key.dart";
import "package:nexus/controllers/spaces.dart";
import "package:nexus/main.dart";

class const SpacesRail({super.key}) extends HookConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final spaces = ref.watch(
      SpacesController.provider.select((async) => async.requireValue),
    );
    final selectedSpaceId = ref.watch(
      KeyController.provider(KeyController.spaceKey)
          .select((async) => async.requireValue),
    );
    final isDesktop = context.isDesktop;

    final dragging = useState(false);
    final dropGap = useState<({int index, double y})?>(null);
    final railKey = useMemoized(GlobalKey.new);
    final avatarKeys = useMemoized(() => <String, GlobalKey>{});
    final draggableSpaces = spaces
        .where((space) => space.room != null)
        .toList();

    void updateDropGap(String spaceId, double y) {
      final rail = railKey.currentContext?.findRenderObject() as RenderBox?;
      if (rail == null) return;

      // Off-screen spaces aren't built, so only ones on screen are used
      final centers = draggableSpaces.indexed
          .map((entry) {
            final box =
                avatarKeys[entry.$2.id]?.currentContext?.findRenderObject()
                    as RenderBox?;
            return box == null
                ? null
                : (
                    index: entry.$1,
                    y: rail
                        .globalToLocal(
                          box.localToGlobal(box.size.center(Offset.zero)),
                        )
                        .dy,
                  );
          })
          .nonNulls
          .toList();
      final from = draggableSpaces.indexWhere((space) => space.id == spaceId);
      final after = centers.lastWhereOrNull((center) => center.y < y);
      final before = centers.firstWhereOrNull((center) => center.y >= y);
      final index = after == null ? before?.index ?? 0 : after.index + 1;

      // Dropping right next to where it already is wouldn't move it
      dropGap.value = index == from || index == from + 1
          ? null
          : (
              index: index,
              y: switch ((after, before)) {
                (final after?, final before?) => (after.y + before.y) / 2,
                (final after?, null) => after.y + 24,
                (null, final before?) => before.y - 24,
                (null, null) => 0,
              },
            );
    }

    void endDrag(DraggableDetails _) {
      dragging.value = false;
      dropGap.value = null;
    }

    return M3ERailTheme(
      tooltips: !dragging.value,
      extensions: [
        NavigationRailM3ETheme(itemCollapsedHeight: 48, itemVerticalGap: 0),
      ],
      builder: (context) => DragTarget<String>(
        onMove: (details) =>
            // The middle of the dragged avatar
            updateDropGap(details.data, details.offset.dy + 14),
        onLeave: (_) => dropGap.value = null,
        onAcceptWithDetails: (details) {
          final gap = dropGap.value;
          dropGap.value = null;
          if (gap != null) {
            ref
                .read(SpacesController.provider.notifier)
                .move(details.data, gap.index)
                .onError(showError);
          }
        },
        builder: (context, _, _) => Stack(
          key: railKey,
          children: [
            Container(
              color: isDesktop
                  ? null
                  : NavigationRailTokensAdapter(context).containerColor,
              padding: .only(top: 16),
              child: NavigationRailM3E(
                background: isDesktop ? Colors.transparent : null,
                type: .alwaysCollapse,
                labelBehavior: .alwaysHide,
                scrollable: true,
                onDestinationSelected: (value) {
                  ref
                      .read(
                        KeyController.provider(KeyController.spaceKey).notifier,
                      )
                      .set(spaces[value].id);
                  ref
                      .read(
                        KeyController.provider(KeyController.roomKey).notifier,
                      )
                      .set(
                        spaces[value].allChildRooms.firstOrNull?.metadata?.id,
                      );
                },
                sections: [
                  .new(
                    destinations: spaces.map((space) {
                      final notifications = space.allChildRooms.fold(
                        0,
                        (sum, room) =>
                            sum + (room.metadata?.unreadNotifications ?? 0),
                      );

                      final avatar = AvatarOrHash(
                        dimension: 28,
                        space.room?.metadata?.avatar,
                        fallback: space.icon == null ? null : Icon(space.icon),
                        space.title,
                      );

                      final feedback = Material(
                        type: .transparency,
                        child: avatar,
                      );
                      final placeholder = Opacity(opacity: 0.3, child: avatar);

                      return NavigationRailM3EDestination(
                        badgeCount: notifications > 0
                            ? notifications
                            : space.allChildRooms.any(
                                (room) => room.metadata?.unreadMessages != 0,
                              )
                            ? 0
                            : null,
                        short: true,
                        icon: space.room == null
                            // Home and DMs always come first, so can't be dragged
                            ? avatar
                            : KeyedSubtree(
                                key: avatarKeys.putIfAbsent(
                                  space.id,
                                  GlobalKey.new,
                                ),
                                // Touch needs a long press, so the rail still scrolls
                                child: isDesktop
                                    ? Draggable(
                                        data: space.id,
                                        feedback: feedback,
                                        childWhenDragging: placeholder,
                                        onDragStarted: () =>
                                            dragging.value = true,
                                        onDragEnd: endDrag,
                                        child: avatar,
                                      )
                                    : LongPressDraggable(
                                        data: space.id,
                                        feedback: feedback,
                                        childWhenDragging: placeholder,
                                        onDragStarted: () =>
                                            dragging.value = true,
                                        onDragEnd: endDrag,
                                        child: avatar,
                                      ),
                              ),
                        label: space.title,
                      );
                    }).toList(),
                  ),
                ],
                selectedIndex: max(
                  0,
                  spaces.indexWhere((space) => space.id == selectedSpaceId),
                ),
                trailingAtBottom: true,
                trailing: Padding(
                  padding: .only(top: 8),
                  child: Column(
                    children: [
                      AdaptiveMenuButton(
                        tooltip: "Add a room",
                        itemBuilder: (_) => <PopupMenuItem>[
                          .new(
                            onTap: () => context.showAdaptiveSheet(
                              (_) => JoinSheet(ref),
                            ),
                            child: const ListTile(
                              title: Text("Join an existing room (or space)"),
                              leading: Icon(Icons.numbers),
                            ),
                          ),
                          .new(
                            onTap: () => context.showAdaptiveSheet(
                              (_) => const CreateRoomSheet(),
                            ),
                            child: const ListTile(
                              title: Text("Create a new room (or space)"),
                              leading: Icon(Icons.add),
                            ),
                          ),
                          .new(
                            onTap: () => context.showAdaptiveSheet(
                              (_) => const StartDmSheet(),
                            ),
                            child: const ListTile(
                              title: Text("Start a direct message"),
                              leading: Icon(Icons.person_add),
                            ),
                          ),
                        ],
                        icon: const Icon(Icons.add),
                      ),
                      const AccountSwitcher(),
                      IconButton(
                        tooltip: "Explore other rooms",
                        onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => const ExplorePage(),
                          ),
                        ),
                        icon: const Icon(Icons.explore),
                      ),
                      IconButton(
                        tooltip: "Open settings",
                        onPressed: () => showDialog(
                          context: context,
                          builder: (_) => SettingsPage(),
                        ),
                        icon: const Icon(Icons.settings),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (dropGap.value case (:final y, index: _))
              Positioned(
                left: 0,
                right: 0,
                top: y - 2,
                child: IgnorePointer(
                  child: Center(
                    child: SizedBox(
                      width: 32,
                      height: 4,
                      child: DecoratedBox(
                        decoration: ShapeDecoration(
                          color: Theme.of(context).colorScheme.primary,
                          shape: const StadiumBorder(),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
