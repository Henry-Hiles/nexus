import "dart:async";
import "dart:io";
import "dart:math";
import "dart:typed_data";
import "dart:ui";

import "package:flutter_local_notifications/flutter_local_notifications.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";
import "package:material_ui/material_ui.dart";
import "package:nexus/controllers/active_account.dart";
import "package:nexus/controllers/call_connection.dart";
import "package:nexus/controllers/client.dart";
import "package:nexus/controllers/incoming_calls.dart";
import "package:nexus/controllers/notification.dart";
import "package:nexus/controllers/portal.dart";
import "package:nexus/helpers/android_calls.dart";
import "package:nexus/helpers/isolate_port.dart";
import "package:nexus/helpers/extensions/focus_room.dart";
import "package:nexus/main.dart";
import "package:nexus/models/call_target.dart";
import "package:timezone/timezone.dart";
import "package:xdg_desktop_portal/xdg_desktop_portal.dart";

/// Calls in the system's notifications: ringing ones, missed ones, and the
/// one the user is in, with their buttons.
class CallNotificationsHelper(final Ref ref) {
  static const _ongoingId = "call-ongoing";

  static const _missedDetails = AndroidNotificationDetails(
    "missed_calls",
    "Missed calls",
    importance: .high,
    category: .missedCall,
  );

  /// By room, so a withdrawn invite, which is another event, finds the
  /// notification of the one it withdraws.
  static String _linuxId(String roomId) => "call:$roomId";
  static int _androidId(String roomId) =>
      _linuxId(roomId).hashCode & 0x7fffffff;

  Future<XdgNotificationPortal> get _portal async =>
      (await ref.read(PortalController.provider.future)).notification;

  Future<FlutterLocalNotificationsPlugin> get _plugin =>
      ref.read(NotificationController.provider.future);

  /// Calls rung in the background on Linux, by room, which become missed
  /// calls when they ring out, as Linux notifications don't time out, and
  /// nothing else would show them as missed without Nexus open.
  final ringOuts = <String, ({Timer timer, Completer<void> done})>{};

  /// Completes once the calls rung in the background have rung out, or have
  /// been answered or declined, which background runs stay for.
  Future<void> get ringingOut =>
      Future.wait(ringOuts.values.map((ringOut) => ringOut.done.future));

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
        // With the missed call Android has scheduled for when it stops ringing
        await remove(roomId);
        // Calls are joined with the active account's client, so another
        // account's is handled by its scope once switched to
        if (accountId != ref.read(ActiveAccountController.provider)) {
          return ref
              .read(ActiveAccountController.provider.notifier)
              .switchTo(accountId, call: target);
        }
        ref.openRoom(roomId);
        if (action == .answer) await connection.join(roomId);
    }
  }

  /// Rings for the call invite [eventId], which only DMs ring for, until [expiresAt], when it becomes a missed call on Android, and on Linux
  /// in the background, where Nexus otherwise does that from sync. On Linux,
  /// [silent] leaves the ringing to Nexus.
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
      // As a PNG of at most 512 pixels a side, as the portal rejects bigger
      // icons, like most avatars
      Uint8List? png;
      if (icon != null) {
        try {
          final codec = await instantiateImageCodecWithSize(
            await ImmutableBuffer.fromUint8List(await icon.readAsBytes()),
            getTargetSize: (width, height) {
              final scale = min(1.0, 512 / max(width, height));
              return TargetImageSize(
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
        // File descriptors have to be sealed memfds, which Dart can't make,
        // so the portal makes one from the bytes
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
          timer: Timer(expiresAt.difference(.now()), () {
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
            AndroidNotificationAction(
              CallAction.decline.name,
              "Decline",
              cancelNotification: true,
            ),
            AndroidNotificationAction(
              CallAction.answer.name,
              "Answer",
              showsUserInterface: true,
            ),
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

  /// Shows that the call in [roomId] rang out or was withdrawn, in place of
  /// its ringing notification.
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

  /// Whether the call in [roomId] is ringing in a notification here, which
  /// only Android can tell.
  Future<bool> isRinging(String roomId) async =>
      Platform.isAndroid &&
      (await (await _plugin).getActiveNotifications()).any(
        (notification) => notification.id == _androidId(roomId),
      );

  /// Stops ringing for the call in [roomId], and on Android its missed call.
  Future<void> remove(String roomId) async {
    if (Platform.isLinux) {
      cancelRingOut(roomId);
      await (await _portal).removeNotification(_linuxId(roomId));
    } else if (Platform.isAndroid) {
      await (await _plugin).cancel(id: _androidId(roomId));
    }
  }

  /// Shows the call the user is in, in [roomName], to hang up. On Android it's
  /// the notification of `CallService`, which keeps the call going in the
  /// background, and needs whether the [camera] and [screen] are captured.
  Future<void> showOngoing({
    required String roomId,
    required String roomName,
    required bool camera,
    required bool screen,
  }) async {
    if (Platform.isAndroid) {
      await AndroidCalls.startService(
        roomName: roomName,
        camera: camera,
        screen: screen,
        onHangUp: ref.read(CallConnectionController.provider.notifier).leave,
        onOpen: () => ref.openRoom(roomId),
      );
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
      await AndroidCalls.stopService();
    } else if (Platform.isLinux) {
      await (await _portal).removeNotification(_ongoingId);
    }
  }

  static final provider = Provider<CallNotificationsHelper>(
    CallNotificationsHelper.new,
  );
}

/// Handles call notification buttons that don't open Nexus, like declining,
/// on a background isolate. The running Nexus handles them if there is one, as
/// a second gomuks mustn't open its database, and otherwise this starts one.
@pragma("vm:entry-point")
Future<void> respondInBackground(NotificationResponse response) async {
  final target = CallTarget.decode(response.payload ?? "");
  if (target == null) return;
  final action = target.copyWith(
    action: .values.byName(response.actionId ?? CallAction.open.name),
  );
  if (await IsolatePort.app.send(action.encoded)) return;
  // Like the push's, which rang
  await IsolatePort.background.send();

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
