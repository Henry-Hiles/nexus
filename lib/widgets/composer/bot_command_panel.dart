import "package:fast_immutable_collections/fast_immutable_collections.dart";
import "package:flutter/scheduler.dart";
import "package:flutter_hooks/flutter_hooks.dart";
import "package:hooks_riverpod/hooks_riverpod.dart";
import "package:material_ui/material_ui.dart";
import "package:nexus/models/composer_params.dart";
import "package:nexus/controllers/bot_argument_suggestions.dart";
import "package:nexus/controllers/bot_command_draft.dart";
import "package:nexus/models/bot_argument_suggestion.dart";
import "package:nexus/models/bot_command.dart";
import "package:nexus/models/suggestion.dart";
import "package:nexus/models/text_command.dart";
import "package:nexus/widgets/avatars/avatar_or_hash.dart";
import "package:nexus/widgets/composer/suggestion_list.dart";

class const BotCommandPanel(
  final ComposerParams composer, {
  required final IList<BotCommand> commands,
  required final IList<TextCommand> textCommands,
  required final TextEditingController controller,
  required final void Function(BotCommand command) onPick,
  required final void Function(TextCommand command) onPickText,
  required final ObjectRef<SuggestionKeyHandler?> keyHandler,
  super.key,
}) extends HookConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final draftProvider = BotCommandDraftController.provider(composer);
    final suggestionsProvider = BotArgumentSuggestionsController.provider(
      composer,
    );

    final text = useState(controller.text);
    useEffect(() {
      void update() {
        if (SchedulerBinding.instance.schedulerPhase == .persistentCallbacks) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (context.mounted) text.value = controller.text;
          });
        } else {
          text.value = controller.text;
        }
      }

      controller.addListener(update);
      return () => controller.removeListener(update);
    }, [controller]);

    Widget commandAvatar(BotCommand command) =>
        AvatarOrHash(command.botAvatar, command.botName, dimension: 32);

    return TextFieldTapRegion(
      child: switch (ref.watch(draftProvider)) {
        null => SuggestionList(text.value, keyHandler: keyHandler, [
          ...textCommands
              .where((command) => command.completes(text.value))
              .map(
                (command) => Suggestion(
                  leading: AvatarOrHash(null, "gomuks", dimension: 32),
                  title: command.prefix,
                  subtitle: "gomuks · ${command.description}",
                  onSelect: () => onPickText(command),
                ),
              ),
          ...commands
              .where((command) => command.completes(text.value))
              .map(
                (command) => Suggestion(
                  leading: commandAvatar(command),
                  title: command.prefix,
                  subtitle: command.about,
                  onSelect: () => onPick(command),
                ),
              ),
        ]),
        final draft => SuggestionList(
          // A new parameter, or new text in it, starts at the top
          switch (draft.focusedParameter) {
            final parameter? => (parameter.key, draft.texts[parameter.key]),
            null => null,
          },
          keyHandler: keyHandler,
          header: [
            ListTile(
              leading: commandAvatar(draft.command),
              title: Text(draft.command.prefix),
              subtitle: Text(
                draft.command.about,
                maxLines: 1,
                overflow: .ellipsis,
              ),
            ),
            if (draft.focusedParameter case final parameter?)
              ListTile(
                title: Text(
                  parameter.key,
                  style: .new(color: theme.colorScheme.primary),
                ),
                subtitle: switch ((
                  draft.errors[parameter.key],
                  parameter.description,
                )) {
                  (final error?, _) => Text(
                    error,
                    style: .new(color: theme.colorScheme.error),
                  ),
                  (null, final description?) => Text(description),
                  (null, null) => null,
                },
                trailing: Text(
                  parameter.schema.label,
                  style: theme.textTheme.labelSmall,
                ),
              ),
          ],
          footer: [
            if (draft.hiddenOptions.isNotEmpty)
              Padding(
                padding: .all(8),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: .center,
                  children: [
                    Text("Optional", style: theme.textTheme.labelMedium),
                    ...draft.hiddenOptions.map(
                      (option) => ActionChip(
                        avatar: Icon(Icons.add),
                        label: Text(option.key),
                        tooltip: option.description,
                        onPressed: () => ref
                            .read(draftProvider.notifier)
                            .addOption(option.key),
                      ),
                    ),
                  ],
                ),
              ),
          ],
          ref
              .watch(suggestionsProvider)
              .map(
                (suggestion) => Suggestion(
                  leading: switch (suggestion) {
                    BotArgumentSuggestion(room: _?) => AvatarOrHash(
                      suggestion.avatar,
                      suggestion.title,
                      fallback: Icon(Icons.numbers),
                    ),
                    BotArgumentSuggestion(subtitle: _?) => AvatarOrHash(
                      suggestion.avatar,
                      suggestion.title,
                    ),
                    _ => null,
                  },
                  title: suggestion.title,
                  subtitle: suggestion.subtitle,
                  onSelect: () =>
                      ref.read(suggestionsProvider.notifier).pick(suggestion),
                ),
              )
              .toList(),
        ),
      },
    );
  }
}
