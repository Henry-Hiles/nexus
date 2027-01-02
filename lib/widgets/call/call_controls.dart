import "dart:io";

import "package:boring_webrtc/boring_webrtc.dart";
import "package:collection/collection.dart";
import "package:hooks_riverpod/hooks_riverpod.dart";
import "package:m3e_buttons/m3e_buttons.dart";
import "package:m3e_menu/m3e_menu.dart";
import "package:material_ui/material_ui.dart";
import "package:nexus/controllers/call_connection.dart";
import "package:nexus/controllers/call_events.dart";
import "package:nexus/controllers/media_devices.dart";
import "package:nexus/controllers/screen_share_audio.dart";
import "package:nexus/controllers/selected_device.dart";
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
    final sharing = participant.isEnabled(.screenshare);
    final shareAudio =
        ref.watch(ScreenShareAudioController.provider).value ?? true;

    void run(Future<Object?> action) => action.then<void>(
      (_) {},
      onError: (Object error) {
        // Not an error, as the user cancelled
        if (error is! WebrtcError_PermissionDenied) showError(error);
      },
    );

    Future<void> select(Kind kind, String id) =>
        ref.read(SelectedDeviceController.provider(kind).notifier).set(id);

    String nameOf(Device device) =>
        device.name ??
        switch (device.facing) {
          .front => "Front camera",
          .back => "Back camera",
          null => "Camera",
        };

    // The devices of a kind, where the user can pick between them, whether
    // there are any, and which one calls use
    ({List<Device>? pickable, bool present, String? used}) devicesOf(
      Kind kind,
    ) {
      final devices = ref.watch(MediaDevicesController.provider(kind)).value;
      final picked = ref.watch(SelectedDeviceController.provider(kind)).value;
      final listed = switch (devices) {
        Devices_Listed(field0: final listed)
            when AudioDevices.canSelect(kind) =>
          listed,
        _ => null,
      };
      return (
        pickable: listed,
        present: switch (devices) {
          Devices_Listed(field0: final listed) => listed.isNotEmpty,
          Devices_Unlisted(:final present) => present,
          null => true,
        },
        used:
            (listed?.firstWhereOrNull((device) => device.id == picked) ??
                    listed?.firstWhereOrNull((device) => device.default_) ??
                    listed?.firstOrNull)
                ?.id,
      );
    }

    // m3e_buttons colours menu items like the button, on a surface-coloured
    // menu, which leaves filled buttons' items unreadable
    final menuDecoration = M3ESplitButtonDecoration(
      menuForegroundColor: theme.colorScheme.onSurface,
    );

    // Turns a microphone or camera on and off, picking which where it can
    Widget toggle(
      Kind kind, {
      required bool on,
      required IconData icon,
      required IconData offIcon,
      required ({String on, String off, String missing}) tooltips,
      required String pickTooltip,
      required void Function(String? used) onPressed,
      required void Function(String id) onPicked,
    }) {
      final (:pickable, :present, :used) = devicesOf(kind);
      final tooltip = on
          ? tooltips.on
          : present
          ? tooltips.off
          : tooltips.missing;
      if (pickable == null) {
        return IconButton.filledTonal(
          isSelected: !on,
          tooltip: tooltip,
          icon: Icon(icon),
          selectedIcon: Icon(offIcon),
          onPressed: on || present ? () => onPressed(used) : null,
        );
      }
      return M3ESplitButton<String>(
        style: on ? .tonal : .filled,
        decoration: menuDecoration,
        leadingIcon: on ? icon : offIcon,
        leadingTooltip: tooltip,
        trailingTooltip: pickTooltip,
        enabled: on || present,
        selectedValue: used,
        items: [
          for (final device in pickable)
            M3ESplitButtonItem(value: device.id, child: nameOf(device)),
        ],
        onPressed: () => onPressed(used),
        onSelected: onPicked,
      );
    }

    final speakers = devicesOf(.speaker);

    // One row, which the panel's height has room for, shrunk where it's narrow
    return FittedBox(
      fit: .scaleDown,
      child: Row(
        mainAxisSize: .min,
        spacing: 8,
        children: [
          toggle(
            .microphone,
            on: micOn,
            icon: Icons.mic,
            offIcon: Icons.mic_off,
            tooltips: (
              on: "Mute",
              off: "Unmute",
              missing: "No microphone found",
            ),
            pickTooltip: "Choose microphone",
            onPressed: (_) => run(room.setMicrophoneEnabled(!micOn)),
            onPicked: (id) => run(select(.microphone, id)),
          ),
          toggle(
            .camera,
            on: cameraOn,
            icon: Icons.videocam,
            offIcon: Icons.videocam_off,
            tooltips: (
              on: "Turn camera off",
              off: "Turn camera on",
              missing: "No camera found",
            ),
            pickTooltip: "Choose camera",
            onPressed: (used) =>
                run(room.setCameraEnabled(!cameraOn, used, const .new())),
            onPicked: (id) => run(() async {
              await select(.camera, id);
              if (cameraOn) await room.setCameraEnabled(true, id, const .new());
            }()),
          ),
          if (speakers.pickable case final pickable? when pickable.isNotEmpty)
            M3EMenuAnchor(
              builder: (context, controller, _) => IconButton.filledTonal(
                tooltip: "Choose speaker",
                icon: const Icon(Icons.volume_up),
                onPressed: () =>
                    controller.isOpen ? controller.close() : controller.open(),
              ),
              menuChildren: [
                M3EMenuGroup(
                  children: [
                    for (final device in pickable)
                      M3ERadioMenuButton<String>(
                        value: device.id,
                        groupValue: speakers.used,
                        onChanged: (id) {
                          if (id != null) run(select(.speaker, id));
                        },
                        child: Text(nameOf(device)),
                      ),
                  ],
                ),
              ],
            ),
          if (canShareScreen)
            M3ESplitButton<bool>(
              style: sharing ? .filled : .tonal,
              decoration: menuDecoration,
              leadingIcon: sharing
                  ? Icons.stop_screen_share
                  : Icons.screen_share,
              leadingTooltip: sharing
                  ? "Stop sharing your screen"
                  : "Share your screen",
              trailingTooltip: "Choose whether to share audio",
              selectedValue: shareAudio,
              items: const [
                M3ESplitButtonItem(value: true, child: "With audio"),
                M3ESplitButtonItem(value: false, child: "Without audio"),
              ],
              onPressed: () => run(
                ref
                    .read(CallConnectionController.provider.notifier)
                    .shareScreen(enabled: !sharing),
              ),
              onSelected: (audio) => run(
                ref
                    .read(CallConnectionController.provider.notifier)
                    .shareScreenAudio(audio),
              ),
            ),
          IconButton.filled(
            tooltip: "Leave call",
            style: IconButton.styleFrom(
              backgroundColor: theme.colorScheme.error,
              foregroundColor: theme.colorScheme.onError,
            ),
            icon: const Icon(Icons.call_end),
            onPressed: ref
                .read(CallConnectionController.provider.notifier)
                .leave,
          ),
        ],
      ),
    );
  }
}
