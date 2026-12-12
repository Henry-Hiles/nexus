import "package:freezed_annotation/freezed_annotation.dart";

part "call_target.freezed.dart";

/// What a call notification's tap or button does.
enum CallAction { open, answer, decline, hangUp }

/// A [CallAction] and the call it's for, which call notifications carry as
/// their payload on Android, and their action target on Linux.
@freezed
class const CallTarget(
  final CallAction action, {
  final String accountId = "",
  final String roomId = "",

  /// The invite, which declining relates to.
  final String eventId = "",
}) with _$CallTarget {
  /// Its target or payload, which call notifications are told apart by.
  String get encoded => "call|${action.name}|$accountId|$roomId|$eventId";

  static CallTarget? decode(String encoded) => switch (encoded.split("|")) {
    ["call", final action, final accountId, final roomId, final eventId] =>
      .new(
        .values.byName(action),
        accountId: accountId,
        roomId: roomId,
        eventId: eventId,
      ),
    _ => null,
  };
}
