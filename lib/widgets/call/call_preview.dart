import "dart:math";

import "package:collection/collection.dart";
import "package:fast_immutable_collections/fast_immutable_collections.dart";
import "package:hooks_riverpod/hooks_riverpod.dart";
import "package:material_ui/material_ui.dart";
import "package:nexus/controllers/call_connection.dart";
import "package:nexus/controllers/room_call.dart";
import "package:nexus/controllers/user.dart";
import "package:nexus/main.dart";
import "package:nexus/widgets/avatars/avatar_or_hash.dart";

/// Who's in the call in [roomId], for joining it, while the user isn't in it.
class const CallPreview(final String roomId, {super.key})
    extends ConsumerWidget {
  static const maxAvatars = 4;
  static const avatarSize = 32.0;
  static const avatarOverlap = 10.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final userIds = ref.watch(
      RoomCallController.provider(
        roomId,
      ).select((call) => call.members.map((member) => member.userId).toISet()),
    );
    if (userIds.isEmpty) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final shown = userIds.take(maxAvatars).toIList();
    final names = shown
        .take(2)
        .map(
          (userId) =>
              ref
                  .watch(
                    UserController.provider(
                      .new(roomId: roomId, userId: userId),
                    ),
                  )
                  .value
                  ?.displayName ??
              userId,
        )
        .toIList();
    final others = userIds.length - names.length;

    return Material(
      color: theme.colorScheme.surfaceContainerHigh,
      child: Padding(
        padding: const .symmetric(horizontal: 16, vertical: 8),
        child: Row(
          spacing: 12,
          children: [
            Icon(Icons.call, color: theme.colorScheme.primary),
            SizedBox(
              width:
                  avatarSize +
                  (shown.length - 1) * (avatarSize - avatarOverlap),
              height: avatarSize,
              child: Stack(
                children: shown
                    .mapIndexed(
                      (index, userId) => Positioned(
                        left: index * (avatarSize - avatarOverlap),
                        child: CallMemberAvatar(
                          roomId: roomId,
                          userId: userId,
                          dimension: avatarSize,
                        ),
                      ),
                    )
                    .toList(),
              ),
            ),
            Expanded(
              child: Text(
                switch ((names.unlockView, others)) {
                  ([final name], 0) => "$name is in the call",
                  ([final first, final last], 0) =>
                    "$first and $last are in the call",
                  (_, _) =>
                    "${names.join(", ")} and $others "
                        "${others == 1 ? "other" : "others"} are in the call",
                },
                maxLines: 2,
                overflow: .ellipsis,
              ),
            ),
            FilledButton.icon(
              onPressed: () => ref
                  .read(CallConnectionController.provider.notifier)
                  .join(roomId)
                  .onError(showError),
              icon: const Icon(Icons.call),
              label: const Text("Join"),
            ),
          ],
        ),
      ),
    );
  }
}

/// [userId]'s avatar, ringed in the background colour, so overlapping avatars
/// stay apart.
class const CallMemberAvatar({
  required final String roomId,
  required final String userId,
  required final double dimension,
  super.key,
}) extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final member = ref
        .watch(UserController.provider(.new(roomId: roomId, userId: userId)))
        .value;
    const ring = 2.0;

    return Tooltip(
      message: member?.displayName ?? userId,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainerHigh,
          borderRadius: .circular(max(dimension - 8, 0) / 2.5 + ring),
        ),
        child: Padding(
          padding: const .all(ring),
          child: AvatarOrHash(
            member?.avatarUrl,
            member?.displayName ?? userId,
            dimension: dimension - ring * 2,
          ),
        ),
      ),
    );
  }
}
