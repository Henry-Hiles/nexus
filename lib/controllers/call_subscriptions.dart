import "package:collection/collection.dart";
import "package:fast_immutable_collections/fast_immutable_collections.dart";
import "package:flutter/foundation.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";
import "package:livekit_client/livekit_client.dart";
import "package:nexus/controllers/call.dart";
import "package:nexus/controllers/call_connection.dart";
import "package:nexus/controllers/client.dart";
import "package:nexus/controllers/room_call.dart";
import "package:nexus/models/room_call.dart";

/// Connections to the SFUs others in the call publish on, besides the user's
/// own, by URL. Members publish on their own homeservers' SFUs, so these only
/// subscribe to their media
/// ([MSC4195](https://github.com/matrix-org/matrix-spec-proposals/pull/4195)).
class CallSubscriptionsController extends Notifier<IMap<String, Room>> {
  /// SFU URLs, which members may write with a trailing slash or without.
  static String _normalize(String url) => url.replaceFirst(RegExp(r"/+$"), "");

  static void _leave(Room room) => Future(() async {
    await room.disconnect();
    await room.dispose();
  }).catchError((Object error) => debugPrint("Couldn't leave an SFU: $error"));

  @override
  IMap<String, Room> build() {
    final roomId = ref.watch(CallController.provider);
    final own = ref.watch(CallConnectionController.provider).value;
    if (roomId == null || own == null) return const .empty();
    final client = ref.read(ClientController.provider.notifier);

    // Including those still connecting, so each SFU is connected to once, as
    // the user's LiveKit identity is the same on all of them
    final rooms = <String, Room>{};
    ref.onDispose(() => rooms.values.forEach(_leave));

    Future<void> connect(String url, CallTransport transport) async {
      final room = Room(
        roomOptions: .new(
          adaptiveStream: true,
          dynacast: true,
          // Sharing the keys the main connection is given
          encryption: own.roomOptions.encryption,
        ),
      );
      rooms[url] = room;
      try {
        await room.connect(
          transport.url,
          await client.subscribeToCall(roomId, transport),
        );
      } catch (error) {
        debugPrint("Couldn't connect to ${transport.url}: $error");
        if (rooms[url] == room) rooms.remove(url);
        _leave(room);
        return;
      }
      if (!ref.mounted || rooms[url] != room) return _leave(room);
      state = rooms.lock;
    }

    ref.listen(
      RoomCallController.provider(roomId).select((call) {
        // Only once the user's own is known, so it's never connected to twice
        final ownUrl = call.members
            .firstWhereOrNull(
              (member) => member.identity == own.localParticipant?.identity,
            )
            ?.transport
            ?.url;
        if (ownUrl == null) return const IMapConst<String, CallTransport>({});
        return IMap.fromEntries(
          call.members
              .map((member) => member.transport)
              .nonNulls
              .map(
                (transport) => MapEntry(_normalize(transport.url), transport),
              )
              .where((entry) => entry.key != _normalize(ownUrl)),
        );
      }),
      (_, transports) {
        final gone = rooms.keys.where((url) => !transports.containsKey(url));
        if (gone.isNotEmpty) {
          for (final url in gone.toList()) {
            _leave(rooms.remove(url)!);
          }
          state = rooms.lock;
        }
        for (final MapEntry(key: url, value: transport) in transports.entries) {
          if (!rooms.containsKey(url)) connect(url, transport);
        }
      },
      fireImmediately: true,
    );

    return rooms.lock;
  }

  static final provider =
      NotifierProvider<CallSubscriptionsController, IMap<String, Room>>(
        CallSubscriptionsController.new,
      );
}
