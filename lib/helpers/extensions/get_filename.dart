import "package:nexus/models/content/message.dart";
import "package:nexus/helpers/extensions/is_media.dart";

extension GetFilename on MessageContent {
  String? get filename => switch (this) {
    ImageMessageContent(:final filename) ||
    VideoMessageContent(:final filename) ||
    AudioMessageContent(:final filename) ||
    FileMessageContent(:final filename) => filename,
    _ => null,
  };

  /// The file's name. Per the spec, the body is the filename if there's no
  /// separate filename.
  String? get displayFilename => isMedia ? filename ?? body : null;

  /// The caption of media, or the body of other messages. Per the spec, the
  /// body of media is only a caption if there's a different filename.
  String? get caption => switch (filename) {
    _ when !isMedia => body,
    final filename? when filename != body && body?.trim().isNotEmpty == true =>
      body,
    _ => null,
  };
}
