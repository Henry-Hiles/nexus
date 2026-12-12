import "dart:convert";

import "package:fast_immutable_collections/fast_immutable_collections.dart";
import "package:http/http.dart" as http;

const homeserver = String.fromEnvironment("NEXUS_E2E_HOMESERVER");

/// Another homeserver, federating with [homeserver], for calls that span both.
const remoteHomeserver = String.fromEnvironment("NEXUS_E2E_REMOTE_HOMESERVER");

/// A user acting over the client-server API directly, as a control for the
/// tests: it doesn't go through gomuks or any other Nexus code, so it sets
/// things up and checks the server's side independently of what's being
/// tested. That includes Nexus' models, so the JSON it sends is written out
/// here rather than built the way Nexus builds it.
class const MatrixUser(
  final String userId,
  final String accessToken, {
  final String server = homeserver,
}) {
  static Future<MatrixUser> login(
    String username,
    String password, {
    String server = homeserver,
  }) async {
    final json = await request(
      "POST",
      "/_matrix/client/v3/login",
      server: server,
      body: {
        "type": "m.login.password",
        "identifier": {"type": "m.id.user", "user": username},
        "password": password,
      },
    );
    return MatrixUser(json["user_id"], json["access_token"], server: server);
  }

  static Future<Map<String, dynamic>> request(
    String method,
    String path, {
    String? accessToken,
    Object? body,
    String server = homeserver,
  }) async {
    final httpRequest = http.Request(method, Uri.parse(server).resolve(path))
      ..headers.addAll({
        "Content-Type": "application/json",
        if (accessToken != null) "Authorization": "Bearer $accessToken",
      });
    if (method != "GET") httpRequest.body = jsonEncode(body ?? {});
    final response = await http.Response.fromStream(await httpRequest.send());

    if (response.statusCode == 429) {
      final retryAfter = jsonDecode(response.body)["retry_after_ms"] ?? 1000;
      await Future.delayed(.new(milliseconds: retryAfter));
      return request(
        method,
        path,
        accessToken: accessToken,
        body: body,
        server: server,
      );
    }
    if (response.statusCode >= 300) {
      throw StateError(
        "$method $path failed with ${response.statusCode}: ${response.body}",
      );
    }
    return jsonDecode(response.body);
  }

  Future<String> createRoom(String name, {bool encrypted = false}) async =>
      (await request(
        "POST",
        "/_matrix/client/v3/createRoom",
        accessToken: accessToken,
        server: server,
        body: {
          "name": name,
          "preset": "private_chat",
          if (encrypted)
            "initial_state": [
              {
                "type": "m.room.encryption",
                "state_key": "",
                "content": {"algorithm": "m.megolm.v1.aes-sha2"},
              },
            ],
        },
      ))["room_id"];

  /// Creates a DM with [userId], who's invited to it. Like DMs from other
  /// clients, it has no name, which gomuks takes as a sign it is one, and
  /// both are admins.
  Future<String> createDm(String userId) async => (await request(
    "POST",
    "/_matrix/client/v3/createRoom",
    accessToken: accessToken,
    server: server,
    body: {
      "preset": "trusted_private_chat",
      "is_direct": true,
      "invite": [userId],
    },
  ))["room_id"];

  Future<void> invite(String roomId, String userId) => request(
    "POST",
    "/_matrix/client/v3/rooms/${Uri.encodeComponent(roomId)}/invite",
    accessToken: accessToken,
    server: server,
    body: {"user_id": userId},
  );

  Future<void> join(String roomId) => request(
    "POST",
    "/_matrix/client/v3/join/${Uri.encodeComponent(roomId)}",
    accessToken: accessToken,
    server: server,
  );

  Future<void> logout() =>
      request("POST", "/_matrix/client/v3/logout", accessToken: accessToken);

  Future<String> sendEvent(
    String roomId,
    String type,
    Map<String, Object> content,
  ) async => (await request(
    "PUT",
    "/_matrix/client/v3/rooms/${Uri.encodeComponent(roomId)}/send/$type/"
        "${DateTime.now().microsecondsSinceEpoch}",
    accessToken: accessToken,
    server: server,
    body: content,
  ))["event_id"];

  /// Sends an MSC4354 sticky event, which stays sticky for [sticky].
  Future<String> sendSticky(
    String roomId,
    String type,
    Map<String, Object?> content, {
    Duration sticky = const .new(hours: 1),
  }) async => (await request(
    "PUT",
    "/_matrix/client/v3/rooms/${Uri.encodeComponent(roomId)}/send/$type/"
        "${DateTime.now().microsecondsSinceEpoch}"
        "?org.matrix.msc4354.sticky_duration_ms=${sticky.inMilliseconds}",
    accessToken: accessToken,
    server: server,
    body: content,
  ))["event_id"];

  Future<String> setState(
    String roomId,
    String type,
    String stateKey,
    Map<String, Object?> content,
  ) async => (await request(
    "PUT",
    "/_matrix/client/v3/rooms/${Uri.encodeComponent(roomId)}/state/$type/"
        "${Uri.encodeComponent(stateKey)}",
    accessToken: accessToken,
    server: server,
    body: content,
  ))["event_id"];

  Future<Map<String, dynamic>> state(
    String roomId,
    String type,
    String stateKey,
  ) => request(
    "GET",
    "/_matrix/client/v3/rooms/${Uri.encodeComponent(roomId)}/state/$type/"
        "${Uri.encodeComponent(stateKey)}",
    accessToken: accessToken,
    server: server,
  );

  /// A token for the homeserver's LiveKit SFU, for the call in [roomId]'s
  /// default slot as [memberId] (MSC4195).
  Future<String> livekitToken(
    String roomId,
    String memberId,
    String url,
  ) async => (await request(
    "POST",
    "/_matrix/client/v1/rtc/livekit/get_token",
    accessToken: accessToken,
    server: server,
    body: {
      "url": url,
      "room_id": roomId,
      "slot_id": "m.call#room",
      "member_id": memberId,
    },
  ))["jwt"];

  /// Syncs until [roomId] has an event [matches] finds, in its timeline or
  /// its sticky events, returning it. Fails after 30 seconds.
  Future<Map<String, dynamic>> awaitEvent(
    String roomId,
    bool Function(Map<String, dynamic> event) matches,
  ) async {
    final deadline = DateTime.now().add(const .new(seconds: 30));
    String? since;
    final seen = <Map<String, dynamic>>[];
    while (DateTime.now().isBefore(deadline)) {
      final json = await request(
        "GET",
        "/_matrix/client/v3/sync?timeout=2000"
            "${since == null ? "" : "&since=$since"}",
        accessToken: accessToken,
        server: server,
      );
      since = json["next_batch"];
      final room = json["rooms"]?["join"]?[roomId];
      final events = [
        ...?(room?["timeline"]?["events"] as List?),
        ...?(room?["msc4354_sticky"]?["events"] as List?),
      ].cast<Map<String, dynamic>>();
      seen.addAll(events);
      if (events.where(matches).firstOrNull case final event?) return event;
    }
    throw StateError(
      "No matching event in $roomId, saw: ${seen.map((event) => event["type"]).toList()}",
    );
  }

  /// Sends a text message. With [threadRoot] it's a reply in that thread, and
  /// otherwise with [replyTo] it's a reply to that event.
  Future<String> send(
    String roomId,
    String body, {
    String? threadRoot,
    String? replyTo,
  }) => sendEvent(roomId, "m.room.message", {
    "msgtype": "m.text",
    "body": body,
    "m.relates_to": ?switch ((threadRoot, replyTo)) {
      (final threadRoot?, _) => {
        "rel_type": "m.thread",
        "event_id": threadRoot,
        "is_falling_back": true,
        "m.in_reply_to": {"event_id": threadRoot},
      },
      (null, final replyTo?) => {
        "m.in_reply_to": {"event_id": replyTo},
      },
      (null, null) => null,
    },
  });

  /// Sends [rootBody], then [replies] in a thread from it, oldest first.
  Future<({String rootId, IList<String> replyIds})> sendThread(
    String roomId,
    String rootBody,
    IList<String> replies,
  ) async {
    final rootId = await send(roomId, rootBody);
    // One at a time, so they're in order (oops earlier tests weren't reproducable)
    final replyIds = await Stream.fromIterable(replies)
        .asyncMap((body) => send(roomId, body, threadRoot: rootId))
        .toList();
    return (rootId: rootId, replyIds: replyIds.toIList());
  }

  /// Edits the text message [eventId] to say [body].
  Future<String> edit(String roomId, String eventId, String body) =>
      sendEvent(roomId, "m.room.message", {
        "msgtype": "m.text",
        "body": "* $body",
        "m.new_content": {"msgtype": "m.text", "body": body},
        "m.relates_to": {"rel_type": "m.replace", "event_id": eventId},
      });

  Future<void> redact(String roomId, String eventId) => request(
    "PUT",
    "/_matrix/client/v3/rooms/${Uri.encodeComponent(roomId)}/redact/"
        "${Uri.encodeComponent(eventId)}/${DateTime.now().microsecondsSinceEpoch}",
    accessToken: accessToken,
    server: server,
  );

  /// The bodies of the replies in the thread from [threadRoot], oldest first.
  Future<IList<String>> threadReplies(String roomId, String threadRoot) async {
    final json = await request(
      "GET",
      "/_matrix/client/v1/rooms/${Uri.encodeComponent(roomId)}/relations/"
          "${Uri.encodeComponent(threadRoot)}/m.thread?dir=f&limit=100",
      accessToken: accessToken,
      server: server,
    );
    return (json["chunk"] as List)
        .map((event) => event["content"]["body"] as String)
        .toIList();
  }

  Future<IList<String>> threadRepliesIncluding(
    String roomId,
    String threadRoot,
    String body, {
    int attempts = 20,
  }) async {
    final replies = await threadReplies(roomId, threadRoot);
    if (replies.contains(body) || attempts <= 1) return replies;

    await Future.delayed(const .new(milliseconds: 500));
    return threadRepliesIncluding(
      roomId,
      threadRoot,
      body,
      attempts: attempts - 1,
    );
  }
}
