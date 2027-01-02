import "dart:async";
import "dart:convert";

import "package:boring_webrtc/boring_webrtc.dart";
import "package:collection/collection.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";
import "package:material_ui/material_ui.dart";
import "package:nexus/controllers/call.dart";
import "package:nexus/controllers/call_keys.dart";
import "package:nexus/controllers/client.dart";
import "package:nexus/helpers/call_notifications_helper.dart";
import "package:nexus/main.dart";
import "package:nexus/controllers/room_call.dart";
import "package:nexus/controllers/rooms.dart";
import "package:nexus/controllers/screen_share_audio.dart";
import "package:nexus/controllers/selected_device.dart";
import "package:nexus/models/call_key.dart";
import "package:nexus/models/room_call.dart";

/// The LiveKit room of the call the user is in, which gomuks joins.
class CallConnectionController extends AsyncNotifier<Room?> {
  /// MSC4195's per-participant keys, which are derived with HKDF.
  static final keyOptions = KeyProviderOptions(
    ratchetWindowSize: 0,
    keyRingSize: 256,
    keyDerivation: .hkdf,
    uncryptedMagicBytes: utf8.encode("LK-ROCKS"),
  );

  static const screenShareOptions = PublishOptions(
    // Which most devices can encode in hardware
    videoCodec: .h264,
    videoEncoding: .new(maxBitrate: 8000 * 1000, maxFramerate: 60),
    // Cheaper than LiveKit's, which starves the full layer at first
    simulcastLayers: [
      .new(
        width: 960,
        height: 540,
        encoding: .new(maxBitrate: 600 * 1000, maxFramerate: 15),
      ),
    ],
    degradationPreference: .balanced,
  );

  /// The call's keys, which the connections to other members' SFUs share.
  KeyProvider? keys;

  @override
  Future<Room?> build() async {
    keys = null;
    final roomId = ref.watch(CallController.provider);
    if (roomId == null) return null;
    final client = ref.read(ClientController.provider.notifier);

    final joined = await client.joinCall(roomId);
    if (!ref.mounted) {
      await client.leaveCall(joined.memberId);
      return null;
    }
    // Deferred, as providers can't be used while disposing
    ref.onDispose(
      () => Future(() => client.leaveCall(joined.memberId)).catchError(
        (Object error) => debugPrint("Failed to leave the call: $error"),
      ),
    );

    final provider = joined.encrypted ? KeyProvider(keyOptions) : null;
    keys = provider;
    if (provider != null) {
      ref.listen(CallKeysController.provider, (previous, callKeys) {
        for (final key in callKeys.skip(previous?.length ?? 0)) {
          provider.setKey(key.identity, key.index, key.key);
        }
      }, fireImmediately: true);
    }

    final room = provider == null
        ? await Room.connect(joined.url, joined.token, const .new())
        : await Room.connectEncrypted(
            joined.url,
            joined.token,
            const .new(),
            provider,
          );
    // Disconnecting first, which stops what it captures
    ref.onDispose(
      () => room.disconnect().catchError(
        (Object error) => debugPrint("Couldn't leave the call: $error"),
      ),
    );
    if (!ref.mounted) return null;

    Future<void> useKey(CallKey? key) async {
      if (key != null) await room.setKeyIndex(key.identity, key.index);
    }

    await useKey(
      ref.read(CallKeysController.provider).lastWhereOrNull((key) => key.use),
    );
    ref.listen(CallKeysController.provider, (previous, callKeys) {
      for (final key in callKeys.skip(previous?.length ?? 0)) {
        if (key.use) useKey(key);
      }
    });

    // Which switches to the microphone and speaker the user picked
    await ref.read(SelectedDeviceController.provider(.microphone).future);
    await ref.read(SelectedDeviceController.provider(.speaker).future);
    try {
      await room.setMicrophoneEnabled(true);
    } catch (error) {
      debugPrint("Couldn't turn on your microphone: $error");
    }
    if (!ref.mounted) return null;

    final notifications = ref.read(CallNotificationsHelper.provider);
    await notifications
        .showOngoing(
          roomId: roomId,
          roomName:
              ref.read(RoomsController.provider)[roomId]?.metadata?.name ??
              "Unnamed Room",
        )
        .catchError(
          (Object error) => debugPrint("Couldn't show the call: $error"),
        );
    ref.onDispose(() {
      Future(notifications.removeOngoing).catchError(
        (Object error) => debugPrint("Couldn't remove the call: $error"),
      );
    });

    Future<void> updateVideo() => client
        .setCallVideo(
          joined.memberId,
          video: room.localParticipant.isEnabled(.camera),
        )
        .catchError(
          (Object error) => debugPrint("Couldn't update the call: $error"),
        );
    await updateVideo();
    final events = room.events().listen(
      (event) => switch (event) {
        RoomEvent_Disconnected(:final reason) when reason != .clientInitiated =>
          leave(),
        RoomEvent_TrackPublished(:final participant) ||
        RoomEvent_TrackUnpublished(:final participant) ||
        RoomEvent_TrackMuted(:final participant) ||
        RoomEvent_TrackUnmuted(
          :final participant,
        ) when participant.isLocal => updateVideo(),
        _ => null,
      },
    );
    ref.onDispose(events.cancel);

    // Removed by a moderator redacting the membership, or the slot closing
    bool isSelf(CallMember member) =>
        member.identity == room.localParticipant.identity;
    bool isMember(RoomCall? roomCall) => roomCall?.members.any(isSelf) ?? false;
    ref.listen(RoomCallController.provider(roomId), (previous, roomCall) {
      if (isMember(previous) && !isMember(roomCall)) return leave();

      // A declined 1:1 call has nobody left to talk to (MSC4310)
      if (roomCall.declined &&
          !(previous?.declined ?? false) &&
          roomCall.members.every(isSelf)) {
        leave();
        if (navigatorKey.currentContext case final context?) {
          ScaffoldMessenger.of(context)
              .showSnackBar(const .new(content: Text("Call declined")));
        }
      }
    });

    return room;
  }

  /// Shares what the user picks in the system's picker, with its audio if
  /// they chose to, or with [enabled] false, stops sharing.
  Future<void> shareScreen({bool enabled = true}) async =>
      state.value?.setScreenShareEnabled(
        enabled,
        const .new(framerate: 60),
        await ref.read(ScreenShareAudioController.provider.future),
        screenShareOptions,
      );

  /// Remembers whether to share the screen's audio, adding or removing it
  /// from the screen that's shared now, if one is.
  Future<void> shareScreenAudio(bool enabled) async {
    await ref.read(ScreenShareAudioController.provider.notifier).set(enabled);
    await state.value?.setScreenShareAudioEnabled(enabled);
  }

  /// Joins the call in [roomId], completing once connected.
  Future<void> join(String roomId) async {
    final call = ref.read(CallController.provider.notifier);
    if (ref.read(CallController.provider) == roomId) return;
    call.set(roomId);
    try {
      await future;
    } catch (_) {
      if (ref.read(CallController.provider) == roomId) call.set(null);
      rethrow;
    }
  }

  void leave() {
    if (ref.mounted) ref.read(CallController.provider.notifier).set(null);
  }

  static final provider =
      AsyncNotifierProvider<CallConnectionController, Room?>(
        CallConnectionController.new,
      );
}
