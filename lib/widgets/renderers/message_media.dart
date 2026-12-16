import "package:material_ui/material_ui.dart";
import "package:nexus/models/content/message.dart";
import "package:nexus/widgets/players/audio.dart";
import "package:nexus/widgets/players/video.dart";
import "package:nexus/widgets/renderers/file_card.dart";
import "package:nexus/widgets/renderers/hidden_media.dart";
import "package:nexus/widgets/renderers/message_image.dart";

final class const MessageMedia(
  final MessageContent content, {

  /// Hides the media until tapped, even if it isn't a spoiler
  final bool hide = false,
  super.key,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final media = switch (content) {
      VideoMessageContent(
        :final url,
        :final info,
        :final file,
        :final filename,
        :final body,
      ) =>
        VideoPlayer(
          url,
          info,
          encrypted: file != null,
          filename: filename ?? body,
        ),
      AudioMessageContent(
        :final url,
        :final info,
        :final file,
        :final filename,
        :final body,
      ) =>
        AudioPlayer(
          url,
          info,
          encrypted: file != null,
          filename: filename ?? body,
        ),
      FileMessageContent(
        :final url,
        :final info,
        :final file,
        :final filename,
        :final body,
      ) =>
        FileCard(
          url,
          info,
          filename: filename ?? body,
          encrypted: file != null,
        ),
      ImageMessageContent(
        :final url,
        :final info,
        :final file,
        :final filename,
        :final body,
      ) =>
        MessageImage(
          url,
          info: info,
          encrypted: file != null,
          filename: filename ?? body,
        ),
      _ => SizedBox.shrink(),
    };

    return switch (content) {
      ImageMessageContent(:final spoiler, :final spoilerReason, :final info)
          when hide || spoiler == true =>
        HiddenMedia(
          media,
          spoiler: spoiler == true,
          reason: spoilerReason,
          blurHash: info?.blurHash,
          width: info?.width,
          height: info?.height,
          size: info?.size,
        ),
      VideoMessageContent(:final spoiler, :final spoilerReason, :final info)
          when hide || spoiler == true =>
        HiddenMedia(
          media,
          spoiler: spoiler == true,
          reason: spoilerReason,
          blurHash: info?.blurHash,
          width: info?.width,
          height: info?.height,
          size: info?.size,
        ),
      AudioMessageContent(:final spoiler, :final spoilerReason, :final info)
          when hide || spoiler == true =>
        HiddenMedia(
          media,
          spoiler: spoiler == true,
          reason: spoilerReason,
          size: info?.size,
        ),
      _ => media,
    };
  }
}
