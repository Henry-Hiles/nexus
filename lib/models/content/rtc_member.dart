import "package:freezed_annotation/freezed_annotation.dart";
import "package:nexus/models/content/content.dart";
part "rtc_member.freezed.dart";
part "rtc_member.g.dart";

/// Someone joining or leaving a call
/// ([MSC4143](https://github.com/matrix-org/matrix-spec-proposals/pull/4143)).
@Freezed(toJson: false, fromJson: false)
@JsonSerializable(createToJson: false)
class const RtcMemberContent({
  @JsonKey(
    readValue: RtcMemberContent.readMembership,
    unknownEnumValue: JsonKey.nullForUndefinedEnumValue,
  )
  final RtcMembership? membership,
}) extends Content with _$RtcMemberContent {
  static Object? readMembership(Map<dynamic, dynamic> json, String _) =>
      switch (json["member"]) {
        {"membership": final membership} => membership,
        _ => null,
      };

  factory RtcMemberContent.fromJson(Map<String, Object?> json) =>
      _$RtcMemberContentFromJson(json);
}

enum RtcMembership { join, leave }
