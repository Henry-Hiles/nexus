import "package:fast_immutable_collections/fast_immutable_collections.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";
import "package:nexus/controllers/client.dart";
import "package:nexus/controllers/rooms.dart";
import "package:nexus/models/content/content.dart";
import "package:nexus/models/event.dart";

class MembersController(final String roomId)
    extends AsyncNotifier<ISet<Event>> {
  @override
  Future<ISet<Event>> build() async {
    final room = ref.watch(
      RoomsController.provider.select(
        (rooms) => switch (rooms[roomId]) {
          final room? => (
            members: room.state[EventType.membership.type],
            hasFetchedMembers: room.hasFetchedMembers,
            hasMemberList: room.metadata?.hasMemberList ?? false,
          ),
          null => null,
        },
      ),
    );

    if (room == null) return .new();
    final events = ref.read(RoomsController.provider)[roomId]?.events;

    if (!room.hasFetchedMembers) {
      final fetchedState = await ref
          .read(ClientController.provider.notifier)
          .getRoomState(
            .new(
              roomId: roomId,
              fetchMembers: !room.hasMemberList,
              includeMembers: true,
            ),
          );

      ref
          .read(RoomsController.provider.notifier)
          .addState(roomId, fetchedState, isMembers: true);
    }

    return room.members?.values
            .map((rowId) => events?[rowId])
            .nonNulls
            .toISet() ??
        .new();
  }

  static final provider = AsyncNotifierProvider.autoDispose
      .family<MembersController, ISet<Event>, String>(MembersController.new);
}
