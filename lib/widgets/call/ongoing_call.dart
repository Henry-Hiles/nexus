import "package:flutter_hooks/flutter_hooks.dart";
import "package:hooks_riverpod/hooks_riverpod.dart";
import "package:material_ui/material_ui.dart";
import "package:nexus/controllers/call.dart";
import "package:nexus/controllers/call_connection.dart";
import "package:nexus/controllers/room_call.dart";
import "package:nexus/controllers/rooms.dart";
import "package:nexus/helpers/extensions/call_status.dart";
import "package:nexus/helpers/extensions/focus_room.dart";
import "package:nexus/widgets/call/call_controls.dart";

/// The call the user is in, with its controls, for the sidebar.
class const SidebarCallPanel({super.key}) extends HookConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final roomId = ref.watch(CallController.provider);
    final livekit = ref.watch(CallConnectionController.provider).value;
    useListenable(livekit);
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
      child: Padding(
        padding: const .all(8),
        child: Column(
          mainAxisSize: .min,
          spacing: 8,
          children: [
            ListTile(
              shape: RoundedRectangleBorder(borderRadius: .circular(12)),
              contentPadding: const .symmetric(horizontal: 12),
              leading: Icon(Icons.call, color: theme.colorScheme.primary),
              title: Text(livekit.callStatus ?? "In a call"),
              subtitle: Text(roomName, maxLines: 1, overflow: .ellipsis),
              trailing: Tooltip(
                message: memberCount == 1 ? "1 person" : "$memberCount people",
                child: Row(
                  mainAxisSize: .min,
                  spacing: 4,
                  children: [
                    const Icon(Icons.group, size: 18),
                    Text("$memberCount"),
                  ],
                ),
              ),
              onTap: () => ProviderScope.containerOf(context).openRoom(roomId),
            ),
            if (livekit?.localParticipant case final local?)
              Padding(
                padding: const .only(bottom: 4),
                child: CallControls(local),
              ),
          ],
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
