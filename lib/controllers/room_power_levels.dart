import "package:fast_immutable_collections/fast_immutable_collections.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";
import "package:nexus/controllers/rooms.dart";
import "package:nexus/helpers/extensions/room_version_at_least.dart";
import "package:nexus/models/content/content.dart";
import "package:nexus/models/content/create.dart";
import "package:nexus/models/content/power_levels.dart";
import "package:nexus/models/event.dart";
import "package:nexus/models/room_power_levels.dart";

class RoomPowerLevelsController(final String roomId)
    extends Notifier<RoomPowerLevels> {
  @override
  RoomPowerLevels build() {
    Event? stateEvent(EventType type) => ref.watch(
      RoomsController.provider.select(
        (rooms) => switch (rooms[roomId]) {
          final room? => switch (room.state[type.type]?[""]) {
            final rowId? => room.events[rowId],
            null => null,
          },
          null => null,
        },
      ),
    );

    final createEvent = stateEvent(.create);
    final create = switch (createEvent?.content) {
      final CreateContent content => content,
      _ => null,
    };
    // Creators only outrank everyone from room version 12, earlier ones just have a power level
    final creatorsPrivileged = (create?.roomVersion).versionAtLeast(12);

    return .new(
      content: switch (stateEvent(.powerLevels)?.content) {
        final PowerLevelsContent content => content,
        // Until there are power levels, creators have 100
        _ => .new(
          users: switch (createEvent) {
            final createEvent? when !creatorsPrivileged => .new({
              createEvent.sender: 100,
            }),
            _ => const .empty(),
          },
        ),
      },
      creators: switch (createEvent) {
        final createEvent? when creatorsPrivileged =>
          (create?.additionalCreatorIds ?? const .empty())
              .add(createEvent.sender)
              .toISet(),
        _ => const .empty(),
      },
    );
  }

  static final provider = NotifierProvider.autoDispose
      .family<RoomPowerLevelsController, RoomPowerLevels, String>(
        RoomPowerLevelsController.new,
      );
}
