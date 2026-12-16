import "package:collection/collection.dart";
import "package:hooks_riverpod/hooks_riverpod.dart";
import "package:flutter_hooks/flutter_hooks.dart";
import "package:material_ui/material_ui.dart";
import "package:nexus/models/tagger_option.dart";
import "package:nexus/widgets/composer/overlays/tagger_options.dart";
import "package:nexus/controllers/all_emoji.dart";
import "package:nexus/helpers/extensions/better_when.dart";
import "package:nexus/helpers/extensions/weighted_search.dart";
import "package:nexus/models/content/image_pack.dart";
import "package:nexus/models/image_pack.dart";

class const EmojiOverlay(
  final String query, {
  required final String roomId,
  required final void Function(String markdown) onPick,
  required final ObjectRef<TaggerKeyHandler?> keyHandler,
  super.key,
}) extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) => ref
      .watch(AllEmojiController.provider(roomId))
      .betterWhen(
        loading: SizedBox.shrink,
        data: (emojis) => TaggerOptions(
          query,
          keyHandler: keyHandler,
          emojis
              .map((element) => element.emojis)
              .flattened
              .search(
                query,
                (emoji) => [
                  ...emoji.aliases.map((alias) => (alias, 3)),
                  ...emoji.tags.map((tag) => (tag, 2)),
                  (emoji.description, 1),
                ],
              )
              .map(
                (emoji) => TaggerOption(
                  leading: SizedBox.square(
                    dimension: 28,
                    child: FittedBox(child: emoji.widget),
                  ),
                  title: emoji.aliases.first,
                  subtitle: emoji.description,
                  onSelect: () => onPick(
                    emoji.value.startsWith("mxc://")
                        ? ImagePack.emojiMarkdown(
                            emoji.aliases.first,
                            emoji.value,
                            description: switch (emoji.data) {
                              PackImage(:final body) => body,
                              _ => null,
                            },
                          )
                        : emoji.value,
                  ),
                ),
              )
              .toList(),
        ),
      );
}
