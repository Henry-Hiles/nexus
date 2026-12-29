import "dart:convert";
import "dart:io";

import "package:boring_webrtc/boring_webrtc.dart";
import "package:crypto/crypto.dart";
import "package:fast_immutable_collections/fast_immutable_collections.dart";

const livekitUrl = String.fromEnvironment("NEXUS_E2E_LIVEKIT");

/// The SFU of the other homeserver.
const remoteLivekitUrl = String.fromEnvironment("NEXUS_E2E_REMOTE_LIVEKIT");

/// The e2e tests' LiveKit SFUs, through their server API, over HTTP, as the
/// tests run where they can't start other programs, like on iOS.
abstract final class Livekit {
  static const key = String.fromEnvironment("NEXUS_E2E_LIVEKIT_KEY");
  static const secret = String.fromEnvironment("NEXUS_E2E_LIVEKIT_SECRET");

  /// A token for the server API, with [claims], signed with the SFUs' key.
  static String token(Map<String, dynamic> claims) {
    String unpadded(List<int> bytes) =>
        base64Url.encode(bytes).replaceAll("=", "");
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final unsigned = [
      {"alg": "HS256", "typ": "JWT"},
      {"iss": key, "nbf": now, "exp": now + 600, ...claims},
    ].map((json) => unpadded(utf8.encode(jsonEncode(json)))).join(".");
    final signature = Hmac(
      sha256,
      utf8.encode(secret),
    ).convert(utf8.encode(unsigned));
    return "$unsigned.${unpadded(signature.bytes)}";
  }

  /// The identities of the participants connected to [room], on the SFU at
  /// [url].
  static Future<ISet<String>> participants(
    String room, {
    String url = livekitUrl,
  }) async {
    final client = HttpClient();
    try {
      final request = await client.postUrl(
        Uri.parse(
          "${url.replaceFirst("ws", "http")}/twirp/livekit.RoomService/ListParticipants",
        ),
      );
      request.headers
        ..contentType = .json
        ..set(
          HttpHeaders.authorizationHeader,
          "Bearer ${token({
            "video": {"roomAdmin": true, "room": room},
          })}",
        );
      request.write(jsonEncode({"room": room}));
      final response = await request.close();
      final body = await response.transform(utf8.decoder).join();
      if (response.statusCode != HttpStatus.ok) {
        throw StateError("Listing participants failed: $body");
      }
      return .new([
        for (final participant in jsonDecode(body)["participants"] ?? [])
          participant["identity"] as String,
      ]);
    } finally {
      client.close();
    }
  }

  /// The LiveKit room and participant identity a homeserver's [jwt] is for.
  static ({String room, String identity}) claims(String jwt) {
    final claims = jsonDecode(
      utf8.decode(base64Url.decode(base64Url.normalize(jwt.split(".")[1]))),
    );
    return (room: claims["video"]["room"], identity: claims["sub"]);
  }

  /// Polls until [participants] of [room] satisfy [matches], failing after 30
  /// seconds.
  static Future<void> awaitParticipants(
    String room,
    bool Function(ISet<String> participants) matches, {
    String url = livekitUrl,
  }) async {
    final deadline = DateTime.now().add(const .new(seconds: 30));
    var last = const ISet<String>.empty();
    while (DateTime.now().isBefore(deadline)) {
      last = await participants(room, url: url);
      if (matches(last)) return;
      await Future.delayed(const .new(milliseconds: 500));
    }
    throw StateError("LiveKit room $room never matched, had: $last");
  }

  /// Joins the room a homeserver's [jwt] is for, as its participant,
  /// publishing a test pattern as its camera, until disconnected.
  static Future<Room> join(String jwt, {String url = livekitUrl}) async {
    await BoringWebrtc.init();
    // Not adaptive, as it shows no video
    final room = await Room.connect(
      url,
      jwt,
      const .new(adaptiveStream: false),
    );
    await room.publish(
      await MediaTrack.testPattern(320, 180),
      const .new(source: .camera),
    );
    return room;
  }
}
