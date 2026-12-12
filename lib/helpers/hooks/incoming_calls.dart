import "dart:io";

import "package:audioplayers/audioplayers.dart";
import "package:flutter_hooks/flutter_hooks.dart";
import "package:hooks_riverpod/hooks_riverpod.dart";
import "package:material_ui/material_ui.dart";
import "package:nexus/controllers/active_account.dart";
import "package:nexus/controllers/app_paused.dart";
import "package:nexus/controllers/call.dart";
import "package:nexus/controllers/client.dart";
import "package:nexus/controllers/client_state.dart";
import "package:nexus/controllers/incoming_calls.dart";
import "package:nexus/controllers/portal_calls_supported.dart";
import "package:nexus/controllers/rooms.dart";
import "package:nexus/controllers/user.dart";
import "package:nexus/helpers/android_calls.dart";
import "package:nexus/helpers/call_notifications_helper.dart";
import "package:nexus/models/content/membership.dart";
import "package:nexus/models/room_call.dart";
import "package:nexus/widgets/call/incoming_call_dialog.dart";

void useIncomingCalls(WidgetRef ref) {
  final context = useContext();
  final shown = useMemoized(() => <String>{});
  // By room, like their notifications
  final ringingCalls = useMemoized(() => <String, CallInvite>{});
  final ringingDialogs = useRef(0);

  Future<MembershipContent?> callerOf(CallInvite call) => ref
      .read(
        UserController.provider(.new(roomId: call.roomId, userId: call.sender))
            .future,
      )
      .then<MembershipContent?>((member) => member)
      .catchError((Object _) => null);

  // Not answered or declined here, nor joined from another device
  bool missed(CallInvite call) {
    final self = ref.read(ClientStateController.provider)?.userId;
    final members = ref
        .read(RoomsController.provider)[call.roomId]
        ?.rtc
        ?.members;
    return !ref
            .read(DismissedCallsController.provider)
            .contains(call.eventId) &&
        ref.read(CallController.provider) != call.roomId &&
        !(members?.any((member) => member.userId == self) ?? false);
  }

  Future<void> ring(CallInvite call) async {
    final caller = await callerOf(call);
    final avatar = switch (caller?.avatarUrl) {
      final url? =>
        await ref
            .read(ClientController.provider.notifier)
            .downloadMedia(.new(mxc: url))
            .then<File?>((file) => file)
            .catchError((Object _) => null),
      null => null,
    };
    await ref
        .read(CallNotificationsHelper.provider)
        .ring(
          accountId: ref.read(ActiveAccountController.provider),
          roomId: call.roomId,
          eventId: call.eventId,
          caller: caller?.displayName ?? call.sender,
          expiresAt: call.expiresAt,
          icon: avatar,
          silent:
              !(ref.read(PortalCallsSupportedController.provider).value ??
                  false),
        );
  }

  Future<void> miss(CallInvite call) async {
    final caller = await callerOf(call);
    await ref
        .read(CallNotificationsHelper.provider)
        .miss(
          accountId: ref.read(ActiveAccountController.provider),
          roomId: call.roomId,
          caller: caller?.displayName ?? call.sender,
        );
  }

  useEffect(
    () => ref.listenManual(IncomingCallsController.provider, (_, calls) {
      for (final call in calls.where((call) => shown.add(call.eventId))) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (Platform.isAndroid && ringingDialogs.value++ == 0) {
            AndroidCalls.showWhenLocked(true);
          }
          showDialog<void>(
            context: context,
            builder: (_) => IncomingCallDialog(call),
          ).then((_) {
            ref.read(IncomingCallsController.provider.notifier).dismiss(call);
            if (Platform.isAndroid && --ringingDialogs.value == 0) {
              AndroidCalls.showWhenLocked(false);
            }
          });
        });
      }

      // Not every desktop has a notification portal, which isn't worth an
      // error, as the dialog rings anyway
      void log(Object error) =>
          debugPrint("Couldn't update the call's notification: $error");
      final notifications = ref.read(CallNotificationsHelper.provider);
      final ringing = Map.fromEntries(
        calls.map((call) => MapEntry(call.roomId, call)),
      );
      final ended = ringingCalls.values
          .where((call) => !ringing.containsKey(call.roomId))
          .toList();
      for (final call in ended) {
        ringingCalls.remove(call.roomId);
        (missed(call) ? miss(call) : notifications.remove(call.roomId))
            .catchError(log);
      }
      final started = ringing.values
          .where((call) => ringingCalls[call.roomId]?.eventId != call.eventId)
          .toList();
      for (final call in started) {
        ringingCalls[call.roomId] = call;
        // On Android, the dialog takes over from the notification its push
        // rang with
        (Platform.isLinux ? ring(call) : notifications.remove(call.roomId))
            .catchError(log);
      }
    }, fireImmediately: true).close,
    [],
  );

  final ringing = ref.watch(
    IncomingCallsController.provider.select((calls) => calls.isNotEmpty),
  );
  final paused = ref.watch(AppPausedController.provider);
  final desktopRings =
      ref.watch(PortalCallsSupportedController.provider).value ?? false;
  final player = useMemoized(AudioPlayer.new);
  useEffect(() => player.dispose, [player]);
  useEffect(() {
    if (!ringing || paused || desktopRings) return null;

    // With the user's ringtone, like the notification when Nexus isn't open
    if (Platform.isAndroid) {
      AndroidCalls.startRinging();
      return AndroidCalls.stopRinging;
    }

    Future<void>(() async {
      // As a ringtone, so it follows the ringer volume and silent mode
      await player.setAudioContext(
        AudioContextConfig(respectSilence: true).build(),
      );
      await player.setReleaseMode(.loop);
      await player.play(AssetSource("sounds/ringtone.mp3"));
    }).catchError((Object error) => debugPrint("Couldn't ring: $error"));
    return player.stop;
  }, [ringing, paused, desktopRings]);
}
