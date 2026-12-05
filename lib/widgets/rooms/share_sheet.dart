import "package:better_share_handler/better_share_handler.dart";
import "package:file_selector/file_selector.dart";
import "package:hooks_riverpod/hooks_riverpod.dart";
import "package:material_ui/material_ui.dart";
import "package:nexus/controllers/attachment.dart";
import "package:nexus/controllers/composer_draft.dart";
import "package:nexus/controllers/sidebar_page.dart";
import "package:nexus/helpers/extensions/focus_room.dart";
import "package:nexus/models/composer_params.dart";
import "package:nexus/widgets/rooms/room_picker_sheet.dart";

class const ShareSheet(final SharedMedia media, {super.key})
    extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final text = media.content ?? "";
    // The composer takes one attachment
    final file = media.attachments?.nonNulls.firstOrNull;

    Future<void> shareTo(String roomId) async {
      final container = ProviderScope.containerOf(context);
      Navigator.of(context).popUntil((route) => route.isFirst);
      await container.focusRoom(roomId);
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

      if (file != null) {
        await container
            .read(
              AttachmentController.provider((
                composer: composer,
                editingRowId: null,
              )).notifier,
            )
            .add(XFile(file.path));
      }
    }

    return RoomPickerSheet(
      title: Text(switch ((file, text.isNotEmpty)) {
        (_?, _) => "Share File",
        (null, true) => "Share Text",
        (null, false) => "Share",
      }),
      onPick: shareTo,
    );
  }
}
