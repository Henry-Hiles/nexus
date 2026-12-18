import "package:async/async.dart";
import "package:boring_livekit/boring_livekit.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";
import "package:nexus/controllers/call_connection.dart";
import "package:nexus/controllers/call_subscriptions.dart";

/// Whatever happens in the call's rooms, for what shows them to watch, as
/// their participants change in place.
class CallEventsController extends StreamNotifier<RoomEvent> {
  @override
  Stream<RoomEvent> build() => StreamGroup.merge([
    ?ref.watch(CallConnectionController.provider).value?.events(),
    ...ref
        .watch(CallSubscriptionsController.provider)
        .values
        .map((room) => room.events()),
  ]);

  static final provider =
      StreamNotifierProvider<CallEventsController, RoomEvent>(
        CallEventsController.new,
      );
}
