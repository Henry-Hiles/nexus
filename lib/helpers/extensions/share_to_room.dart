import "package:flutter_riverpod/experimental/mutation.dart";
import "package:nexus/controllers/composer_draft.dart";
import "package:nexus/controllers/sidebar_page.dart";
import "package:nexus/helpers/extensions/focus_room.dart";
import "package:nexus/models/composer_params.dart";

extension ShareToRoom on MutationTarget {
  /// Opens [roomId], adding [text] to its composer draft as a new message.
  ///
  /// Returns the room's composer, so an attachment can be added to it.
  Future<ComposerParams> shareToRoom(String roomId, {String text = ""}) async {
    await focusRoom(roomId);
    container.read(SidebarPageController.provider.notifier).set(.rooms);

    final ComposerParams composer = (roomId: roomId, threadRoot: null);
    final draftProvider = ComposerDraftController.provider(composer);
    // Shares go in a new message, not an edit
    if (container.read(draftProvider).isEditing) {
      container.read(draftProvider.notifier).dismiss();
    }

    if (text.isNotEmpty) {
      container
          .read(draftProvider.notifier)
          .update(
            (draft) => draft.copyWith(
              text: draft.text.isEmpty ? text : "${draft.text}\n$text",
              textReplacements: draft.textReplacements + 1,
            ),
          );
    }

    return composer;
  }
}
