import "package:flutter_riverpod/flutter_riverpod.dart";
import "package:livekit_client/livekit_client.dart";

/// Whether the device has an input of [kind], like `videoinput` for cameras
/// or `audioinput` for microphones, as they're plugged in and out.
class HasDeviceController(final String kind) extends StreamNotifier<bool> {
  @override
  Stream<bool> build() async* {
    yield (await Hardware.instance.enumerateDevices(type: kind)).isNotEmpty;
    yield* Hardware.instance.onDeviceChange.stream.map(
      (devices) => devices.any((device) => device.kind == kind),
    );
  }

  static final provider =
      StreamNotifierProvider.family<HasDeviceController, bool, String>(
        HasDeviceController.new,
      );
}
