import "package:fast_immutable_collections/fast_immutable_collections.dart";
import "package:material_ui/material_ui.dart";
import "package:nexus/models/push_rules.dart";

enum PushRuleSection(
  final String title,
  final String description,
  final IconData icon,
) {
  messages("Messages", "Which messages notify you.", Icons.chat),
  otherEvents("Other Events", "Events other than messages.", Icons.more_horiz),
}

/// Default push rules turned on or off together, as some match the same events
/// in different ways, like encrypted ones, which the server can't read.
enum PushRuleSwitch(
  final PushRuleSection section,
  final String title,
  final String description,
  final IconData icon,

  /// What the rules do when on.
  final PushActions actions,

  /// Whether turning it off disables the rules, so the next rule that matches
  /// decides, rather than not notifying.
  final bool disableWhenOff,
) {
  mentions(
    .messages,
    "Mentions",
    "Messages that mention you, or contain your name.",
    Icons.alternate_email,
    .highlightWithSound,
    true,
  ),
  roomMentions(
    .messages,
    "Room Mentions",
    "Messages that notify everyone in the room with @room.",
    Icons.campaign,
    .highlightWithSound,
    true,
  ),
  directMessages(
    .messages,
    "Direct Messages",
    "Messages in rooms with just you and one other person.",
    Icons.person,
    .notifyWithSound,
    false,
  ),
  groupMessages(
    .messages,
    "Group Messages",
    "Messages in rooms with more people, rather than only mentions and keywords.",
    Icons.group,
    .notifyWithSound,
    false,
  ),
  invites(
    .otherEvents,
    "Invites",
    "Invites for you to join rooms.",
    Icons.mail,
    .notifyWithSound,
    false,
  ),
  calls(
    .otherEvents,
    "Calls",
    "Incoming calls.",
    Icons.call,
    .new(notify: true, sound: "ring"),
    false,
  ),
  tombstones(
    .otherEvents,
    "Room Tombstones",
    "Rooms being upgraded or locked.",
    Icons.lock,
    .notifyWithSound,
    false,
  );

  static const _rtcInviteType = "org.matrix.msc4075.rtc.notification";
  static const callWithdrawalRuleId = "nexus.federated.nexus.call_withdrawal";

  /// Underrides that push withdrawn MatrixRTC invites, which no default rule
  /// matches, so they stop ringing on phones that aren't syncing. Push rules
  /// can't match fields being absent, so the second stops at invites that
  /// reach it, which don't mention the user, leaving the first withdrawals,
  /// which have no slot. In the order to put them in, as each put rule goes
  /// above the others.
  static IList<PushRule> callWithdrawalRules({required bool notify}) => .new([
    .new(
      ruleId: callWithdrawalRuleId,
      actions: .new(notify: notify),
      conditions: const IListConst([
        .new(kind: "event_match", key: "type", pattern: _rtcInviteType),
      ]),
    ),
    const .new(
      ruleId: "nexus.federated.nexus.call_invite",
      conditions: IListConst([
        .new(kind: "event_match", key: "type", pattern: _rtcInviteType),
        .new(kind: "event_match", key: "content.slot_id", pattern: "*"),
      ]),
    ),
  ]);

  /// What [ruleId] does when on, as withdrawals notify without ringing.
  PushActions actionsOf(String ruleId) =>
      ruleId == callWithdrawalRuleId ? const .new(notify: true) : actions;

  IList<({PushRuleKind kind, String ruleId})> get rules => .new(switch (this) {
    .mentions => [
      (kind: .override, ruleId: ".m.rule.is_user_mention"),
      (kind: .override, ruleId: ".m.rule.contains_display_name"),
      (kind: .content, ruleId: ".m.rule.contains_user_name"),
    ],
    .roomMentions => [
      (kind: .override, ruleId: ".m.rule.is_room_mention"),
      (kind: .override, ruleId: ".m.rule.roomnotif"),
    ],
    .directMessages => [
      (kind: .underride, ruleId: ".m.rule.room_one_to_one"),
      (kind: .underride, ruleId: ".m.rule.encrypted_room_one_to_one"),
    ],
    .groupMessages => [
      (kind: .underride, ruleId: ".m.rule.message"),
      (kind: .underride, ruleId: ".m.rule.encrypted"),
    ],
    .invites => [(kind: .override, ruleId: ".m.rule.invite_for_me")],
    .calls => [
      (kind: .underride, ruleId: ".m.rule.call"),
      // MatrixRTC invites (MSC4075), which not every server has yet
      (kind: .override, ruleId: ".org.matrix.msc4075.rule.rtc.invite_for_me"),
      (kind: .override, ruleId: ".org.matrix.msc4075.rule.rtc.invite_for_room"),
      (kind: .underride, ruleId: callWithdrawalRuleId),
    ],
    .tombstones => [(kind: .override, ruleId: ".m.rule.tombstone")],
  });

  /// The rules in [ruleset], as servers may not have them all.
  IList<({PushRuleKind kind, PushRule rule})> rulesIn(PushRuleset ruleset) =>
      rules
          .map(
            (rule) => switch (ruleset.find(rule.kind, rule.ruleId)) {
              final found? => (kind: rule.kind, rule: found),
              null => null,
            },
          )
          .nonNulls
          .toIList();

  /// Whether the rules in [ruleset] are on or off, or null if they're set up
  /// some other way.
  bool? valueIn(PushRuleset ruleset) =>
      switch (rulesIn(ruleset).map((entry) => entry.rule)) {
        final rules
            when rules.every(
              (rule) => rule.enabled && rule.actions == actionsOf(rule.ruleId),
            ) =>
          true,
        final rules
            when rules.every((rule) => !rule.enabled || !rule.actions.notify) =>
          false,
        _ => null,
      };

  /// The rules in [ruleset], turned on or off.
  IList<({PushRuleKind kind, PushRule rule})> changesIn(
    PushRuleset ruleset,
    bool value,
  ) => rulesIn(ruleset)
      .map(
        (entry) => (
          kind: entry.kind,
          rule: value
              ? entry.rule.copyWith(
                  enabled: true,
                  actions: actionsOf(entry.rule.ruleId),
                )
              : disableWhenOff
              ? entry.rule.copyWith(enabled: false)
              : entry.rule.copyWith(enabled: true, actions: const .new()),
        ),
      )
      .toIList();
}
