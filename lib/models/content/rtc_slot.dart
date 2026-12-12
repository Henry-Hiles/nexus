import "package:nexus/models/content/content.dart";

/// The content of the room's default call slot, opening it for calls
/// ([MSC4143](https://github.com/matrix-org/matrix-spec-proposals/pull/4143),
/// [MSC4196](https://github.com/matrix-org/matrix-spec-proposals/pull/4196)).
/// Calls in encrypted rooms have to be encrypted, and others mustn't be.
class const OpenCallSlotContent({required final bool encrypted})
    extends Content {
  static const slotId = "m.call#room";

  @override
  Map<String, Object?> toJson() => {
    "status": "open",
    "application": {"type": "m.call"},
    if (encrypted) "encryption": {"type": "m.per_member"},
  };
}
