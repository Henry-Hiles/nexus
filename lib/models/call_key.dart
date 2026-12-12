import "dart:convert";
import "dart:typed_data";

import "package:freezed_annotation/freezed_annotation.dart";

part "call_key.freezed.dart";
part "call_key.g.dart";

/// A media key for a participant of the call the user is in.
@Freezed(toJson: false, fromJson: false)
@JsonSerializable(createToJson: false)
class const CallKey({
  required final String roomId,
  required final String identity,
  required final int index,
  @JsonKey(fromJson: CallKey.keyFromJson) required final Uint8List key,

  /// For the user's own keys, whether to start encrypting with it.
  final bool use = false,
}) with _$CallKey {
  static Uint8List keyFromJson(String json) => base64.decode(json);

  factory CallKey.fromJson(Map<String, Object?> json) =>
      _$CallKeyFromJson(json);
}
