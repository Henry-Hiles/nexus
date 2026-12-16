import "package:flutter_riverpod/flutter_riverpod.dart";
import "package:nexus/controllers/attachment.dart";
import "package:nexus/controllers/bot_command_draft.dart";
import "package:nexus/controllers/rooms.dart";
import "package:nexus/helpers/extensions/get_filename.dart";
import "package:nexus/helpers/extensions/is_media.dart";
import "package:nexus/helpers/extensions/with_latest_edit.dart";
import "package:nexus/models/composer_draft.dart";
import "package:nexus/models/composer_params.dart";
import "package:nexus/models/content/message.dart";
import "package:nexus/models/relation_type.dart";
import "package:nexus/models/text_command.dart";

class ComposerDraftController(final ComposerParams composer)
    extends Notifier<ComposerDraft> {
  @override
  ComposerDraft build() => const .new();

  BotCommandDraftController get _botCommand =>
      ref.read(BotCommandDraftController.provider(composer).notifier);

  void update(ComposerDraft Function(ComposerDraft draft) update) =>
      state = update(state);

  void relate(int rowId, RelationType type) {
    if (type == .reply) {
      _restoreBeforeEdit();
      state = state.copyWith(relatedEvent: rowId, relationType: .reply);
      return;
    }

    // Keeps the changes made so far
    if (state.isEditing && state.relatedEvent == rowId) return;

    final event = ref
        .read(RoomsController.provider)[composer.roomId]
        ?.withLatestEdit(rowId);
    final content = event?.content;
    // Edit sources start with text commands, like "/me "
    final (:commands, :text) = TextCommand.parse(
      event?.localContent?.editSource ??
          switch (content) {
            TextMessageContent(:final body) => body,
            // Media's body is its filename unless it has a caption
            final MessageContent content when content.isMedia =>
              content.caption ?? "",
            _ => "",
          },
    );

    state = .new(
      text: text,
      textCommands: commands,
      relatedEvent: rowId,
      relationType: .edit,
      beforeEdit:
          state.beforeEdit ??
          (
            draft: state,
            botCommand: ref.read(BotCommandDraftController.provider(composer)),
          ),
    );
    ref
        .read(
          AttachmentController.provider((
            composer: composer,
            editingRowId: rowId,
          )).notifier,
        )
        .set(
          content is MessageContent && content.isMedia
              ? (content.displayFilename ?? "Attachment", content)
              : null,
        );
    _botCommand.clear();
  }

  /// Adds [source], formatted like an edit source, to the end of the draft,
  /// turning its text commands back into the composer's own.
  void append(String source) {
    final (:commands, :text) = TextCommand.parse(source);

    state = state.copyWith(
      text: state.text.isEmpty ? text : "${state.text}\n$text",
      textCommands: commands.fold(
        state.textCommands,
        (all, command) => command.addTo(all),
      ),
      textReplacements: state.textReplacements + 1,
    );
  }

  void dismiss() {
    if (state.isEditing) return _restoreBeforeEdit();
    state = state.copyWith(relatedEvent: null);
  }

  void _restoreBeforeEdit() {
    if (state.beforeEdit case (:final draft, :final botCommand)) {
      state = draft;
      _botCommand.set(botCommand);
    }
  }

  static final provider =
      NotifierProvider.family<
        ComposerDraftController,
        ComposerDraft,
        ComposerParams
      >(ComposerDraftController.new);
}
