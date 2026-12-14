import "package:flutter/foundation.dart";
import "package:flutter/services.dart";

/// Android's side of calls, in `MainActivity` and `CallService`.
abstract final class AndroidCalls {
  static const _channel = MethodChannel("nexus/calls");

  static void _log(Object error) => debugPrint("Android call error: $error");

  /// Calls only use Bluetooth headsets with this permission.
  static Future<void> requestBluetooth() =>
      _channel.invokeMethod<bool>("requestBluetooth").catchError(_log);

  /// Starts or updates `CallService`, which keeps calls going in the
  /// background.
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

  /// Shows Nexus over the lock screen, only while a call rings.
  static Future<void> showWhenLocked(bool show) =>
      _channel.invokeMethod<void>("showWhenLocked", show).catchError(_log);

  /// Plays the user's ringtone, like call notifications do.
  static Future<void> startRinging() =>
      _channel.invokeMethod<void>("startRinging").catchError(_log);

  static Future<void> stopRinging() =>
      _channel.invokeMethod<void>("stopRinging").catchError(_log);
}
