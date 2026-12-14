import "package:nexus/models/content/content.dart";

/// The room's default call slot, opening it for calls (MSC4143). Calls in
/// encrypted rooms have to be encrypted.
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
