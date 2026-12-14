import "package:fast_immutable_collections/fast_immutable_collections.dart";
import "package:hooks_riverpod/hooks_riverpod.dart";
import "package:nexus/controllers/client.dart";
import "package:nexus/controllers/rooms.dart";
import "package:nexus/models/content/content.dart";
import "package:nexus/models/content/pinned_events.dart";

class PinnedIdsController(final String roomId) extends Notifier<IList<String>> {
  @override
  IList<String> build() {
    final content = ref.watch(
      RoomsController.provider.select(
        (rooms) => switch (rooms[roomId]) {
          final room? => switch (room.state[EventType.pinnedEvents.type]?[""]) {
            final rowId? => room.events[rowId]?.content,
            null => null,
          },
          null => null,
        },
      ),
    );

    return switch (content) {
      PinnedEventsContent(:final pinnedEvents) => pinnedEvents,
      _ => .new(),
    };
  }

  Future<void> addPin(String eventId) async =>
      setPinned(.new(pinnedEvents: .new(state.add(eventId))));

  Future<void> removePin(String eventId) async =>
      setPinned(.new(pinnedEvents: .new(state.remove(eventId))));

  Future<void> setPinned(PinnedEventsContent content) => ref
      .read(ClientController.provider.notifier)
      .setState(
        .new(
          roomId: roomId,
          type: EventType.pinnedEvents.type,
          stateKey: "",
          content: content,
        ),
      );

  static final provider = NotifierProvider.family
      .autoDispose<PinnedIdsController, IList<String>, String>(
        PinnedIdsController.new,
      );
}
