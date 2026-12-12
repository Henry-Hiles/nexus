import "package:flutter_riverpod/flutter_riverpod.dart";
import "package:nexus/controllers/rooms.dart";
import "package:nexus/models/room_call.dart";

/// The call in [roomId]'s default MatrixRTC slot, as gomuks works it out.
class RoomCallController(final String roomId) extends Notifier<RoomCall> {
  @override
  RoomCall build() =>
      ref.watch(
        RoomsController.provider.select((rooms) => rooms[roomId]?.rtc),
      ) ??
      const .new();

  static final provider = NotifierProvider.autoDispose
      .family<RoomCallController, RoomCall, String>(RoomCallController.new);
}
