import "package:freezed_annotation/freezed_annotation.dart";

part "call_join.freezed.dart";
part "call_join.g.dart";

/// A call gomuks has joined, for connecting to its LiveKit SFU.
@Freezed(toJson: false, fromJson: false)
@JsonSerializable(createToJson: false)
class const CallJoin({
  required final String memberId,
  required final String url,
  required final String token,

  /// Whether media has to be encrypted, with the keys of [CallKey]s.
  final bool encrypted = false,
}) with _$CallJoin {
  factory CallJoin.fromJson(Map<String, Object?> json) =>
      _$CallJoinFromJson(json);
}
