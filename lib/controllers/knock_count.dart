import "package:flutter_riverpod/flutter_riverpod.dart";
import "package:nexus/controllers/power_level.dart";
import "package:nexus/controllers/rooms.dart";
import "package:nexus/models/content/content.dart";
import "package:nexus/models/content/membership.dart";

/// How many knocks in a room are waiting on the user, or 0 if they can't accept knocks.
/// Counts from the state already synced rather than fetching the member list.
class KnockCountController(final String roomId) extends Notifier<int> {
  @override
  int build() {
    final canAccept = ref.watch(
      PowerLevelController.provider(
        .membershipAction(action: .invite, roomId: roomId, targetUser: ""),
      ),
    );
    if (!canAccept) return 0;

    final members = ref.watch(
      RoomsController.provider.select(
        (rooms) => rooms[roomId]?.state[EventType.membership.type],
      ),
    );
    final events = ref.read(RoomsController.provider)[roomId]?.events;

    return (members?.values ?? const [])
        .where(
          (rowId) => switch (events?[rowId]?.content) {
            MembershipContent(status: .knock) => true,
            _ => false,
          },
        )
        .length;
  }

  static final provider = NotifierProvider.autoDispose
      .family<KnockCountController, int, String>(KnockCountController.new);
}
