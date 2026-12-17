import "dart:math";

import "package:fast_immutable_collections/fast_immutable_collections.dart";
import "package:flutter_hooks/flutter_hooks.dart";
import "package:hooks_riverpod/hooks_riverpod.dart";
import "package:livekit_client/livekit_client.dart";
import "package:material_ui/material_ui.dart";
import "package:material_adaptive_sheets/material_adaptive_sheets.dart";
import "package:collection/collection.dart";
import "package:nexus/widgets/common/loading.dart";
import "package:nexus/controllers/call_connection.dart";
import "package:nexus/controllers/call_subscriptions.dart";
import "package:nexus/controllers/room_call.dart";
import "package:nexus/helpers/extensions/call_status.dart";
import "package:nexus/widgets/call/call_controls.dart";
import "package:nexus/widgets/call/participant_tile.dart";

/// The call the user is in, shown above the room it's in, [roomId].
class const CallPanel(final String roomId, {super.key})
    extends HookConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final livekit = ref.watch(CallConnectionController.provider).value;
    final subscriptions = ref.watch(CallSubscriptionsController.provider);
    final rooms = [?livekit, ...subscriptions.values];
    useListenable(
      useMemoized(() => Listenable.merge(rooms), [livekit, subscriptions]),
    );
    // Each member from the SFU they publish on (MSC4195)
    final participants = IList<Participant>([
      ?livekit?.localParticipant,
      ...rooms
          .expand((room) => room.remoteParticipants.values)
          .groupListsBy((participant) => participant.identity)
          .values
          .map(
            (connections) =>
                connections.firstWhereOrNull(
                  (participant) => participant.trackPublications.isNotEmpty,
                ) ??
                connections.first,
          ),
    ]);

    final theme = Theme.of(context);

    final status = livekit.callStatus;

    final encrypted = ref.watch(
      RoomCallController.provider(roomId).select((call) => call.encrypted),
    );
    final memberIdentities = ref.watch(
      RoomCallController.provider(roomId).select(
        (call) => call.members.map((member) => member.identity).toISet(),
      ),
    );

    // Anyone on the SFU without a member event, who may be eavesdropping
    final unknown = participants
        .whereType<RemoteParticipant>()
        .where(
          (participant) => !memberIdentities.contains(participant.identity),
        )
        .length;

    // Screen shares get tiles of their own
    final tiles = participants
        .expand(
          (participant) =>
              [false, if (participant.isScreenShareEnabled()) true].map(
                (screenShare) =>
                    (participant: participant, screenShare: screenShare),
              ),
        )
        .map(
          (tile) => ParticipantTile(
            tile.participant,
            key: ValueKey(tile),
            roomId: roomId,
            screenShare: tile.screenShare,
          ),
        )
        .toList();

    final notices = [
      if (unknown > 0)
        (
          icon: Icons.warning,
          text: unknown == 1
              ? "Someone who isn't in the call is connected to it"
              : "$unknown people who aren't in the call are connected to it",
          color: theme.colorScheme.error,
        ),
      if (status != null)
        (icon: null, text: status, color: null)
      else if (encrypted)
        (
          icon: Icons.lock,
          text: "End-to-end encrypted",
          color: theme.colorScheme.primary,
        ),
    ];

    return Material(
      color: context.isDesktop
          ? Colors.transparent
          : theme.colorScheme.surfaceContainer,
      child: Padding(
        padding: const .all(8),
        child: Column(
          spacing: 8,
          children: [
            ...notices.map(
              (notice) => Row(
                mainAxisAlignment: .center,
                spacing: 4,
                children: [
                  if (notice.icon case final icon?)
                    Icon(icon, size: 16, color: notice.color),
                  Flexible(
                    child: Text(
                      notice.text,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: notice.color,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: tiles.isEmpty
                  ? const Loading()
                  // As even a grid as fits, at 16:9 where there's room
                  : LayoutBuilder(
                      builder: (context, constraints) {
                        const spacing = 8.0;
                        double tileWidth(int columns) {
                          final rows = (tiles.length / columns).ceil();
                          return min(
                            (constraints.maxWidth - spacing * (columns - 1)) /
                                columns,
                            (constraints.maxHeight - spacing * (rows - 1)) /
                                rows *
                                16 /
                                9,
                          );
                        }

                        // The column count that makes the tiles biggest
                        final width = List.generate(
                          tiles.length,
                          (index) => tileWidth(index + 1),
                        ).reduce(max);

                        return Center(
                          child: Wrap(
                            spacing: spacing,
                            runSpacing: spacing,
                            alignment: .center,
                            children: tiles
                                .map(
                                  (tile) => SizedBox(
                                    width: width,
                                    height: width * 9 / 16,
                                    child: tile,
                                  ),
                                )
                                .toList(),
                          ),
                        );
                      },
                    ),
            ),
            if (livekit?.localParticipant case final local?)
              CallControls(local),
          ],
        ),
      ),
    );
  }
}
