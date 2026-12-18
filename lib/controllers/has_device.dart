import "package:boring_livekit/boring_livekit.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";

/// Whether the device has a [kind] of device, like a camera.
class HasDeviceController(final DeviceKind kind) extends StreamNotifier<bool> {
  @override
  Stream<bool> build() => Devices.presence(kind);

  static final provider =
      StreamNotifierProvider.family<HasDeviceController, bool, DeviceKind>(
        HasDeviceController.new,
      );
}
