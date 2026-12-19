import "dart:async";
import "dart:io";
import "dart:math";
import "dart:typed_data";
import "dart:ui";

import "package:boring_livekit/boring_livekit.dart" show OngoingCall;
import "package:flutter_local_notifications/flutter_local_notifications.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";
import "package:material_ui/material_ui.dart";
import "package:nexus/controllers/active_account.dart";
import "package:nexus/controllers/call_connection.dart";
import "package:nexus/controllers/client.dart";
import "package:nexus/controllers/incoming_calls.dart";
import "package:nexus/controllers/notification.dart";
import "package:nexus/controllers/portal.dart";
import "package:nexus/helpers/isolate_port.dart";
import "package:nexus/helpers/extensions/focus_room.dart";
import "package:nexus/main.dart";
import "package:nexus/models/call_target.dart";
import "package:timezone/timezone.dart";
import "package:xdg_desktop_portal/xdg_desktop_portal.dart";

/// Ringing, missed and ongoing calls in the system's notifications.
class CallNotificationsHelper(final Ref ref) {
  static const _ongoingId = "call-ongoing";

  static const _missedDetails = AndroidNotificationDetails(
    "missed_calls",
    "Missed calls",
    importance: .high,
    category: .missedCall,
  );

  /// By room, so a withdrawal finds the invite it withdraws.
  static String _linuxId(String roomId) => "call:$roomId";
  static int _androidId(String roomId) =>
      _linuxId(roomId).hashCode & 0x7fffffff;

  Future<XdgNotificationPortal> get _portal async =>
      (await ref.read(PortalController.provider.future)).notification;

  Future<FlutterLocalNotificationsPlugin> get _plugin =>
      ref.read(NotificationController.provider.future);

  /// Calls rung in the background on Linux, by room, to show as missed when
  /// they ring out, as nothing else would.
  final ringOuts = <String, ({Timer timer, Completer<void> done})>{};

  /// Completes once the calls rung in the background are done ringing.
  Future<void> get ringingOut =>
      .wait(ringOuts.values.map((ringOut) => ringOut.done.future));

  void cancelRingOut(String roomId) {
    if (ringOuts.remove(roomId) case (:final timer, :final done)?) {
      timer.cancel();
      done.complete();
    }
  }

  Future<void> handle(CallTarget target) async {
    final CallTarget(:action, :accountId, :roomId, :eventId) = target;
    final connection = ref.read(CallConnectionController.provider.notifier);

    switch (action) {
      case .hangUp:
        connection.leave();
      case .decline:
        ref.read(DismissedCallsController.provider.notifier).add(eventId);
        await remove(roomId);
        await ref.clientFor(accountId).declineCall(roomId, eventId);
      case .open || .answer:
        // Opening leaves a call ringing, as its full-screen intent opens
        // Nexus too, but clears a missed one. Answering clears both, with the
        // missed call Android has scheduled for when it stops ringing
        if (action == .answer || !await isRinging(roomId)) await remove(roomId);
        // Another account's calls are handled once switched to
        if (accountId != ref.read(ActiveAccountController.provider)) {
          return ref
              .read(ActiveAccountController.provider.notifier)
              .switchTo(accountId, call: target);
        }
        ref.openRoom(roomId);
        if (action == .answer) await connection.join(roomId);
    }
  }

  /// Rings for the call invite [eventId] until [expiresAt], then shows it as
  /// missed. On Linux, [silent] leaves the ringing to Nexus.
  Future<void> ring({
    required String accountId,
    required String roomId,
    required String eventId,
    required String caller,
    required DateTime expiresAt,
    File? icon,
    bool silent = false,
  }) async {
    final title = "$caller is calling";
    const body = "Incoming call";
    CallTarget target(CallAction action) =>
        .new(action, accountId: accountId, roomId: roomId, eventId: eventId);

    if (Platform.isLinux) {
      // The portal rejects icons over 512 pixels a side
      Uint8List? png;
      if (icon != null) {
        try {
          final codec = await instantiateImageCodecWithSize(
            await .fromUint8List(await icon.readAsBytes()),
            getTargetSize: (width, height) {
              final scale = min(1.0, 512 / max(width, height));
              return .new(
                width: (width * scale).round(),
                height: (height * scale).round(),
              );
            },
          );
          final image = (await codec.getNextFrame()).image;
          png = (await image.toByteData(format: .png))?.buffer.asUint8List();
          image.dispose();
        } catch (_) {
          // Without one if it can't be decoded
        }
      }

      await (await _portal).addNotification(
        _linuxId(roomId),
        title: title,
        body: body,
        // Dart can't make the sealed memfds the portal wants, so it gets bytes
        icon: switch (png) {
          // ignore: deprecated_member_use
          final bytes? => XdgNotificationIconData(bytes),
          null => null,
        },
        category: XdgNotificationCategory.callIncoming,
        priority: .urgent,
        displayHints: const [.persistent],
        sound: silent
            ? const XdgNotificationSoundSilent()
            : XdgNotificationSoundDefault(),
        defaultAction: "app.call",
        defaultActionTarget: target(.open).encoded,
        buttons: [
          .new(
            label: "Decline",
            action: "app.call",
            target: target(.decline).encoded,
            purpose: XdgNotificationButtonPurpose.callDecline,
          ),
          .new(
            label: "Answer",
            action: "app.call",
            target: target(.answer).encoded,
            purpose: XdgNotificationButtonPurpose.callAccept,
          ),
        ],
      );
      if (isInBackground) {
        cancelRingOut(roomId);
        final done = Completer<void>();
        ringOuts[roomId] = (
          timer: .new(expiresAt.difference(.now()), () {
            ringOuts.remove(roomId);
            miss(accountId: accountId, roomId: roomId, caller: caller)
                .catchError(
                  (Object error) =>
                      debugPrint("Couldn't show the missed call: $error"),
                )
                .whenComplete(done.complete);
          }),
          done: done,
        );
      }
      return;
    }
    if (!Platform.isAndroid) return;
    // Again, as a second push for it can, would restart its alert
    if (await isRinging(roomId, eventId: eventId)) return;

    final plugin = await _plugin;
    await plugin.show(
      id: _androidId(roomId),
      title: title,
      body: body,
      // Buttons replace the action
      payload: target(.open).encoded,
      notificationDetails: .new(
        android: .new(
          "incoming_calls",
          "Incoming calls",
          importance: .max,
          priority: .max,
          category: .call,
          fullScreenIntent: true,
          ongoing: true,
          autoCancel: false,
          sound: const UriAndroidNotificationSound(
            "content://settings/system/ringtone",
          ),
          audioAttributesUsage: .notificationRingtone,
          // FLAG_INSISTENT, ringing until the notification goes away
          additionalFlags: .fromList([4]),
          timeoutAfter: max(expiresAt.difference(.now()).inMilliseconds, 1000),
          largeIcon: icon == null ? null : FilePathAndroidBitmap(icon.path),
          actions: [
            .new(CallAction.decline.name, "Decline", cancelNotification: true),
            .new(CallAction.answer.name, "Answer", showsUserInterface: true),
          ],
        ),
      ),
    );

    // Unless answering or declining cancels it first, as it has the same ID
    await plugin.zonedSchedule(
      id: _androidId(roomId),
      scheduledDate: .from(expiresAt, UTC),
      title: "Missed call",
      body: caller,
      payload: target(.open).encoded,
      notificationDetails: const .new(android: _missedDetails),
      androidScheduleMode: .inexactAllowWhileIdle,
    );
  }

  /// Replaces the call in [roomId]'s ringing notification with a missed one.
  Future<void> miss({
    required String accountId,
    required String roomId,
    required String caller,
  }) async {
    final open = CallTarget(.open, accountId: accountId, roomId: roomId);

    if (Platform.isLinux) {
      cancelRingOut(roomId);
      await (await _portal).addNotification(
        _linuxId(roomId),
        title: "Missed call",
        body: caller,
        category: XdgNotificationCategory.callUnanswered,
        priority: .normal,
        defaultAction: "app.call",
        defaultActionTarget: open.encoded,
      );
    } else if (Platform.isAndroid) {
      final plugin = await _plugin;
      await plugin.cancel(id: _androidId(roomId));
      await plugin.show(
        id: _androidId(roomId),
        title: "Missed call",
        body: caller,
        payload: open.encoded,
        notificationDetails: const .new(android: _missedDetails),
      );
    }
  }

  /// Whether the call in [roomId], or only its invite [eventId], is ringing
  /// here, which only Android can tell.
  Future<bool> isRinging(String roomId, {String? eventId}) async =>
      Platform.isAndroid &&
      (await (await _plugin).getActiveNotifications()).any(
        (notification) =>
            notification.id == _androidId(roomId) &&
            notification.channelId == "incoming_calls" &&
            (eventId == null ||
                CallTarget.decode(notification.payload ?? "")?.eventId ==
                    eventId),
      );

  /// Stops ringing for the call in [roomId], and on Android its missed call.
  Future<void> remove(String roomId) async {
    if (Platform.isLinux) {
      cancelRingOut(roomId);
      try {
        await (await _portal).removeNotification(_linuxId(roomId));
      } catch (error) {
        debugPrint("Couldn't remove the call's notification: $error");
      }
    } else if (Platform.isAndroid) {
      await (await _plugin).cancel(id: _androidId(roomId));
    }
  }

  /// What's done with the ongoing call on Android.
  StreamSubscription<void>? ongoingActions;

  /// Shows the call the user is in, to hang up. On Android this keeps it
  /// going in the background.
  Future<void> showOngoing({
    required String roomId,
    required String roomName,
  }) async {
    if (Platform.isAndroid) {
      // Cancelling only completes once the stream ends, as starting another
      // ends it
      final previous = ongoingActions;
      ongoingActions =
          OngoingCall.start(
            "In a call",
            roomName,
            "ic_launcher_monochrome",
          ).listen(
            (action) => switch (action) {
              .hangUp =>
                ref.read(CallConnectionController.provider.notifier).leave(),
              .open => ref.openRoom(roomId),
            },
          );
      await previous?.cancel();
    } else if (Platform.isLinux) {
      await (await _portal).addNotification(
        _ongoingId,
        title: "In a call",
        body: roomName,
        category: XdgNotificationCategory.callOngoing,
        priority: .low,
        displayHints: const [.persistent],
        sound: const XdgNotificationSoundSilent(),
        defaultAction: "app.call",
        defaultActionTarget: CallTarget(
          .open,
          accountId: ref.read(ActiveAccountController.provider),
          roomId: roomId,
        ).encoded,
        buttons: [
          .new(
            label: "Hang up",
            action: "app.call",
            target: const CallTarget(.hangUp).encoded,
            purpose: XdgNotificationButtonPurpose.callHangUp,
          ),
        ],
      );
    }
  }

  Future<void> removeOngoing() async {
    if (Platform.isAndroid) {
      // Ending first, which ends the stream, so cancelling it completes
      await OngoingCall.end();
      await ongoingActions?.cancel();
      ongoingActions = null;
    } else if (Platform.isLinux) {
      await (await _portal).removeNotification(_ongoingId);
    }
  }

  static final provider = Provider<CallNotificationsHelper>(
    CallNotificationsHelper.new,
  );
}

/// Handles buttons that don't open Nexus on a background isolate, passing them
/// to a running Nexus, as only one gomuks may open the database.
@pragma("vm:entry-point")
Future<void> respondInBackground(NotificationResponse response) async {
  final target = CallTarget.decode(response.payload ?? "");
  if (target == null) return;
  final action = target.copyWith(
    action: .values.byName(response.actionId ?? CallAction.open.name),
  );
  // To a running Nexus, or else the push run that rang, which has gomuks open
  for (final isolate in [IsolatePort.app, IsolatePort.background]) {
    if (await isolate.send(action.encoded)) return;
  }

  WidgetsFlutterBinding.ensureInitialized();
  DartPluginRegistrant.ensureInitialized();
  isInBackground = true;
  final container = ProviderContainer(
    overrides: ActiveAccountController.background(target.accountId),
  );
  try {
    await container.read(CallNotificationsHelper.provider).handle(action);
  } finally {
    container.dispose();
  }
}
