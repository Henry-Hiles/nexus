import "package:better_share_handler/better_share_handler.dart";
import "package:file_selector/file_selector.dart";
import "package:hooks_riverpod/hooks_riverpod.dart";
import "package:material_ui/material_ui.dart";
import "package:nexus/controllers/attachment.dart";
import "package:nexus/helpers/extensions/share_to_room.dart";
import "package:nexus/widgets/rooms/room_picker_sheet.dart";

class const ShareSheet(final SharedMedia media, {super.key})
    extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final text = media.content ?? "";
    // The composer takes one attachment
    final file = media.attachments?.nonNulls.firstOrNull;

    return RoomPickerSheet(
      title: Text(switch ((file, text.isNotEmpty)) {
        (_?, _) => "Share File",
        (null, true) => "Share Text",
        (null, false) => "Share",
      }),
      onPick: (roomId) async {
        final container = ProviderScope.containerOf(context);
        Navigator.of(context).popUntil((route) => route.isFirst);
        final composer = await container.shareToRoom(roomId, text: text);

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
      },
    );
  }
}
