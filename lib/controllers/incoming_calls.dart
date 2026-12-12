import "package:collection/collection.dart";
import "package:fast_immutable_collections/fast_immutable_collections.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";
import "package:nexus/controllers/call.dart";
import "package:nexus/controllers/rooms.dart";
import "package:nexus/models/room_call.dart";

/// Calls ringing for the user, newest first, as only those in DMs ring, and
/// others only notify
/// ([MSC4075](https://github.com/matrix-org/matrix-spec-proposals/pull/4075)).
class IncomingCallsController extends Notifier<IList<CallInvite>> {
  @override
  IList<CallInvite> build() {
    final activeRoom = ref.watch(CallController.provider);
    final dismissed = ref.watch(DismissedCallsController.provider);
    return ref
        .watch(
          RoomsController.provider.select(
            (rooms) =>
                rooms.values.map((room) => room.rtc?.invite).nonNulls.toIList(),
          ),
        )
        .where(
          (invite) =>
              invite.rings &&
              invite.roomId != activeRoom &&
              !dismissed.contains(invite.eventId),
        )
        .sortedBy((invite) => invite.expiresAt)
        .reversed
        .toIList();
  }

  /// Stops [invite] showing here only.
  void dismiss(CallInvite invite) =>
      ref.read(DismissedCallsController.provider.notifier).add(invite.eventId);

  static final provider =
      NotifierProvider<IncomingCallsController, IList<CallInvite>>(
        IncomingCallsController.new,
      );
}

class DismissedCallsController extends Notifier<ISet<String>> {
  @override
  ISet<String> build() => const .empty();

  void add(String eventId) => state = state.add(eventId);

  static final provider =
      NotifierProvider<DismissedCallsController, ISet<String>>(
        DismissedCallsController.new,
      );
}
