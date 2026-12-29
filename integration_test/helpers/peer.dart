import "dart:async";
import "dart:convert";
import "dart:io";

import "package:collection/collection.dart";

import "matrix_user.dart";

const hasMedia = String.fromEnvironment("NEXUS_E2E_MEDIA") != "";

/// The port e2e.sh serves the Go peer on, starting one for each connection,
/// as the tests run where they can't start other programs, like on iOS.
const peerPort = int.fromEnvironment("NEXUS_E2E_PEER_PORT");

class Peer(final Socket socket, final Stream<Map<String, dynamic>> reported) {
  final events = <Map<String, dynamic>>[];

  static Future<Peer> start(
    String username,
    String password, {
    String server = homeserver,
  }) async {
    final socket = await Socket.connect(InternetAddress.loopbackIPv4, peerPort);
    socket.writeln("$server $username $password");

    final peer = Peer(
      socket,
      utf8.decoder
          .bind(socket)
          .transform(const LineSplitter())
          .map((line) => jsonDecode(line) as Map<String, dynamic>)
          .asBroadcastStream(),
    );
    peer.reported.listen(peer.events.add);
    await peer.waitFor((event) => event["event"] == "ready");
    return peer;
  }

  /// The first event, past or future, that [matches], failing on errors.
  Future<Map<String, dynamic>> waitFor(
    bool Function(Map<String, dynamic> event) matches, {
    Duration timeout = const .new(seconds: 30),
  }) async {
    bool matchesOrFailed(Map<String, dynamic> event) =>
        event["event"] == "error" || matches(event);
    final event =
        events.firstWhereOrNull(matchesOrFailed) ??
        await reported
            .firstWhere(matchesOrFailed)
            .timeout(
              timeout,
              onTimeout: () => throw TimeoutException(
                "The peer didn't report it, only $events",
              ),
            );
    if (event case {"event": "error", "error": final error}) {
      throw StateError("The peer failed: $error");
    }
    return event;
  }

  /// The keys reported so far, then those reported from now on.
  Stream<Map<String, dynamic>> get keys {
    bool isKey(Map<String, dynamic> event) => event["event"] == "key";
    final keys = StreamController<Map<String, dynamic>>();
    events.where(isKey).forEach(keys.add);
    reported.where(isKey).listen(keys.add);
    return keys.stream;
  }

  /// Joins the call in [roomId], returning the member ID, LiveKit identity,
  /// URL and token.
  Future<Map<String, dynamic>> join(String roomId) {
    socket.writeln(jsonEncode({"command": "join", "room_id": roomId}));
    return waitFor((event) => event["event"] == "joined");
  }

  Future<void> leave(String memberId) async {
    socket.writeln(jsonEncode({"command": "leave", "member_id": memberId}));
    await waitFor((event) => event["event"] == "left");
  }
}
