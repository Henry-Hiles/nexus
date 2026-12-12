import "dart:async";
import "dart:convert";

import "package:collection/collection.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";
import "package:flutter_test/flutter_test.dart";
import "package:integration_test/integration_test.dart";
import "package:livekit_client/livekit_client.dart" as lk;
import "package:nexus/controllers/call_connection.dart";
import "package:nexus/controllers/call_keys.dart";
import "package:nexus/controllers/call_subscriptions.dart";
import "package:nexus/controllers/rooms.dart";
import "package:nexus/helpers/extensions/focus_room.dart";
import "package:nexus/widgets/call/call_panel.dart";
import "package:nexus/widgets/call/call_preview.dart";
import "package:nexus/widgets/call/participant_tile.dart";
import "package:nexus/widgets/room_chat/room_chat.dart";

import "helpers/livekit.dart";
import "helpers/matrix_user.dart";
import "helpers/peer.dart";
import "helpers/pump_until.dart";
import "helpers/test_app.dart";

/// Calls with MatrixRTC (MSC4143) over the homeserver's LiveKit SFU (MSC4195),
/// with Bob as the other side: his memberships go straight to the homeserver,
/// and his media straight to LiveKit through its CLI.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  final app = TestApp("erin", "erinpass");
  setUpAll(app.setUp);
  final run = DateTime.now().millisecondsSinceEpoch;
  late MatrixUser erin;
  late MatrixUser bob;
  late MatrixUser frank;

  setUpAll(() async {
    erin = await MatrixUser.login("erin", "erinpass");
    bob = await MatrixUser.login("bob", "bobpass");
    frank = await MatrixUser.login(
      "frank",
      "frankpass",
      server: remoteHomeserver,
    );
  });

  const slotId = "m.call#room";

  bool isMember(
    Map<String, dynamic> event, {
    required String sender,
    required String membership,
    String? memberId,
  }) =>
      event["type"] == "m.rtc.member" &&
      event["sender"] == sender &&
      event["content"]?["slot_id"] == slotId &&
      event["content"]?["member"]?["membership"] == membership &&
      (memberId == null || event["content"]?["member"]?["id"] == memberId);

  /// Joins [user] to the call in [roomId], publishing on the SFU at [url],
  /// returning their member event's ID.
  Future<String> joins(
    MatrixUser user,
    String roomId,
    String memberId, {
    String url = livekitUrl,
  }) => user.sendSticky(roomId, "m.rtc.member", {
    "slot_id": slotId,
    "member": {"id": memberId, "membership": "join"},
    "application": {"type": "m.call", "intent": "m.video"},
    "transports": {
      "published": [
        {"type": "m.livekit", "url": url},
      ],
      "can_subscribe": ["m.livekit"],
    },
    "sticky_key": memberId,
  });

  /// Opens the call slot in [roomId], joins it as Bob and invites Erin,
  /// returning the invite's event ID.
  Future<String> bobRings(String roomId) async {
    await bob.setState(roomId, "m.rtc.slot", slotId, {
      "status": "open",
      "application": {"type": "m.call"},
    });
    await joins(bob, roomId, "bob-ringing-$run");
    return bob.sendSticky(roomId, "org.matrix.msc4075.rtc.notification", {
      "slot_id": slotId,
      "sender_ts": DateTime.now().millisecondsSinceEpoch,
      "lifetime": 90000,
      "m.mentions": {
        "user_ids": [erin.userId],
      },
      "sticky_key": slotId,
    }, sticky: const .new(minutes: 2));
  }

  /// The sources of the remote tracks [room] decrypts, from now on.
  Set<lk.TrackSource> decrypted(lk.Room room) {
    final sources = <lk.TrackSource>{};
    room.events.on<lk.TrackE2EEStateEvent>((event) {
      if (event.state == .kOk && event.participant is lk.RemoteParticipant) {
        sources.add(event.publication.source);
      }
    });
    return sources;
  }

  /// Sends [peer]'s audio as it [joined], through a LiveKit room of the
  /// test's with the keys its gomuks has, as Nexus would use them.
  Future<({lk.Room room, Set<lk.TrackSource> decrypted})> peerMedia(
    Peer peer,
    Map<String, dynamic> joined,
  ) async {
    final keyProvider = await CallConnectionController.createKeyProvider();
    final room = lk.Room(
      roomOptions: lk.RoomOptions(
        encryption: lk.E2EEOptions(keyProvider: keyProvider),
      ),
    );
    addTearDown(room.dispose);
    final sources = decrypted(room);

    await room.connect(joined["url"], joined["token"]);
    unawaited(
      peer.keys.asyncMap((key) async {
        await keyProvider.setRawKey(
          base64.decode(key["key"]),
          participantId: key["identity"],
          keyIndex: key["index"],
        );
        if (key["use"] == true) {
          await room.e2eeManager?.setKeyIndex(
            key["index"],
            participantIdentity: key["identity"],
          );
        }
      }).drain<void>(),
    );
    await room.localParticipant?.setMicrophoneEnabled(true);
    return (room: room, decrypted: sources);
  }

  /// Joins [user] to [roomId] once its invite has come over federation.
  Future<void> joinOverFederation(MatrixUser user, String roomId) async {
    for (var attempts = 20; ; attempts--) {
      try {
        return await user.join(roomId);
      } catch (_) {
        if (attempts == 0) rethrow;
        await Future.delayed(const .new(milliseconds: 500));
      }
    }
  }

  Future<void> startCall(WidgetTester tester) =>
      tester.tapWhenShown(find.byTooltip("Start a call"));

  /// A room of Erin's, so she can open its call slot, which Bob is in.
  Future<String> erinRoom(String name, {bool encrypted = false}) async {
    final roomId = await erin.createRoom(name, encrypted: encrypted);
    await erin.invite(roomId, bob.userId);
    await bob.join(roomId);
    return roomId;
  }

  /// A DM from Bob, which Erin accepts as a user would, as only DMs ring and
  /// accepting a DM invite marks it as one.
  Future<String> erinDm(WidgetTester tester) async {
    final roomId = await bob.createDm(erin.userId);
    await app.open(tester);
    await app.acceptInvite(tester, roomId);
    await bob.awaitEvent(
      roomId,
      (event) =>
          event["type"] == "m.room.member" &&
          event["state_key"] == erin.userId &&
          event["content"]?["membership"] == "join",
    );
    return roomId;
  }

  testWidgets("starts a call that others can join and see", (tester) async {
    final roomName = "Call $run";
    final roomId = await erinRoom(roomName);

    await app.openRoom(tester, roomName);
    await startCall(tester);
    await tester.pumpUntil(find.byTooltip("Leave call"));

    // The homeserver has the slot open, Erin's membership on its SFU, and
    // the room rung
    final slot = await bob.state(roomId, "m.rtc.slot", slotId);
    expect(slot["status"], "open");
    expect(slot["application"]?["type"], "m.call");

    final membership = await bob.awaitEvent(
      roomId,
      (event) => isMember(event, sender: erin.userId, membership: "join"),
    );
    final content = membership["content"];
    final memberId = content["member"]["id"] as String;
    expect(content["sticky_key"], memberId);
    expect(content["transports"]["published"], [
      {"type": "m.livekit", "url": livekitUrl},
    ]);
    expect(content["application"]["intent"], "m.audio");

    await bob.awaitEvent(
      roomId,
      (event) =>
          event["type"] == "org.matrix.msc4075.rtc.notification" &&
          event["sender"] == erin.userId &&
          event["content"]?["slot_id"] == slotId,
    );

    // Erin is alone in the call's LiveKit room, which the homeserver names
    final bobMemberId = "bob-$run";
    final bobToken = await bob.livekitToken(roomId, bobMemberId, livekitUrl);
    final (room: livekitRoom, identity: bobIdentity) = Livekit.claims(bobToken);
    await Livekit.awaitParticipants(
      livekitRoom,
      (participants) => participants.length == 1,
    );

    // Bob connects to the SFU, which shows as a warning until his member
    // event comes
    final bobLivekit = await Livekit.join(bobToken);
    addTearDown(() => bobLivekit.kill(.sigkill));
    final warning = find.textContaining("isn't in the call");
    await tester.pumpUntil(warning);

    // Then his video shows as his
    await joins(bob, roomId, bobMemberId);
    await tester.pumpUntilGone(warning);

    final bobTile = find.ancestor(
      of: find.textContaining("bob"),
      matching: find.byType(ParticipantTile),
    );
    await tester.pumpUntil(bobTile);
    await tester.pumpUntil(
      find.descendant(
        of: bobTile,
        matching: find.byType(lk.VideoTrackRenderer),
      ),
    );

    // Leaving says so, unlike the scheduled leave, and disconnects from the
    // SFU
    await tester.tapWhenShown(find.byTooltip("Leave call"));
    await tester.pumpUntilGone(find.byType(CallPanel));
    final leave = await bob.awaitEvent(
      roomId,
      (event) => isMember(
        event,
        sender: erin.userId,
        membership: "leave",
        memberId: memberId,
      ),
    );
    expect(leave["content"]["leave_reason"], {"code": "leave"});
    await Livekit.awaitParticipants(
      livekitRoom,
      (participants) =>
          participants.length == 1 && participants.contains(bobIdentity),
    );

    // Bob's still there, so Erin can join back
    await tester.pumpUntil(
      find.descendant(
        of: find.byType(CallPreview),
        matching: find.text("Join"),
      ),
    );
  });

  testWidgets("subscribes to the SFUs of those on other homeservers", (
    tester,
  ) async {
    final roomName = "Federated call $run";
    final roomId = await erinRoom(roomName);
    await erin.invite(roomId, frank.userId);
    await joinOverFederation(frank, roomId);

    await app.openRoom(tester, roomName);
    await startCall(tester);
    await tester.pumpUntil(find.byTooltip("Leave call"));

    // Frank publishes on his own homeserver's SFU, as MSC4195 suggests
    final frankMemberId = "frank-$run";
    final frankToken = await frank.livekitToken(
      roomId,
      frankMemberId,
      remoteLivekitUrl,
    );
    final (room: frankRoom, identity: frankIdentity) = Livekit.claims(
      frankToken,
    );
    final frankLivekit = await Livekit.join(frankToken, url: remoteLivekitUrl);
    addTearDown(() => frankLivekit.kill(.sigkill));
    await joins(frank, roomId, frankMemberId, url: remoteLivekitUrl);

    // Which Nexus subscribes to, with a token its homeserver gets from his
    final frankTile = find.ancestor(
      of: find.textContaining("frank"),
      matching: find.byType(ParticipantTile),
    );
    await tester.pumpUntil(frankTile);
    await tester.pumpUntil(
      find.descendant(
        of: frankTile,
        matching: find.byType(lk.VideoTrackRenderer),
      ),
    );
    expect(find.textContaining("isn't in the call"), findsNothing);

    // And leaves with the call
    await tester.tapWhenShown(find.byTooltip("Leave call"));
    await tester.pumpUntilGone(find.byType(CallPanel));
    await Livekit.awaitParticipants(
      frankRoom,
      (participants) =>
          participants.length == 1 && participants.contains(frankIdentity),
      url: remoteLivekitUrl,
    );
  });

  testWidgets("rings, and declining tells the caller", (tester) async {
    final roomId = await erinDm(tester);

    final inviteId = await bobRings(roomId);
    await tester.pumpUntil(find.textContaining("is calling"));
    await tester.tapWhenShown(find.text("Decline"));
    await tester.pumpUntilGone(find.textContaining("is calling"));

    await bob.awaitEvent(
      roomId,
      (event) =>
          event["type"] == "org.matrix.msc4310.rtc.decline" &&
          event["sender"] == erin.userId &&
          event["content"]?["m.relates_to"]?["event_id"] == inviteId &&
          event["content"]?["sticky_key"] == inviteId,
    );
  });

  testWidgets("rings DMs by name, and their declines end the call", (
    tester,
  ) async {
    final roomId = await erinDm(tester);

    // By its ID, as there are other DMs with Bob from earlier tests, whose
    // snackbars from accepting them may still be up
    ProviderScope.containerOf(tester.element(find.byType(RoomChat)))
        .openRoom(roomId);
    await startCall(tester);
    await tester.pumpUntil(find.byTooltip("Leave call"));

    final invite = await bob.awaitEvent(
      roomId,
      (event) =>
          event["type"] == "org.matrix.msc4075.rtc.notification" &&
          event["sender"] == erin.userId &&
          event["content"]?["slot_id"] == slotId,
    );
    expect(invite["content"]["m.mentions"], {
      "user_ids": [bob.userId],
    });

    await bob.sendSticky(roomId, "org.matrix.msc4310.rtc.decline", {
      "m.relates_to": {
        "rel_type": "m.reference",
        "event_id": invite["event_id"],
      },
      "sticky_key": invite["event_id"],
    }, sticky: const .new(minutes: 2));
    await tester.pumpUntil(find.text("Call declined"));
    await tester.pumpUntilGone(find.byType(CallPanel));
  });

  testWidgets("hanging up before an answer withdraws the invite", (
    tester,
  ) async {
    final roomId = await erinDm(tester);

    ProviderScope.containerOf(tester.element(find.byType(RoomChat)))
        .openRoom(roomId);
    await startCall(tester);
    await tester.pumpUntil(find.byTooltip("Leave call"));
    await bob.awaitEvent(
      roomId,
      (event) =>
          event["type"] == "org.matrix.msc4075.rtc.notification" &&
          event["sender"] == erin.userId &&
          event["content"]?["slot_id"] == slotId,
    );

    await tester.tapWhenShown(find.byTooltip("Leave call"));
    await bob.awaitEvent(
      roomId,
      (event) =>
          event["type"] == "org.matrix.msc4075.rtc.notification" &&
          event["sender"] == erin.userId &&
          event["content"]?["slot_id"] == null,
    );
  });

  testWidgets("pushes withdrawn invites, but not those without mentions", (
    tester,
  ) async {
    await app.open(tester);
    const withdrawalRule = "nexus.federated.nexus.call_withdrawal";
    const inviteRule = "nexus.federated.nexus.call_invite";

    // Nexus adds them once it has Erin's push rules, the invites' above
    late List<String> underrides;
    for (var attempts = 60; ; attempts--) {
      final rules = await MatrixUser.request(
        "GET",
        "/_matrix/client/v3/pushrules/",
        accessToken: erin.accessToken,
      );
      underrides = [
        for (final rule in rules["global"]["underride"]) rule["rule_id"],
      ];
      if (underrides.contains(inviteRule)) break;
      if (attempts == 0) fail("Nexus didn't add its push rules: $underrides");
      await tester.pump(const .new(milliseconds: 500));
    }
    expect(underrides.indexOf(inviteRule), 0);
    expect(underrides.indexOf(withdrawalRule), 1);

    // Unencrypted, so the server can read what the invites say
    final roomId = await bob.createRoom("Withdrawals $run");
    await bob.invite(roomId, erin.userId);
    await erin.join(roomId);

    Future<int> serverCount() async {
      final sync = await MatrixUser.request(
        "GET",
        "/_matrix/client/v3/sync?timeout=0",
        accessToken: erin.accessToken,
      );
      return sync["rooms"]["join"][roomId]?["unread_notifications"]?["notification_count"] ??
          0;
    }

    await bob.setState(roomId, "m.rtc.slot", slotId, {
      "status": "open",
      "application": {"type": "m.call"},
    });
    await bob.sendSticky(roomId, "org.matrix.msc4075.rtc.notification", {
      "slot_id": slotId,
      "sender_ts": DateTime.now().millisecondsSinceEpoch,
      "lifetime": 90000,
      "sticky_key": slotId,
    });
    expect(await serverCount(), 0);

    await bob.sendSticky(roomId, "org.matrix.msc4075.rtc.notification", {
      "sticky_key": slotId,
    });
    expect(await serverCount(), 1);

    // Nexus counts the message after it, but not the withdrawal
    await bob.send(roomId, "After the call");
    final container = ProviderScope.containerOf(
      tester.element(find.byType(RoomChat)),
    );
    await tester.pumpUntilTrue(
      "the message after the call",
      () =>
          (container.read(RoomsController.provider)[roomId]?.metadata)
              ?.unreadMessages ==
          1,
    );
    expect(
      container
          .read(RoomsController.provider)[roomId]
          ?.metadata
          ?.unreadNotifications,
      1,
    );
  });

  testWidgets("answering a ring joins the call", (tester) async {
    final roomId = await erinDm(tester);

    await bobRings(roomId);
    await tester.pumpUntil(find.textContaining("is calling"));
    await tester.tapWhenShown(find.text("Join"));

    await tester.pumpUntil(find.byTooltip("Leave call"));
    await bob.awaitEvent(
      roomId,
      (event) => isMember(event, sender: erin.userId, membership: "join"),
    );
    // Joining stops it ringing
    expect(find.textContaining("is calling"), findsNothing);

    await tester.tapWhenShown(find.byTooltip("Leave call"));
    await tester.pumpUntilGone(find.byType(CallPanel));
  });

  testWidgets("exchanges keys with other clients in encrypted calls", (
    tester,
  ) async {
    final roomName = "Key exchange $run";
    final roomId = await erinRoom(roomName, encrypted: true);
    final peer = await Peer.start("bob", "bobpass");
    addTearDown(peer.process.kill);

    await app.openRoom(tester, roomName);
    await startCall(tester);
    await tester.pumpUntil(find.byTooltip("Leave call"));

    // The slot requires encryption, as MSC4143 does in encrypted rooms
    final slot = await bob.state(roomId, "m.rtc.slot", slotId);
    expect(slot["encryption"]?["type"], "m.per_member");

    final joined = await peer.join(roomId);
    final bobIdentity = joined["identity"];

    // Erin's key reaches Bob's device, and his reaches hers
    await peer.waitFor(
      (event) => event["event"] == "key" && event["identity"] != bobIdentity,
    );
    final container = ProviderScope.containerOf(
      tester.element(find.byType(CallPanel)),
    );
    await tester.pumpUntilTrue(
      "Bob's key in Nexus",
      () => container
          .read(CallKeysController.provider)
          .any((key) => key.identity == bobIdentity),
    );

    await peer.leave(joined["member_id"]);
    await tester.tapWhenShown(find.byTooltip("Leave call"));
    await tester.pumpUntilGone(find.byType(CallPanel));
  });

  testWidgets(
    "decrypts each other's media in encrypted calls",
    skip: !hasMedia,
    (tester) async {
      final roomName = "Encrypted media $run";
      final roomId = await erinRoom(roomName, encrypted: true);
      final peer = await Peer.start("bob", "bobpass");
      addTearDown(peer.process.kill);

      await app.openRoom(tester, roomName);
      await startCall(tester);
      await tester.pumpUntil(find.byTooltip("Leave call"));
      final container = ProviderScope.containerOf(
        tester.element(find.byType(CallPanel)),
      );
      final erinLivekit = container
          .read(CallConnectionController.provider)
          .value!;

      final erinDecrypted = decrypted(erinLivekit);
      // Bob's media goes through a LiveKit room of the test's
      final joined = await peer.join(roomId);
      final (room: bobRoom, decrypted: bobDecrypted) = await peerMedia(
        peer,
        joined,
      );

      // Both hear each other: Erin's microphone, on by joining, and Bob's
      await tester.pumpUntilTrue(
        "Bob decrypting Erin's audio",
        () => bobDecrypted.contains(lk.TrackSource.microphone),
      );
      await tester.pumpUntilTrue(
        "Erin decrypting Bob's audio",
        () => erinDecrypted.contains(lk.TrackSource.microphone),
      );

      // Erin's screen, through the portal, at the frame rate and at most the
      // height Nexus asks for
      await tester.tapWhenShown(find.byTooltip("Share your screen"));
      ({num? fps, num? height})? sent;
      await tester.pumpUntilTrue(
        "Erin's screen share being sent",
        () => erinLivekit.localParticipant?.isScreenShareEnabled() ?? false,
      );
      erinLivekit.localParticipant
          ?.getTrackPublicationBySource(lk.TrackSource.screenShareVideo)
          ?.track
          ?.events
          .on<lk.VideoSenderStatsEvent>(
            (event) => sent = event.stats.values
                .map(
                  (layer) =>
                      (fps: layer.framesPerSecond, height: layer.frameHeight),
                )
                .sortedBy<num>((layer) => -(layer.height ?? 0))
                .firstOrNull,
          );
      await tester.pumpUntilTrue(
        "Bob decrypting Erin's screen",
        () => bobDecrypted.contains(lk.TrackSource.screenShareVideo),
      );
      await tester.pumpUntilTrue(
        "Erin's screen share at 20 fps or more, at most 1080p",
        () => (sent?.fps ?? 0) >= 20 && (sent?.height ?? 2000) <= 1080,
      );

      await bobRoom.disconnect();
      await peer.leave(joined["member_id"]);
      await tester.tapWhenShown(find.byTooltip("Leave call"));
      await tester.pumpUntilGone(find.byType(CallPanel));
    },
  );

  testWidgets(
    "decrypts media from the SFUs of those on other homeservers",
    skip: !hasMedia,
    (tester) async {
      final roomName = "Encrypted federated call $run";
      final roomId = await erinRoom(roomName, encrypted: true);
      await erin.invite(roomId, frank.userId);
      await joinOverFederation(frank, roomId);
      final peer = await Peer.start(
        "frank",
        "frankpass",
        server: remoteHomeserver,
      );
      addTearDown(peer.process.kill);

      await app.openRoom(tester, roomName);
      await startCall(tester);
      await tester.pumpUntil(find.byTooltip("Leave call"));
      final container = ProviderScope.containerOf(
        tester.element(find.byType(CallPanel)),
      );

      // Frank's gomuks publishes on his own homeserver's SFU
      final joined = await peer.join(roomId);
      expect(joined["url"], remoteLivekitUrl);

      // Which Nexus subscribes to, before his media starts, so none of it is
      // missed
      await tester.pumpUntilTrue(
        "Nexus subscribing to Frank's SFU",
        () => container
            .read(CallSubscriptionsController.provider)
            .containsKey(remoteLivekitUrl),
      );
      final erinDecrypted = decrypted(
        container.read(CallSubscriptionsController.provider)[remoteLivekitUrl]!,
      );
      final (room: frankRoom, decrypted: _) = await peerMedia(peer, joined);

      await tester.pumpUntilTrue(
        "Erin decrypting Frank's audio from his SFU",
        () => erinDecrypted.contains(lk.TrackSource.microphone),
      );

      await frankRoom.disconnect();
      await peer.leave(joined["member_id"]);
      await tester.tapWhenShown(find.byTooltip("Leave call"));
      await tester.pumpUntilGone(find.byType(CallPanel));
    },
  );
}
