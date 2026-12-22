import "package:boring_webrtc/boring_webrtc.dart";
import "package:flutter/services.dart";
import "package:hooks_riverpod/hooks_riverpod.dart";
import "package:material_ui/material_ui.dart";
import "package:nexus/controllers/call_events.dart";
import "package:nexus/helpers/hooks/window_full_screen.dart";

/// One of [participant]'s feeds, filling the screen: their camera, or with
/// [screenShare], their screen.
class const FeedView(
  final Participant participant, {
  required final bool screenShare,
  super.key,
}) extends HookConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(CallEventsController.provider);
    useWindowFullScreen();

    final track = switch (participant.publication(
      screenShare ? .screenshare : .camera,
    )) {
      TrackPublication(muted: false, :final track) => track,
      _ => null,
    };

    return Focus(
      autofocus: true,
      onKeyEvent: (_, event) {
        if (event is KeyDownEvent && event.logicalKey == .escape) {
          Navigator.of(context).pop();
          return .handled;
        }
        return .ignored;
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Stack(
          fit: .expand,
          children: [
            if (track != null)
              VideoView(track)
            else
              Center(
                child: Text(
                  screenShare
                      ? "The screen share ended"
                      : "The camera was turned off",
                  style: const .new(color: Colors.white),
                ),
              ),
            Positioned(
              top: 16,
              right: 16,
              child: SafeArea(
                child: IconButton.filledTonal(
                  tooltip: "Exit fullscreen",
                  icon: const Icon(Icons.fullscreen_exit),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
