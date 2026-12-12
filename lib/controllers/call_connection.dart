import "dart:convert";
import "dart:io";

import "package:collection/collection.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";
import "package:flutter_webrtc/flutter_webrtc.dart";
import "package:livekit_client/livekit_client.dart";
import "package:material_ui/material_ui.dart";
import "package:nexus/controllers/call.dart";
import "package:nexus/controllers/call_keys.dart";
import "package:nexus/controllers/client.dart";
import "package:nexus/helpers/android_calls.dart";
import "package:nexus/helpers/call_notifications_helper.dart";
import "package:nexus/main.dart";
import "package:nexus/controllers/room_call.dart";
import "package:nexus/controllers/rooms.dart";
import "package:nexus/models/call_key.dart";
import "package:nexus/models/room_call.dart";

/// The LiveKit room of the call the user is in, which gomuks joins
/// ([MSC4143](https://github.com/matrix-org/matrix-spec-proposals/pull/4143))
/// and this connects to
/// ([MSC4195](https://github.com/matrix-org/matrix-spec-proposals/pull/4195)).
class CallConnectionController extends AsyncNotifier<Room?> {
  /// At most 1080p, the default size, at 60 fps rather than LiveKit's 15.
  static const screenShareCapture = ScreenShareCaptureOptions(maxFrameRate: 60);

  @override
  Future<Room?> build() async {
    final roomId = ref.watch(CallController.provider);
    if (roomId == null) return null;
    final client = ref.read(ClientController.provider.notifier);

    // Android only routes calls to Bluetooth headsets it can connect to
    if (Platform.isAndroid) await AndroidCalls.requestBluetooth();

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

    final keyProvider = joined.encrypted ? await createKeyProvider() : null;
    if (!ref.mounted) return null;

    final room = Room(
      roomOptions: .new(
        adaptiveStream: true,
        dynacast: true,
        encryption: keyProvider == null ? null : .new(keyProvider: keyProvider),
        defaultScreenShareCaptureOptions: screenShareCapture,
        defaultVideoPublishOptions: const .new(
          degradationPreference: .balanced,
          screenShareEncoding: .new(maxBitrate: 8000 * 1000, maxFramerate: 60),
          // Cheaper than LiveKit's, which leaves the full layer no bandwidth
          // for the first seconds
          screenShareSimulcastLayers: [
            .new(
              dimensions: VideoDimensionsPresets.h540_169,
              encoding: .new(maxBitrate: 600 * 1000, maxFramerate: 15),
            ),
          ],
        ),
      ),
    );
    // Disposed before disconnecting, which unpublishes the tracks, and which
    // happens before the ref is unmounted
    final events = room.createListener()
      ..on<RoomDisconnectedEvent>((event) {
        if (event.reason != .clientInitiated) leave();
      });
    ref.onDispose(() async {
      await events.dispose();
      await room.disconnect();
      await room.dispose();
    });

    if (keyProvider case final keyProvider?) {
      ref.listen(CallKeysController.provider, (previous, keys) async {
        for (final key in keys.skip(previous?.length ?? 0)) {
          await keyProvider.setRawKey(
            key.key,
            participantId: key.identity,
            keyIndex: key.index,
          );
          if (key.use) {
            await room.e2eeManager?.setKeyIndex(
              key.index,
              participantIdentity: key.identity,
            );
          }
        }
      }, fireImmediately: true);
    }

    await room.connect(joined.url, joined.token);
    if (!ref.mounted) return null;

    if (ref.read(CallKeysController.provider).lastWhereOrNull((key) => key.use)
        case CallKey(:final index, :final identity)) {
      await room.e2eeManager?.setKeyIndex(index, participantIdentity: identity);
    }
    if (!ref.mounted) return null;

    try {
      await room.localParticipant?.setMicrophoneEnabled(true);
    } catch (error) {
      debugPrint("Couldn't turn on your microphone: $error");
    }
    if (!ref.mounted) return null;

    final notifications = ref.read(CallNotificationsHelper.provider);
    Future<void> tracksChanged([_]) async {
      await _showCall(roomId, room).catchError(
        (Object error) => debugPrint("Couldn't show the call: $error"),
      );
      // Which MSC4196 suggests telling others
      await client
          .setCallVideo(
            joined.memberId,
            video: room.localParticipant?.isCameraEnabled() ?? false,
          )
          .catchError(
            (Object error) => debugPrint("Couldn't update the call: $error"),
          );
    }

    await tracksChanged();
    events
      ..on<LocalTrackPublishedEvent>(tracksChanged)
      ..on<LocalTrackUnpublishedEvent>(tracksChanged)
      ..on<TrackMutedEvent>(tracksChanged)
      ..on<TrackUnmutedEvent>(tracksChanged);
    ref.onDispose(() {
      Future(notifications.removeOngoing).catchError(
        (Object error) => debugPrint("Couldn't remove the call: $error"),
      );
    });

    // Removed by a moderator redacting the membership, or the slot closing
    bool isSelf(CallMember member) =>
        member.identity == room.localParticipant?.identity;
    bool isMember(RoomCall? roomCall) => roomCall?.members.any(isSelf) ?? false;
    ref.listen(RoomCallController.provider(roomId), (previous, roomCall) {
      if (isMember(previous) && !isMember(roomCall)) return leave();

      // Nobody to talk to once the call's declined, as in 1:1 calls (MSC4310)
      if (roomCall.declined &&
          !(previous?.declined ?? false) &&
          roomCall.members.every(isSelf)) {
        leave();
        if (navigatorKey.currentContext case final context?) {
          ScaffoldMessenger.of(context)
              .showSnackBar(const SnackBar(content: Text("Call declined")));
        }
      }
    });

    return room;
  }

  /// Shows the call in the system's notifications. On Android it's a
  /// foreground service, without which backgrounded apps' microphones,
  /// cameras and screen captures stop, so it's kept up to date with what's on.
  Future<void> _showCall(String roomId, Room room, {bool screen = false}) => ref
      .read(CallNotificationsHelper.provider)
      .showOngoing(
        roomId: roomId,
        roomName:
            ref.read(RoomsController.provider)[roomId]?.metadata?.name ??
            "Unnamed Room",
        camera: room.localParticipant?.isCameraEnabled() ?? false,
        screen:
            screen || (room.localParticipant?.isScreenShareEnabled() ?? false),
      );

  /// Shares the screen, or with [options], a desktop's chosen screen or
  /// window. Android asks the user first, as its foreground service can only
  /// capture the screen once they've agreed.
  Future<void> shareScreen([ScreenShareCaptureOptions? options]) async {
    final (roomId, room) = (ref.read(CallController.provider), state.value);
    if (roomId == null || room == null) return;
    if (Platform.isAndroid) {
      if (!await Helper.requestCapturePermission()) return;
      await _showCall(roomId, room, screen: true);
    }
    await room.localParticipant?.setScreenShareEnabled(
      true,
      screenShareCaptureOptions: options,
    );
  }

  /// A key provider for MSC4195's HKDF-derived keys, which LiveKit's Flutter
  /// SDK can't make itself.
  static Future<BaseKeyProvider> createKeyProvider() async {
    final options = KeyProviderOptions(
      sharedKey: false,
      ratchetSalt: .fromList(utf8.encode(defaultRatchetSalt)),
      ratchetWindowSize: 0,
      uncryptedMagicBytes: .fromList(utf8.encode(defaultMagicBytes)),
      failureTolerance: -1,
      keyRingSize: 256,
      discardFrameWhenCryptorNotReady: false,
      keyDerivationAlgorithm: .kHKDF,
    );
    return .new(
      await frameCryptorFactory.createDefaultKeyProvider(options),
      options,
    );
  }

  /// Joins the call in [roomId], leaving any other, and completes once
  /// connected.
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
