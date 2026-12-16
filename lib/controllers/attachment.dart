import "package:file_selector/file_selector.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";
import "package:nexus/controllers/client.dart";
import "package:nexus/controllers/rooms.dart";
import "package:nexus/models/content/content.dart";
import "package:nexus/models/content/message.dart";
import "package:nexus/models/composer_params.dart";

typedef AttachmentParams = ({ComposerParams composer, int? editingRowId});

class AttachmentController(final AttachmentParams params)
    extends Notifier<(String, MessageContent?)?> {
  @override
  Null build() => null;

  Future<void> add(XFile file) async {
    state = (file.name, null);

    final isEncrypted = ref.read(
      RoomsController.provider.select(
        (value) =>
            value[params.composer.roomId]
                ?.state[EventType.encryption.type]
                ?.isNotEmpty ==
            true,
      ),
    );

    final content = await ref
        .read(ClientController.provider.notifier)
        .uploadMedia(
          .new(path: file.path, encrypt: isEncrypted, filename: file.name),
        );

    state = (file.name, content);
  }

  void set((String, MessageContent?)? attachment) => state = attachment;

  void setSpoiler({required bool spoiler, String? reason}) {
    if (state case (final name, final content?)) {
      final reasonOrNull = spoiler && reason?.trim().isNotEmpty == true
          ? reason
          : null;
      state = (
        name,
        switch (content) {
          ImageMessageContent() => content.copyWith(
            spoiler: spoiler ? true : null,
            spoilerReason: reasonOrNull,
          ),
          VideoMessageContent() => content.copyWith(
            spoiler: spoiler ? true : null,
            spoilerReason: reasonOrNull,
          ),
          AudioMessageContent() => content.copyWith(
            spoiler: spoiler ? true : null,
            spoilerReason: reasonOrNull,
          ),
          _ => content,
        },
      );
    }
  }

  static final provider =
      NotifierProvider.family<
        AttachmentController,
        (String, MessageContent?)?,
        AttachmentParams
      >(AttachmentController.new);
}
