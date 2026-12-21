import "dart:io";

import "package:boring_livekit/boring_livekit.dart";
import "package:hooks_riverpod/hooks_riverpod.dart";
import "package:material_ui/material_ui.dart";
import "package:nexus/controllers/call_connection.dart";
import "package:nexus/controllers/call_events.dart";
import "package:nexus/controllers/has_device.dart";
import "package:nexus/main.dart";

/// Microphone, camera, screen sharing and leaving, for the call the user is in.
class const CallControls(final Room room, {super.key}) extends ConsumerWidget {
  /// iOS needs a broadcast extension for this, which we don't have yet.
  static bool get canShareScreen => !Platform.isIOS;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(CallEventsController.provider);
    final theme = Theme.of(context);

    final participant = room.localParticipant;
    final micOn = participant.isEnabled(.microphone);
    final cameraOn = participant.isEnabled(.camera);
    final hasMicrophone =
        ref.watch(HasDeviceController.provider(.microphone)).value ?? true;
    final hasCamera =
        ref.watch(HasDeviceController.provider(.camera)).value ?? true;
    final sharing = participant.isEnabled(.screenshare);

    void run(Future<Object?> action) => action.then<void>(
      (_) {},
      onError: (Object error) {
        // Not an error, as the user cancelled
        if (error is! WebrtcError_PermissionDenied) showError(error);
      },
    );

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
              ? () => run(room.setMicrophoneEnabled(!micOn))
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
              ? () => run(room.setCameraEnabled(!cameraOn, const .new()))
              : null,
        ),
        if (canShareScreen)
          IconButton.filledTonal(
            isSelected: sharing,
            tooltip: sharing ? "Stop sharing your screen" : "Share your screen",
            icon: const Icon(Icons.screen_share),
            selectedIcon: const Icon(Icons.stop_screen_share),
            onPressed: () => run(
              ref
                  .read(CallConnectionController.provider.notifier)
                  .shareScreen(enabled: !sharing),
            ),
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
