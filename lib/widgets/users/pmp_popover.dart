import "package:fast_immutable_collections/fast_immutable_collections.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";
import "package:m3e_buttons/m3e_buttons.dart";
import "package:material_ui/material_ui.dart";
import "package:nexus/controllers/user.dart";
import "package:nexus/helpers/extensions/get_localpart.dart";
import "package:nexus/helpers/extensions/show_user_popover.dart";
import "package:nexus/models/event.dart";
import "package:nexus/models/profile_response.dart";
import "package:nexus/widgets/avatars/avatar_or_hash.dart";
import "package:nexus/widgets/common/expandable_image.dart";
import "package:nexus/widgets/users/profile_parse_error.dart";

/// Shows a per-message profile, with a way to open the sender's account profile.
class const PmpPopover(final Event event, final Profile pmp, {super.key})
    extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final subtitleStyle = theme.textTheme.titleSmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final accountName =
        ref
            .watch(
              UserController.provider(
                .new(roomId: event.roomId, userId: event.sender),
              ),
            )
            .value
            ?.displayName ??
        event.sender.localpart!;
    final name = pmp.displayName ?? accountName;
    final pronouns = (pmp.pronouns)
        // TODO: Check system language (l10n)
        .where((pronoun) => pronoun.language == "en")
        .map((pronoun) => pronoun.summary)
        .toIList();

    return SingleChildScrollView(
      child: Padding(
        padding: .all(42),
        child: Column(
          spacing: 4,
          mainAxisSize: .min,
          crossAxisAlignment: .center,
          children: [
            Row(
              mainAxisAlignment: .end,
              children: [
                M3EButton(
                  onPressed: Navigator.of(context).pop,
                  child: Icon(Icons.close),
                ),
              ],
            ),
            SizedBox(height: 18),
            ExpandableImage(
              pmp.avatarUrl == null ? null : .new(mxc: pmp.avatarUrl!),
              downloadFilename: name,
              child: AvatarOrHash(pmp.avatarUrl, name, dimension: 200),
            ),
            SizedBox(height: 8),
            SelectableText(
              name,
              style: theme.textTheme.headlineLarge,
              textAlign: .center,
            ),
            SelectableText(
              "Sent by $accountName (${event.sender})",
              textAlign: .center,
              style: subtitleStyle,
            ),
            if (pronouns.isNotEmpty)
              Text(
                pronouns.join(" • "),
                textAlign: .center,
                style: subtitleStyle,
              ),
            SizedBox(height: 2),
            if (pmp.parseError case final parseError?)
              ProfileParseError(parseError),
            SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: M3EButton.icon(
                    onPressed: () => context.showUserPopover(
                      event.sender,
                      roomId: event.roomId,
                    ),
                    shape: .square,
                    style: .tonal,
                    icon: Icon(Icons.person),
                    label: Text("Open account profile"),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
