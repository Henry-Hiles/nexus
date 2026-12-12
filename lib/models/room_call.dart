import "package:fast_immutable_collections/fast_immutable_collections.dart";
import "package:freezed_annotation/freezed_annotation.dart";
import "package:nexus/models/epoch_date_time_converter.dart";

part "room_call.freezed.dart";
part "room_call.g.dart";

/// The call in a room's default MatrixRTC slot, as gomuks works it out.
@Freezed(toJson: false, fromJson: false)
@JsonSerializable(createToJson: false)
class const RoomCall({
  final bool slotOpen = false,

  /// Whether the room is encrypted, which its calls have to be, and only
  /// then (MSC4143).
  final bool encrypted = false,

  /// The joined members, earliest first.
  final IList<CallMember> members = const .empty(),

  /// The newest active invite the user hasn't acted on, as invites from
  /// different members are coalesced.
  final CallInvite? invite,

  /// Whether everyone the user's active invite named declined it
  /// ([MSC4310](https://github.com/matrix-org/matrix-spec-proposals/pull/4310)),
  /// which ends 1:1 calls.
  final bool declined = false,
}) with _$RoomCall {
  bool get isOngoing => members.isNotEmpty;

  factory RoomCall.fromJson(Map<String, Object?> json) =>
      _$RoomCallFromJson(json);
}

@Freezed(toJson: false, fromJson: false)
@JsonSerializable(createToJson: false)
class const CallMember({
  required final String userId,

  /// The member's LiveKit participant identity (MSC4195).
  required final String identity,

  /// The SFU they publish their media on, if they say.
  final CallTransport? transport,
}) with _$CallMember {
  factory CallMember.fromJson(Map<String, Object?> json) =>
      _$CallMemberFromJson(json);
}

/// An SFU that members publish their media on, which others subscribe to
/// ([MSC4195](https://github.com/matrix-org/matrix-spec-proposals/pull/4195)).
@Freezed(toJson: false, fromJson: false)
@JsonSerializable(createToJson: false)
class const CallTransport({
  required final String url,

  /// The server to get tokens for it from.
  required final String serverName,
}) with _$CallTransport {
  factory CallTransport.fromJson(Map<String, Object?> json) =>
      _$CallTransportFromJson(json);
}

/// An invite to a call that's waiting on the user (MSC4075).
@Freezed(toJson: false, fromJson: false)
@JsonSerializable(createToJson: false)
class const CallInvite({
  required final String roomId,

  /// The invite's event ID, which a decline relates to.
  required final String eventId,
  required final String sender,
  @EpochDateTimeConverter() required final DateTime expiresAt,

  /// Whether it should ring, rather than only notify.
  final bool rings = false,
}) with _$CallInvite {
  factory CallInvite.fromJson(Map<String, Object?> json) =>
      _$CallInviteFromJson(json);
}
