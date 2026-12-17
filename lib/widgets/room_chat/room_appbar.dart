import "package:material_ui/material_ui.dart";
import "package:hooks_riverpod/hooks_riverpod.dart";
import "package:material_adaptive_sheets/material_adaptive_sheets.dart";
import "package:nexus/controllers/knock_count.dart";
import "package:nexus/controllers/rooms.dart";
import "package:nexus/widgets/call/call_button.dart";
import "package:nexus/widgets/common/appbar.dart";
import "package:nexus/widgets/avatars/avatar_or_hash.dart";
import "package:nexus/widgets/common/count_badge.dart";
import "package:nexus/widgets/rooms/room_menu_button.dart";
import "package:nexus/widgets/rooms/room_summary_sheet.dart";
import "package:nexus/widgets/rooms/room_title.dart";
import "package:nexus/widgets/sidebar/sidebar.dart";

final class const RoomAppbar({
  required final String? roomId,
  required final bool isDesktop,
  required final void Function() onOpenDrawer,
  final void Function(BuildContext context)? onOpenMemberList,
  final void Function()? onOpenPinnedMessagesList,
  final void Function()? onOpenSearch,
  final void Function()? onOpenThreads,
  super.key,
}) extends ConsumerWidget implements PreferredSizeWidget {
  @override
  Size get preferredSize => AppBar().preferredSize;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final room = roomId == null
        ? null
        : ref.watch(RoomsController.provider.select((value) => value[roomId!]));

    return LayoutBuilder(
      builder: (context, constraints) {
        final showSideActions = isDesktop && constraints.maxWidth >= 500;

        return Appbar(
          onTap: room?.metadata == null
              ? null
              : () => context.showAdaptiveSheet(
                  (context) => RoomSummarySheet(.fromMetadata(room!.metadata!)),
                ),
          leading: isDesktop
              ? room == null
                    ? null
                    : AvatarOrHash(
                        room.metadata?.avatar,
                        room.metadata?.name ?? "Unnamed Room",
                        dimension: 24,
                        fallback: Icon(Icons.numbers),
                      )
              : IconButton(
                  onPressed: onOpenDrawer,
                  tooltip: MaterialLocalizations.of(context)
                      .openAppDrawerTooltip,
                  icon: CountBadge(
                    Sidebar.totalBadgeCount(ref),
                    child: const DrawerButtonIcon(),
                  ),
                ),
          scrolledUnderElevation: 0,
          backgroundColor: isDesktop ? Colors.transparent : null,
          title: room == null
              ? null
              : RoomTitle(
                  room.metadata?.name ?? "Unnamed Room",
                  topic: room.metadata?.topic,
                ),
          actions: .new(switch ((room, roomId)) {
            (final room?, final roomId?) => [
              CallButton(roomId),
              if (showSideActions) ...[
                IconButton(
                  onPressed: onOpenThreads?.call,
                  icon: Icon(Icons.forum),
                  tooltip: "Open threads",
                ),
                IconButton(
                  onPressed: onOpenPinnedMessagesList?.call,
                  icon: Icon(Icons.push_pin),
                  tooltip: "Open pinned messages",
                ),
              ],
              IconButton(
                onPressed: () => onOpenMemberList?.call(context),
                tooltip: "Open member list",
                icon: CountBadge(switch (ref.watch(
                  KnockCountController.provider(roomId),
                )) {
                  0 => null,
                  final count => count,
                }, child: Icon(Icons.people)),
              ),
              RoomMenuButton(
                room,
                onOpenSearch: onOpenSearch,
                onOpenThreads: showSideActions ? null : onOpenThreads,
                onOpenPinnedMessages: showSideActions
                    ? null
                    : onOpenPinnedMessagesList,
              ),
            ],
            _ => [],
          }),
        );
      },
    );
  }
}
