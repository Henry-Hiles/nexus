import "package:boring_webrtc/boring_webrtc.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";
import "package:material_ui/material_ui.dart";
import "package:nexus/controllers/shared_prefs.dart";

/// The id of the microphone, speaker or camera the user picked for calls, if
/// they did, which calls use while it's there.
class SelectedDeviceController(final Kind kind) extends AsyncNotifier<String?> {
  String get key => "selectedDevice.${kind.name}";

  @override
  Future<String?> build() async {
    final id = await ref.watch(SharedPrefsController.provider).getString(key);
    if (id != null) await use(id);
    return id;
  }

  Future<void> set(String id) async {
    state = .data(id);
    await use(id);
    await ref.read(SharedPrefsController.provider).setString(key, id);
  }

  /// Switches calls over to [id], which for cameras happens as they start.
  Future<void> use(String id) async {
    try {
      await switch (kind) {
        .microphone => AudioDevices.selectMicrophone(id),
        .speaker => AudioDevices.selectSpeaker(id),
        .camera => null,
      };
    } catch (error) {
      // Like it being unplugged since, which leaves the system's
      debugPrint("Couldn't use the ${kind.name} $id: $error");
    }
  }

  static final provider =
      AsyncNotifierProvider.family<SelectedDeviceController, String?, Kind>(
        SelectedDeviceController.new,
      );
}
