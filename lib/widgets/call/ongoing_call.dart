import "package:hooks_riverpod/hooks_riverpod.dart";
import "package:material_ui/material_ui.dart";
import "package:nexus/controllers/call.dart";
import "package:nexus/controllers/call_connection.dart";
import "package:nexus/controllers/call_events.dart";
import "package:nexus/controllers/room_call.dart";
import "package:nexus/controllers/rooms.dart";
import "package:nexus/helpers/extensions/call_status.dart";
import "package:nexus/helpers/extensions/focus_room.dart";

/// The call the user is in, with its controls, for the sidebar.
class const SidebarCallPanel({super.key}) extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final roomId = ref.watch(CallController.provider);
    final livekit = ref.watch(CallConnectionController.provider).value;
    ref.watch(CallEventsController.provider);
    if (roomId == null) return const SizedBox();

    final roomName = ref.watch(
      RoomsController.provider.select(
        (rooms) => rooms[roomId]?.metadata?.name ?? "Unnamed Room",
      ),
    );
    final memberCount = ref.watch(
      RoomCallController.provider(roomId).select((call) => call.members.length),
    );
    final theme = Theme.of(context);

    return Material(
      color: theme.colorScheme.surfaceContainerHigh,
      child: InkWell(
        onTap: () => ProviderScope.containerOf(context).openRoom(roomId),
        child: Padding(
          padding: const .all(8),
          child: Column(
            mainAxisSize: .min,
            spacing: 8,
            children: [
              ListTile(
                contentPadding: const .symmetric(horizontal: 12),
                leading: Icon(Icons.call, color: theme.colorScheme.primary),
                title: Text(livekit.callStatus ?? "In a call"),
                subtitle: Text(roomName, maxLines: 1, overflow: .ellipsis),
                trailing: Tooltip(
                  message: memberCount == 1
                      ? "1 person"
                      : "$memberCount people",
                  child: Row(
                    mainAxisSize: .min,
                    spacing: 4,
                    children: [
                      const Icon(Icons.group, size: 18),
                      Text("$memberCount"),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Marks [child] as a room with a call going on, if [roomId] is one.
class const OngoingCallBadge(
  final String? roomId, {
  required final Widget child,
  super.key,
}) extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ongoing = switch (roomId) {
      final roomId? => ref.watch(
        RoomCallController.provider(roomId).select((call) => call.isOngoing),
      ),
      null => false,
    };
    if (!ongoing) return child;

    final theme = Theme.of(context);
    return Badge(
      backgroundColor: theme.colorScheme.primary,
      label: Icon(
        Icons.call,
        size: 10,
        semanticLabel: "Call ongoing",
        color: theme.colorScheme.onPrimary,
      ),
      child: child,
    );
  }
}
