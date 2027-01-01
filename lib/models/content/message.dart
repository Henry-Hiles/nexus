import "package:freezed_annotation/freezed_annotation.dart";
import "package:nexus/models/content/bot_command.dart";
import "package:nexus/models/info/audio.dart";
import "package:nexus/models/content/content.dart";
import "package:nexus/models/info/file.dart";
import "package:nexus/models/info/image.dart";
import "package:nexus/models/info/video.dart";
import "package:nexus/models/location.dart";
part "message.freezed.dart";
part "message.g.dart";

typedef EncryptedFile = Map<String, dynamic>;

@Freezed(unionKey: "msgtype", fallbackUnion: "default")
sealed class MessageContent extends Content with _$MessageContent {
  MessageContent._();
  static String? mediaUrlFromJson(Map<dynamic, dynamic> json, String key) =>
      json[key] ?? json["file"]?[key];

  static const spoilerKey = "page.codeberg.everypizza.msc4193.spoiler";
  static const spoilerReasonKey =
      "page.codeberg.everypizza.msc4193.spoiler.reason";

  // Invalid spoiler fields fall back to no spoiler instead of a parse error,
  // because the MSC is kind of a mess
  static bool? spoilerFromJson(Map<dynamic, dynamic> json, String key) =>
      switch (json[key]) {
        final bool spoiler => spoiler,
        _ => null,
      };
  static String? spoilerReasonFromJson(
    Map<dynamic, dynamic> json,
    String key,
  ) => switch (json[key]) {
    final String reason => reason,
    _ => null,
  };

  factory MessageContent({String? body}) = UnknownMessageContent;

  @FreezedUnionValue("m.text")
  factory MessageContent.text({
    required String body,
    @JsonKey(unknownEnumValue: JsonKey.nullForUndefinedEnumValue)
    MessageFormat? format,
    String? formattedBody,
    @JsonKey(name: "org.matrix.msc4391.command") BotCommandInput? botCommand,
  }) = TextMessageContent;

  @FreezedUnionValue("m.notice")
  factory MessageContent.notice({
    required String body,
    @JsonKey(unknownEnumValue: JsonKey.nullForUndefinedEnumValue)
    MessageFormat? format,
    String? formattedBody,
  }) = NoticeMessageContent;

  @FreezedUnionValue("m.emote")
  factory MessageContent.emote({
    required String body,
    @JsonKey(unknownEnumValue: JsonKey.nullForUndefinedEnumValue)
    MessageFormat? format,
    String? formattedBody,
  }) = EmoteMessageContent;

  @FreezedUnionValue("m.image")
  factory MessageContent.image({
    required String body,
    @JsonKey(unknownEnumValue: JsonKey.nullForUndefinedEnumValue)
    MessageFormat? format,
    String? formattedBody,
    EncryptedFile? file,
    String? filename,
    ImageInfo? info,
    @JsonKey(readValue: MessageContent.mediaUrlFromJson) required Uri url,
    @JsonKey(
      name: MessageContent.spoilerKey,
      readValue: MessageContent.spoilerFromJson,
      includeIfNull: false,
    )
    bool? spoiler,
    @JsonKey(
      name: MessageContent.spoilerReasonKey,
      readValue: MessageContent.spoilerReasonFromJson,
      includeIfNull: false,
    )
    String? spoilerReason,
  }) = ImageMessageContent;

  @FreezedUnionValue("m.file")
  factory MessageContent.file({
    required String body,
    @JsonKey(unknownEnumValue: JsonKey.nullForUndefinedEnumValue)
    MessageFormat? format,
    String? formattedBody,
    EncryptedFile? file,
    String? filename,
    FileInfo? info,
    @JsonKey(readValue: MessageContent.mediaUrlFromJson) required Uri url,
  }) = FileMessageContent;

  @FreezedUnionValue("m.audio")
  factory MessageContent.audio({
    required String body,
    @JsonKey(unknownEnumValue: JsonKey.nullForUndefinedEnumValue)
    MessageFormat? format,
    String? formattedBody,
    EncryptedFile? file,
    String? filename,
    AudioInfo? info,
    @JsonKey(readValue: MessageContent.mediaUrlFromJson) required Uri url,
    @JsonKey(
      name: MessageContent.spoilerKey,
      readValue: MessageContent.spoilerFromJson,
      includeIfNull: false,
    )
    bool? spoiler,
    @JsonKey(
      name: MessageContent.spoilerReasonKey,
      readValue: MessageContent.spoilerReasonFromJson,
      includeIfNull: false,
    )
    String? spoilerReason,
  }) = AudioMessageContent;

  @FreezedUnionValue("m.video")
  factory MessageContent.video({
    required String body,
    @JsonKey(unknownEnumValue: JsonKey.nullForUndefinedEnumValue)
    MessageFormat? format,
    String? formattedBody,
    EncryptedFile? file,
    String? filename,
    VideoInfo? info,
    @JsonKey(readValue: MessageContent.mediaUrlFromJson) required Uri url,
    @JsonKey(
      name: MessageContent.spoilerKey,
      readValue: MessageContent.spoilerFromJson,
      includeIfNull: false,
    )
    bool? spoiler,
    @JsonKey(
      name: MessageContent.spoilerReasonKey,
      readValue: MessageContent.spoilerReasonFromJson,
      includeIfNull: false,
    )
    String? spoilerReason,
  }) = VideoMessageContent;

  @FreezedUnionValue("m.location")
  factory MessageContent.location({
    required String body,
    required Uri geoUri,
    @JsonKey(name: "m.location", includeIfNull: false) LocationInfo? location,
    @JsonKey(name: "m.asset", includeIfNull: false) LocationAsset? asset,
  }) = LocationMessageContent;

  factory MessageContent.fromJson(Map<String, Object?> json) =>
      _$MessageContentFromJson(json);
}

@JsonEnum()
enum MessageFormat {
  @JsonValue("org.matrix.custom.html")
  html,
}
