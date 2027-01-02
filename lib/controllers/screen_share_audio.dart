import "package:flutter_riverpod/flutter_riverpod.dart";
import "package:nexus/controllers/shared_prefs.dart";

/// Whether sharing the screen in calls shares what other apps play too.
class ScreenShareAudioController extends AsyncNotifier<bool> {
  static const String key = "screenShareAudio";

  @override
  Future<bool> build() async =>
      await ref.watch(SharedPrefsController.provider).getBool(key) ?? true;

  Future<void> set(bool value) async {
    state = .data(value);
    await ref.read(SharedPrefsController.provider).setBool(key, value);
  }

  static final provider =
      AsyncNotifierProvider<ScreenShareAudioController, bool>(
        ScreenShareAudioController.new,
      );
}
