import "dart:convert";
import "dart:io";

import "package:fast_immutable_collections/fast_immutable_collections.dart";

const livekitUrl = String.fromEnvironment("NEXUS_E2E_LIVEKIT");

/// The SFU of the other homeserver.
const remoteLivekitUrl = String.fromEnvironment("NEXUS_E2E_REMOTE_LIVEKIT");

/// The e2e tests' LiveKit SFUs, used through its CLI rather than anything
/// Nexus does, like [MatrixUser] is for the homeserver.
abstract final class Livekit {
  static const _key = String.fromEnvironment("NEXUS_E2E_LIVEKIT_KEY");
  static const _secret = String.fromEnvironment("NEXUS_E2E_LIVEKIT_SECRET");

  static List<String> _credentials(String url) => [
    "--url",
    url,
    "--api-key",
    _key,
    "--api-secret",
    _secret,
  ];

  /// The identities of the participants connected to [room], on the SFU at
  /// [url].
  static Future<ISet<String>> participants(
    String room, {
    String url = livekitUrl,
  }) async {
    final result = await Process.run(
      "lk",
      [..._credentials(url), "room", "participants", "list", room],
      environment: {"LK_NO_SKILLS_PROMPT": "1"},
    );
    if (result.exitCode != 0) {
      throw StateError("Listing participants failed: ${result.stderr}");
    }
    // A line per participant, its identity then its state
    return .new(
      LineSplitter.split(result.stdout)
          .where((line) => line.contains(" ("))
          .map((line) => line.split(" ")[0]),
    );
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

  /// Joins the room [jwt] is for as its participant, publishing a looping
  /// demo video, until the returned process is killed.
  ///
  /// The homeserver's token isn't used directly, as `lk` only makes its own,
  /// but its room and identity are, so the participant is the one it allowed.
  static Future<Process> join(String jwt, {String url = livekitUrl}) async {
    final (:room, :identity) = claims(jwt);
    final process = await Process.start("lk", [
      ..._credentials(url),
      "room",
      "join",
      "--identity",
      identity,
      "--publish-demo",
      room,
    ]);
    // Drained, so a full pipe doesn't stall it
    process.stdout.drain<void>();
    process.stderr.drain<void>();
    return process;
  }
}
