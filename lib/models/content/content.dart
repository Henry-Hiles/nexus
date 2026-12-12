import "package:collection/collection.dart";
import "package:nexus/models/content/avatar.dart";
import "package:nexus/models/content/bot_command_description.dart";
import "package:nexus/models/content/canonical_alias.dart";
import "package:nexus/models/content/create.dart";
import "package:nexus/models/content/encryption.dart";
import "package:nexus/models/content/join_rules.dart";
import "package:nexus/models/content/membership.dart";
import "package:nexus/models/content/message.dart";
import "package:nexus/models/content/name.dart";
import "package:nexus/models/content/pinned_events.dart";
import "package:nexus/models/content/power_levels.dart";
import "package:nexus/models/content/reaction.dart";
import "package:nexus/models/content/encrypted.dart";
import "package:nexus/models/content/redaction.dart";
import "package:nexus/models/content/server_acl.dart";
import "package:nexus/models/content/space_child.dart";
import "package:nexus/models/content/topic.dart";
import "package:nexus/models/content/tombstone.dart";
import "package:nexus/models/content/sticker.dart";
import "package:nexus/models/content/history_visibility.dart";
import "package:nexus/models/content/image_pack.dart";
import "package:nexus/models/content/poll_end.dart";
import "package:nexus/models/content/poll_response.dart";
import "package:nexus/models/content/poll_start.dart";
import "package:nexus/models/content/rtc_member.dart";

class const Content({final String? parseError, final StackTrace? stackTrace}) {
  factory Content.fromJson(Map<String, dynamic> json) => const Content();

  Map<String, dynamic> toJson() => {};

  static Map<String, dynamic> readValue(Map<dynamic, dynamic> json, _) =>
      json["decrypted"] ?? json["content"];

  static Content fromEventJson(Map<String, dynamic> json, String type) {
    try {
      return (EventType.values
              .firstWhereOrNull((eventType) => eventType.type == type)
              ?.contentFromJson ??
          Content.fromJson)(json);
    } catch (error, stackTrace) {
      return Content(parseError: error.toString(), stackTrace: stackTrace);
    }
  }
}

enum EventType(
  final String type,
  final Content Function(Map<String, dynamic> json) contentFromJson,
) {
  encrypted("m.room.encrypted", EncryptedContent.fromJson),
  redaction("m.room.redaction", RedactionContent.fromJson),
  encryption("m.room.encryption", EncryptionContent.fromJson),
  membership("m.room.member", MembershipContent.fromJson),
  create("m.room.create", CreateContent.fromJson),
  historyVisibility(
    "m.room.history_visibility",
    HistoryVisibilityContent.fromJson,
  ),
  canonicalAlias("m.room.canonical_alias", CanonicalAliasContent.fromJson),
  sticker("m.sticker", StickerContent.fromJson),
  joinRules("m.room.join_rules", JoinRulesContent.fromJson),
  powerLevels("m.room.power_levels", PowerLevelsContent.fromJson),
  serverACL("m.room.server_acl", ServerACLContent.fromJson),
  avatar("m.room.avatar", AvatarContent.fromJson),
  topic("m.room.topic", TopicContent.fromJson),
  name("m.room.name", NameContent.fromJson),
  tombstone("m.room.tombstone", TombstoneContent.fromJson),
  reaction("m.reaction", ReactionContent.fromJson),
  pinnedEvents("m.room.pinned_events", PinnedEventsContent.fromJson),
  spaceChild("m.space.child", SpaceChildContent.fromJson),
  imagePack("m.room.image_pack", ImagePackContent.fromJson),
  legacyImagePack("im.ponies.room_emotes", ImagePackContent.fromJson),
  pollStart("org.matrix.msc3381.poll.start", PollStartContent.fromJson),
  pollResponse(
    "org.matrix.msc3381.poll.response",
    PollResponseContent.fromJson,
  ),
  pollEnd("org.matrix.msc3381.poll.end", PollEndContent.fromJson),
  botCommandDescription(
    "org.matrix.msc4391.command_description",
    BotCommandDescriptionContent.fromJson,
  ),
  rtcSlot("m.rtc.slot", Content.fromJson),
  rtcMember("m.rtc.member", RtcMemberContent.fromJson),
  message("m.room.message", MessageContent.fromJson),
}
