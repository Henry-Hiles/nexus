import "package:hooks_riverpod/hooks_riverpod.dart";
import "package:flutter_hooks/flutter_hooks.dart";
import "package:material_ui/material_ui.dart";
import "package:nexus/models/suggestion.dart";
import "package:nexus/widgets/composer/suggestion_list.dart";
import "package:nexus/controllers/members_by_status.dart";
import "package:nexus/helpers/extensions/better_when.dart";
import "package:nexus/helpers/extensions/get_localpart.dart";
import "package:nexus/helpers/extensions/escape_link_text.dart";
import "package:nexus/helpers/extensions/weighted_search.dart";
import "package:nexus/models/content/membership.dart";
import "package:nexus/widgets/avatars/avatar_or_hash.dart";

class const UserOverlay(
  final String query, {
  required final String roomId,
  required final void Function(String markdown) onPick,
  required final ObjectRef<SuggestionKeyHandler?> keyHandler,
  super.key,
}) extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) => ref
      .watch(
        MembersByStatusController.provider(.new(roomId: roomId, status: .join)),
      )
      .betterWhen(
        loading: SizedBox.shrink,
        data: (members) => SuggestionList(
          query,
          keyHandler: keyHandler,
          members
              .search(
                query,
                (member) => [
                  if (member.content case MembershipContent(:final displayName))
                    (displayName, 2),
                  (member.stateKey, 1),
                ],
              )
              .map(
                (member) => switch (member.content) {
                  MembershipContent(:final displayName, :final avatarUrl) =>
                    Suggestion(
                      leading: AvatarOrHash(
                        avatarUrl,
                        displayName ?? member.stateKey!.localpart!,
                      ),
                      title: displayName ?? member.stateKey!.localpart!,
                      subtitle: member.stateKey,
                      onSelect: () => onPick(
                        "[@${(displayName ?? member.stateKey!.localpart!).escapedLinkText}](matrix:u/${member.stateKey!.substring(1)})",
                      ),
                    ),
                  _ => null,
                },
              )
              .nonNulls
              .toList(),
        ),
      );
}
