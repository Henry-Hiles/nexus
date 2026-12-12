import "package:flutter/foundation.dart";
import "package:flutter/services.dart";

/// Android's side of calls, in `MainActivity` and `CallService`.
abstract final class AndroidCalls {
  static const _channel = MethodChannel("nexus/calls");

  static void _log(Object error) => debugPrint("Android call error: $error");

  /// Calls only use Bluetooth headsets with this permission.
  static Future<void> requestBluetooth() =>
      _channel.invokeMethod<bool>("requestBluetooth").catchError(_log);

  /// Starts or updates `CallService`, which keeps the call going in the
  /// background, and shows it with a button to hang up, which [onHangUp]
  /// handles, as [onOpen] does tapping it.
  static Future<void> startService({
    required String roomName,
    required bool camera,
    required bool screen,
    required VoidCallback onHangUp,
    required VoidCallback onOpen,
  }) {
    _channel.setMethodCallHandler((call) async {
      switch (call.method) {
        case "hangUp":
          onHangUp();
        case "open":
          onOpen();
      }
    });
    return _channel.invokeMethod<void>("startService", {
      "room_name": roomName,
      "camera": camera,
      "screen": screen,
    });
  }

  static Future<void> stopService() {
    _channel.setMethodCallHandler(null);
    return _channel.invokeMethod<void>("stopService");
  }

  /// Shows Nexus over the lock screen, only while a call rings, as it would
  /// otherwise be usable without unlocking.
  static Future<void> showWhenLocked(bool show) =>
      _channel.invokeMethod<void>("showWhenLocked", show).catchError(_log);

  /// Plays the user's ringtone, like call notifications do.
  static Future<void> startRinging() =>
      _channel.invokeMethod<void>("startRinging").catchError(_log);

  static Future<void> stopRinging() =>
      _channel.invokeMethod<void>("stopRinging").catchError(_log);
}
