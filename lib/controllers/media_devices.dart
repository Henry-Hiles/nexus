import "package:boring_webrtc/boring_webrtc.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";

/// The device's microphones, speakers or cameras, as they change.
class MediaDevicesController(final Kind kind) extends StreamNotifier<Devices> {
  @override
  Stream<Devices> build() => MediaDevices.watch(kind);

  static final provider =
      StreamNotifierProvider.family<MediaDevicesController, Devices, Kind>(
        MediaDevicesController.new,
      );
}
