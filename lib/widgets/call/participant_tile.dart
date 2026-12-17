import "dart:math";

import "package:collection/collection.dart";
import "package:flutter_hooks/flutter_hooks.dart";
import "package:hooks_riverpod/hooks_riverpod.dart";
import "package:livekit_client/livekit_client.dart";
import "package:material_ui/material_ui.dart";
import "package:material_adaptive_sheets/material_adaptive_sheets.dart";
import "package:nexus/controllers/client_state.dart";
import "package:nexus/controllers/room_call.dart";
import "package:nexus/controllers/user.dart";
import "package:nexus/widgets/avatars/avatar_or_hash.dart";
import "package:nexus/widgets/call/feed_view.dart";

/// One of a call participant's feeds: their camera, or with [screenShare],
/// their screen.
class const ParticipantTile(
  final Participant participant, {
  required final String roomId,
  final bool screenShare = false,
  super.key,
}) extends HookConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    useListenable(participant);
    final theme = Theme.of(context);

    final userId = participant is LocalParticipant
        ? ref.watch(
            ClientStateController.provider.select((state) => state?.userId),
          )
        : ref.watch(
            RoomCallController.provider(roomId).select(
              (call) => call.members
                  .firstWhereOrNull(
                    (member) => member.identity == participant.identity,
                  )
                  ?.userId,
            ),
          );
    final member = switch (userId) {
      final userId? =>
        ref
            .watch(
              UserController.provider(.new(roomId: roomId, userId: userId)),
            )
            .value,
      null => null,
    };
    final name = member?.displayName ?? userId ?? "Unknown participant";

    final publication = participant.getTrackPublicationBySource(
      screenShare ? .screenShareVideo : .camera,
    );
    final track = switch (publication) {
      TrackPublication(:final VideoTrack track, muted: false) => track,
      _ => null,
    };

    return Semantics(
      label: screenShare ? "$name's screen" : name,
      container: true,
      child: AnimatedContainer(
        duration: const .new(milliseconds: 150),
        decoration: BoxDecoration(
          // A step above the call panel, which is surfaceContainer on mobile
          color: context.isDesktop
              ? theme.colorScheme.surfaceContainer
              : theme.colorScheme.surfaceContainerHighest,
          borderRadius: .circular(16),
        ),
        // In front, as a decoration's border leaves a gap around the video
        foregroundDecoration: BoxDecoration(
          borderRadius: .circular(16),
          border: .all(
            width: 3,
            color: participant.isSpeaking && !screenShare
                ? theme.colorScheme.primary
                : Colors.transparent,
          ),
        ),
        clipBehavior: .antiAlias,
        child: Stack(
          fit: .expand,
          children: [
            if (track != null)
              VideoTrackRenderer(track, fit: screenShare ? .contain : .cover)
            else
              LayoutBuilder(
                builder: (context, constraints) {
                  final size = constraints.biggest;
                  final top = (size.height - 40 - 32).clamp(0.0, 40.0);
                  final space = min(size.width, size.height - 40 - top) - 8;

                  return Padding(
                    padding: .only(top: top, bottom: 40),
                    child: Center(
                      child: AvatarOrHash(
                        member?.avatarUrl,
                        name,
                        dimension: space.clamp(16, 96),
                      ),
                    ),
                  );
                },
              ),
            if (track != null)
              Positioned(
                top: 8,
                right: 8,
                child: IconButton.filledTonal(
                  tooltip: "Fullscreen",
                  icon: const Icon(Icons.fullscreen),
                  onPressed: () =>
                      Navigator.of(context, rootNavigator: true).push(
                        MaterialPageRoute<void>(
                          builder: (_) =>
                              FeedView(participant, screenShare: screenShare),
                        ),
                      ),
                ),
              ),
            Positioned(
              left: 8,
              bottom: 8,
              right: 8,
              child: Align(
                alignment: .centerLeft,
                child: Container(
                  padding: const .symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surface.withValues(alpha: 0.8),
                    borderRadius: .circular(8),
                  ),
                  child: Row(
                    mainAxisSize: .min,
                    spacing: 4,
                    children: [
                      if (userId == null)
                        Icon(
                          Icons.warning,
                          size: 16,
                          semanticLabel: "Not in the call",
                          color: theme.colorScheme.error,
                        )
                      else if (screenShare)
                        const Icon(Icons.screen_share, size: 16)
                      else if (participant.isMuted)
                        Icon(
                          Icons.mic_off,
                          size: 16,
                          semanticLabel: "Muted",
                          color: theme.colorScheme.error,
                        ),
                      Flexible(
                        child: Text(
                          participant is LocalParticipant
                              ? "$name (you)"
                              : name,
                          maxLines: 1,
                          overflow: .ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
