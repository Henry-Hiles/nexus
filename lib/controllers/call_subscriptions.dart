import "package:collection/collection.dart";
import "package:boring_livekit/boring_livekit.dart";
import "package:fast_immutable_collections/fast_immutable_collections.dart";
import "package:flutter/foundation.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";
import "package:nexus/controllers/call.dart";
import "package:nexus/controllers/call_connection.dart";
import "package:nexus/controllers/client.dart";
import "package:nexus/controllers/room_call.dart";
import "package:nexus/models/room_call.dart";

/// Connections to the other SFUs members of the call publish on, by URL
/// (MSC4195).
class CallSubscriptionsController extends Notifier<IMap<String, Room>> {
  /// SFU URLs, which members may write with a trailing slash or without.
  static String _normalize(String url) => url.replaceFirst(RegExp(r"/+$"), "");

  static void _leave(Room room) => room.disconnect().catchError(
    (Object error) => debugPrint("Couldn't leave an SFU: $error"),
  );

  @override
  IMap<String, Room> build() {
    final roomId = ref.watch(CallController.provider);
    final own = ref.watch(CallConnectionController.provider).value;
    if (roomId == null || own == null) return const .empty();
    final client = ref.read(ClientController.provider.notifier);
    // Shared with the main connection, which is given the keys
    final keys = ref.read(CallConnectionController.provider.notifier).keys;

    final rooms = <String, Room>{};
    // Those still connecting, as the identity is the same on all
    final connecting = <String>{};
    IMap<String, CallTransport> wanted = const IMapConst({});
    ref.onDispose(() => rooms.values.forEach(_leave));

    Future<void> connect(String url, CallTransport transport) async {
      connecting.add(url);
      final Room room;
      try {
        final token = await client.subscribeToCall(roomId, transport);
        room = keys == null
            ? await Room.connect(transport.url, token, const .new())
            : await Room.connectEncrypted(
                transport.url,
                token,
                const .new(),
                keys,
              );
      } catch (error) {
        debugPrint("Couldn't connect to ${transport.url}: $error");
        return;
      } finally {
        connecting.remove(url);
      }
      if (!ref.mounted || !wanted.containsKey(url) || rooms.containsKey(url)) {
        return _leave(room);
      }
      rooms[url] = room;
      state = rooms.lock;
    }

    ref.listen(
      RoomCallController.provider(roomId).select((call) {
        // Only once the user's own is known, so it's never connected to twice
        final ownUrl = call.members
            .firstWhereOrNull(
              (member) => member.identity == own.localParticipant.identity,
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
        wanted = transports;
        final gone = rooms.keys.where((url) => !transports.containsKey(url));
        if (gone.isNotEmpty) {
          for (final url in gone.toList()) {
            _leave(rooms.remove(url)!);
          }
          state = rooms.lock;
        }
        for (final MapEntry(key: url, value: transport) in transports.entries) {
          if (!rooms.containsKey(url) && !connecting.contains(url)) {
            connect(url, transport);
          }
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
