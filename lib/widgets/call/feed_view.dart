import "package:flutter/services.dart";
import "package:flutter_hooks/flutter_hooks.dart";
import "package:livekit_client/livekit_client.dart";
import "package:material_ui/material_ui.dart";
import "package:nexus/helpers/hooks/window_full_screen.dart";

/// One of [participant]'s feeds, filling the screen: their camera, or with
/// [screenShare], their screen.
class const FeedView(
  final Participant participant, {
  required final bool screenShare,
  super.key,
}) extends HookWidget {
  @override
  Widget build(BuildContext context) {
    useListenable(participant);
    useWindowFullScreen();

    final track = switch (participant.getTrackPublicationBySource(
      screenShare ? .screenShareVideo : .camera,
    )) {
      TrackPublication(:final VideoTrack track, muted: false) => track,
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
              VideoTrackRenderer(track, fit: .contain)
            else
              Center(
                child: Text(
                  screenShare
                      ? "The screen share ended"
                      : "The camera was turned off",
                  style: const TextStyle(color: Colors.white),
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
