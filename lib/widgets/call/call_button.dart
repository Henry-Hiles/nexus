import "package:hooks_riverpod/hooks_riverpod.dart";
import "package:material_ui/material_ui.dart";
import "package:nexus/controllers/call_connection.dart";
import "package:nexus/controllers/calls_supported.dart";
import "package:nexus/controllers/power_level.dart";
import "package:nexus/controllers/room_call.dart";
import "package:nexus/main.dart";

/// Starts a call in [roomId], for the room's app bar. Ongoing calls are
/// joined from their `CallPreview` instead.
class const CallButton(final String roomId, {super.key})
    extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (:ongoing, :slotOpen) = ref.watch(
      RoomCallController.provider(roomId)
          .select((call) => (ongoing: call.isOngoing, slotOpen: call.slotOpen)),
    );
    if (ongoing) return const SizedBox.shrink();

    // Calls need an open slot, which only some may open, and without an SFU
    // of its own, the homeserver can only join others' calls
    final canStart =
        (slotOpen ||
            ref.watch(
              PowerLevelController.provider(
                .state(eventType: .rtcSlot, roomId: roomId),
              ),
            )) &&
        (ref.watch(CallsSupportedController.provider).value ?? false);
    if (!canStart) return const SizedBox.shrink();

    return IconButton(
      onPressed: () => ref
          .read(CallConnectionController.provider.notifier)
          .join(roomId)
          .onError(showError),
      tooltip: "Start a call",
      icon: const Icon(Icons.call),
    );
  }
}
