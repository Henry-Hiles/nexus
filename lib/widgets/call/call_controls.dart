import "dart:io";

import "package:flutter_hooks/flutter_hooks.dart";
import "package:flutter_webrtc/flutter_webrtc.dart";
import "package:hooks_riverpod/hooks_riverpod.dart";
import "package:livekit_client/livekit_client.dart";
import "package:material_ui/material_ui.dart";
import "package:nexus/controllers/call_connection.dart";
import "package:nexus/controllers/has_device.dart";
import "package:nexus/helpers/desktop_platform.dart";
import "package:nexus/main.dart";
import "package:nexus/widgets/call/screen_share_picker.dart";

/// Microphone, camera, screen sharing and leaving, for the call the user is in.
class const CallControls(final LocalParticipant participant, {super.key})
    extends HookConsumerWidget {
  /// Screen sharing on iOS needs a broadcast extension, which we don't have
  /// yet.
  static bool get canShareScreen => !Platform.isIOS;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    useListenable(participant);
    final theme = Theme.of(context);

    final micOn = participant.isMicrophoneEnabled();
    final cameraOn = participant.isCameraEnabled();
    final hasMicrophone =
        ref.watch(HasDeviceController.provider("audioinput")).value ?? true;
    final hasCamera =
        ref.watch(HasDeviceController.provider("videoinput")).value ?? true;
    final sharing = participant.isScreenShareEnabled();

    void run(Future<Object?> action) =>
        action.then<void>((_) {}, onError: showError);

    Future<void> shareScreen() async {
      if (sharing) return run(participant.setScreenShareEnabled(false));
      final connection = ref.read(CallConnectionController.provider.notifier);
      // Android and some desktops ask which screen themselves
      if (!isDesktopPlatform || await desktopCapturer.systemPicksSource()) {
        return run(connection.shareScreen());
      }

      if (!context.mounted) return;
      final sourceId = await showDialog<String>(
        context: context,
        builder: (_) => const ScreenSharePicker(),
      );
      if (sourceId == null) return;
      run(
        connection.shareScreen(
          CallConnectionController.screenShareCapture.copyWith(
            sourceId: sourceId,
          ),
        ),
      );
    }

    return Wrap(
      alignment: .center,
      spacing: 8,
      runSpacing: 8,
      children: [
        IconButton.filledTonal(
          isSelected: !micOn,
          tooltip: micOn
              ? "Mute"
              : hasMicrophone
              ? "Unmute"
              : "No microphone found",
          icon: const Icon(Icons.mic),
          selectedIcon: const Icon(Icons.mic_off),
          onPressed: micOn || hasMicrophone
              ? () => run(participant.setMicrophoneEnabled(!micOn))
              : null,
        ),
        IconButton.filledTonal(
          isSelected: !cameraOn,
          tooltip: cameraOn
              ? "Turn camera off"
              : hasCamera
              ? "Turn camera on"
              : "No camera found",
          icon: const Icon(Icons.videocam),
          selectedIcon: const Icon(Icons.videocam_off),
          onPressed: cameraOn || hasCamera
              ? () => run(participant.setCameraEnabled(!cameraOn))
              : null,
        ),
        if (canShareScreen)
          IconButton.filledTonal(
            isSelected: sharing,
            tooltip: sharing ? "Stop sharing your screen" : "Share your screen",
            icon: const Icon(Icons.screen_share),
            selectedIcon: const Icon(Icons.stop_screen_share),
            onPressed: shareScreen,
          ),
        IconButton.filled(
          tooltip: "Leave call",
          style: IconButton.styleFrom(
            backgroundColor: theme.colorScheme.error,
            foregroundColor: theme.colorScheme.onError,
          ),
          icon: const Icon(Icons.call_end),
          onPressed: ref.read(CallConnectionController.provider.notifier).leave,
        ),
      ],
    );
  }
}
