import "package:fast_immutable_collections/fast_immutable_collections.dart";
import "package:flutter/gestures.dart";
import "package:material_ui/material_ui.dart";
import "package:flutter_hooks/flutter_hooks.dart";
import "package:hooks_riverpod/hooks_riverpod.dart";
import "package:material_adaptive_sheets/material_adaptive_sheets.dart";
import "package:nexus/controllers/event.dart";
import "package:nexus/controllers/poll_votes.dart";
import "package:nexus/controllers/room_chat.dart";
import "package:nexus/controllers/rooms.dart";
import "package:nexus/controllers/settings.dart";
import "package:nexus/helpers/extensions/is_shown_as_message.dart";
import "package:nexus/helpers/extensions/send_failed.dart";
import "package:nexus/helpers/extensions/success_scheme.dart";
import "package:nexus/helpers/hooks/chat_scroll.dart";
import "package:nexus/helpers/hooks/tap_recognizer.dart";
import "package:nexus/helpers/extensions/open_link_info.dart";
import "package:nexus/main.dart";
import "package:nexus/models/content/avatar.dart";
import "package:nexus/models/content/canonical_alias.dart";
import "package:nexus/models/content/content.dart";
import "package:nexus/models/content/rtc_member.dart";
import "package:nexus/models/content/create.dart";
import "package:nexus/models/content/encryption.dart";
import "package:nexus/models/content/history_visibility.dart";
import "package:nexus/models/content/join_rules.dart";
import "package:nexus/models/content/membership.dart";
import "package:nexus/models/content/name.dart";
import "package:nexus/models/content/pinned_events.dart";
import "package:nexus/models/content/poll_end.dart";
import "package:nexus/models/content/message.dart";
import "package:nexus/models/content/poll_response.dart";
import "package:nexus/models/content/power_levels.dart";
import "package:nexus/models/content/reaction.dart";
import "package:nexus/models/content/redaction.dart";
import "package:nexus/models/content/server_acl.dart";
import "package:nexus/models/content/tombstone.dart";
import "package:nexus/models/content/topic.dart";
import "package:nexus/models/event.dart";
import "package:nexus/widgets/common/error_dialog.dart";
import "package:nexus/widgets/renderers/message.dart";
import "package:nexus/widgets/reactions/reaction_key.dart";
import "package:nexus/widgets/reactions/reaction_row.dart";
import "package:nexus/widgets/read_receipts/read_receipts_row.dart";
import "package:nexus/widgets/renderers/membership.dart";
import "package:nexus/widgets/renderers/diffs/change_line.dart";
import "package:nexus/widgets/renderers/generic_event.dart";
import "package:nexus/widgets/renderers/related_event_line.dart";
import "package:nexus/widgets/renderers/diffs/join_rules_diff.dart";
import "package:nexus/widgets/renderers/diffs/power_levels_diff.dart";
import "package:nexus/widgets/renderers/diffs/pinned_events_diff.dart";
import "package:nexus/widgets/renderers/diffs/server_acl_diff.dart";
import "package:nexus/models/swipe_to_reply.dart";
import "package:nexus/widgets/renderers/swipe_to_reply.dart";
import "package:nexus/widgets/threads/thread_summary.dart";
import "package:nexus/widgets/common/timestamp.dart";
import "package:nexus/widgets/users/user_span.dart";

class const EventRenderer(
  final int eventRowId, {
  required final String roomId,
  final int? previousEventRowId,
  final bool textOnly = false,
  final int? maxLines,
  final JumpToEvent? jumpToEvent,
  final void Function(String threadRoot)? onOpenThread,
  final IList<PopupMenuEntry> Function(Event event)? getEventOptions,

  /// If set, events can be swiped, calling this
  final VoidCallback? onSwipe,
  final SwipeToReplyDirection swipeDirection = .right,

  /// If set, shows who in this chat has read up to this event, e.g. in the
  /// timeline.
  final ChatParams? readReceiptsChat,

  /// The root of the thread this is shown in, if any, to set it apart from the
  /// replies.
  final String? threadRoot,
  super.key,
}) extends HookConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final focusNode = useFocusNode();
    useListenable(focusNode);
    final pointerDown = useRef<(Offset, Duration)?>(null);
    final senderRecognizer = useTapRecognizer();

    final (event, previousEvent) = ref.watch(
      RoomsController.provider.select((rooms) {
        final event = rooms[roomId]?.events[eventRowId];
        if (event == null) return (null, null);

        final edited = event.lastEditRowId == 0
            ? null
            : rooms[roomId]?.events[event.lastEditRowId];

        return (
          edited == null
              ? event
              : event.copyWith(
                  content: edited.content,
                  localContent: edited.localContent,
                ),
          previousEventRowId == null
              ? null
              : rooms[roomId]?.events[previousEventRowId!],
        );
      }),
    );

    if (event == null) return SizedBox.shrink();

    final (hideMembershipEvents, showHiddenEvents) = ref
        .watch(SettingsController.provider)
        .maybeWhen(
          orElse: () => (false, false),
          data: (settings) =>
              (settings.hideMembershipEvents, settings.showHiddenEvents),
        );

    final isHidden =
        // Knocks and their outcomes stay visible, as moderators need to act
        // on them
        (hideMembershipEvents &&
            event.content is MembershipContent &&
            ![event.content, event.previousContent].any(
              (content) =>
                  content is MembershipContent && content.status == .knock,
            )) ||
        (!showHiddenEvents && event.content is ServerACLContent);

    if (isHidden && !textOnly) return SizedBox.shrink();

    final isThreadRoot = threadRoot != null && event.eventId == threadRoot;
    final isGrouped =
        (threadRoot == null || previousEvent?.eventId != threadRoot) &&
        (previousEvent?.isShownAsMessage ?? false) &&
        event.sender == previousEvent?.sender &&
        event.pmp?.id == previousEvent?.pmp?.id &&
        // Start a new group after a pause, so it's clear when messages were sent
        event.timestamp.difference(previousEvent!.timestamp).abs() <
            const .new(minutes: 5);

    // For what a state event changed, from and to
    final removedColor = colorScheme.error;
    final addedColor = theme.successScheme.primary;

    GenericEventRenderer generic(
      IconData icon,
      String text, {
      List<InlineSpan> spans = const [],
      List<Widget> details = const [],
    }) => .new(
      icon,
      maxLines: maxLines,
      details: details,
      trailing: Timestamp(event.timestamp),
      [
        UserSpan.sender(context, ref, event, recognizer: senderRecognizer),
        TextSpan(text: text),
        ...spans,
      ],
    );

    Widget relatedLine(String eventId) =>
        RelatedEventLine(roomId, eventId, jumpToEvent: jumpToEvent);

    // For rooms an upgrade links, i.e. the old and new rooms
    Widget roomLink(String label, String linkedRoomId) => InkWell(
      onTap: () => ref
          .openLinkInfo(context, (
            identifier: linkedRoomId,
            eventId: null,
            // The sender is in both rooms, so their server can be joined
            // through
            via: [event.sender.substring(event.sender.indexOf(":") + 1)].lock,
          ))
          .onError(showError),
      child: Text(
        label,
        style: theme.textTheme.labelMedium?.copyWith(
          color: colorScheme.primary,
          decoration: .underline,
          decorationColor: colorScheme.primary,
        ),
      ),
    );

    // Deleted messages still take their place in threads, and among hidden
    // events, but other deleted events aren't messages
    final isDeletedMessage =
        event.redactedBy != null &&
        event.stateKey == null &&
        event.type != "m.reaction";
    final shown =
        event.isShownAsMessage ||
            (isDeletedMessage && (isThreadRoot || textOnly || showHiddenEvents))
        ? MessageRenderer(
            event,
            onTapReply: jumpToEvent == null
                ? null
                : () async {
                    final replyRowId = await ref.read(
                      EventController.provider(
                        .new(roomId: roomId, eventId: event.replyTo!),
                      ).future,
                    );
                    if (replyRowId != null) {
                      await jumpToEvent!(replyRowId);
                    }
                  },
            onTapThread: onOpenThread == null
                ? null
                : () => onOpenThread!(event.eventId),
            isGrouped: isGrouped,
            showTime: focusNode.hasPrimaryFocus,
            maxLines: maxLines,
            textOnly: textOnly,
          )
        : event.redactedBy != null || event.relationType == "m.replace"
        ? null
        : switch (event.content) {
            Content(:final parseError?, :final stackTrace) => Row(
              children: [
                Flexible(
                  child: ErrorDialog(
                    "An error occurred while parsing event ${event.eventId}:\n$parseError",
                    stackTrace,
                  ),
                ),
              ],
            ),

            MembershipContent content => switch (event.previousContent) {
              MembershipContent(:final status) =>
                status == content.status
                    ? null
                    : MembershipRenderer(event, maxLines: maxLines),
              _ => MembershipRenderer(event, maxLines: maxLines),
            },

            AvatarContent() => generic(
              Icons.interests,
              "changed the room avatar",
            ),
            CreateContent(:final predecessor) => generic(
              Icons.add,
              predecessor == null
                  ? "created the room"
                  : "created the room, replacing an older one",
              details: [
                if (predecessor case PreviousRoom(:final roomId))
                  roomLink("Go to old room", roomId),
              ],
            ),
            TombstoneContent(:final body, :final replacementRoom) => generic(
              Icons.upgrade,
              "replaced the room",
              details: [
                if (body.isNotEmpty)
                  Text(body, style: theme.textTheme.labelMedium),
                if (replacementRoom != null)
                  roomLink("Go to new room", replacementRoom),
              ],
            ),
            PollEndContent() => switch (event.relatesTo) {
              final pollId? => switch (ref
                  .watch(
                    EventController.provider(
                      .new(roomId: roomId, eventId: pollId),
                    ),
                  )
                  .value) {
                final pollRowId?
                    when ref
                            .watch(
                              PollVotesController.provider(
                                .new(roomId: roomId, eventRowId: pollRowId),
                              ),
                            )
                            .value
                            ?.endEventId ==
                        event.eventId =>
                  generic(Icons.poll, "ended a poll"),
                _ => null,
              },
              null => null,
            },
            final PowerLevelsContent content => generic(
              Icons.power,
              "changed the room's power levels",
              details: [
                PowerLevelsDiff(
                  roomId,
                  content,
                  previous: switch (event.previousContent) {
                    final PowerLevelsContent previous => previous,
                    _ => null,
                  },
                ),
              ],
            ),
            final JoinRulesContent content => generic(
              Icons.rule,
              "changed the room's join rules",
              details: [
                JoinRulesDiff(
                  content,
                  previous: switch (event.previousContent) {
                    final JoinRulesContent previous => previous,
                    _ => null,
                  },
                ),
              ],
            ),
            TopicContent(:final topic) => () {
              final previous = switch (event.previousContent) {
                TopicContent(:final topic) when topic.isNotEmpty => topic,
                _ => null,
              };

              return generic(
                Icons.description,
                topic.isEmpty
                    ? "removed the room topic"
                    : previous == null
                    ? "set the room topic"
                    : "changed the room topic",
                details: [
                  ChangeLine(
                    removed: [?previous].lock,
                    added: [if (topic.isNotEmpty) topic].lock,
                    removedColor: removedColor,
                    addedColor: addedColor,
                    quoted: false,
                  ),
                ],
              );
            }(),
            HistoryVisibilityContent(:final historyVisibility) => generic(
              Icons.history,
              "changed the room's history visibility to ${switch (historyVisibility) {
                .invited => "since invited",
                .joined => "since joined",
                .shared => "all history visible (shared)",
                .worldReadable => "all history visible (world readable)",
                .unknown => "something Nexus doesn't know about",
              }}",
            ),
            PinnedEventsContent(:final pinnedEvents) => () {
              final before = switch (event.previousContent) {
                PinnedEventsContent(:final pinnedEvents) => pinnedEvents,
                _ => const IList<String>.empty(),
              };
              final pinned = pinnedEvents
                  .where((id) => !before.contains(id))
                  .toIList();
              final unpinned = before
                  .where((id) => !pinnedEvents.contains(id))
                  .toIList();

              return generic(
                Icons.push_pin,
                switch ((pinned.length, unpinned.length)) {
                  (1, 0) => "pinned a message",
                  (0, 1) => "unpinned a message",
                  _ => "changed the pinned messages",
                },
                details: [
                  PinnedEventsDiff(
                    roomId,
                    pinned: pinned,
                    unpinned: unpinned,
                    jumpToEvent: jumpToEvent,
                  ),
                ],
              );
            }(),
            final ServerACLContent content => generic(
              Icons.list,
              "updated the server ban list",
              details: [
                ServerAclDiff(
                  content,
                  previous: switch (event.previousContent) {
                    final ServerACLContent previous => previous,
                    _ => null,
                  },
                ),
              ],
            ),
            CanonicalAliasContent(:final alias, :final altAliases) => () {
              final previous = switch (event.previousContent) {
                final CanonicalAliasContent previous => previous,
                _ => null,
              };
              final previousAltAliases =
                  previous?.altAliases ?? const ISet<String>.empty();

              return generic(
                Icons.numbers,
                previous == null
                    ? "set the room's aliases"
                    : "changed the room's aliases",
                details: [
                  if (previous?.alias != alias)
                    ChangeLine(
                      label: "Canonical alias",
                      removed: [?previous?.alias].lock,
                      added: [?alias].lock,
                      removedColor: removedColor,
                      addedColor: addedColor,
                    ),
                  if (previousAltAliases != altAliases)
                    ChangeLine(
                      label: "Aliases",
                      removed: previousAltAliases
                          .difference(altAliases)
                          .toIList(),
                      added: altAliases
                          .difference(previousAltAliases)
                          .toIList(),
                      removedColor: removedColor,
                      addedColor: addedColor,
                    ),
                ],
              );
            }(),
            NameContent(:final name) => () {
              final previous = switch (event.previousContent) {
                NameContent(:final name) when name.isNotEmpty => name,
                _ => null,
              };

              return generic(
                Icons.title,
                name.isEmpty
                    ? "removed the room name"
                    : previous == null
                    ? "set the room name"
                    : "changed the room name",
                details: [
                  ChangeLine(
                    removed: [?previous].lock,
                    added: [if (name.isNotEmpty) name].lock,
                    removedColor: removedColor,
                    addedColor: addedColor,
                  ),
                ],
              );
            }(),
            EncryptionContent() => generic(
              Icons.lock,
              event.previousContent is EncryptionContent
                  ? "changed the room's encryption settings"
                  : "enabled encryption",
            ),
            RtcMemberContent(membership: .join)
                when event.localContent?.rtcRenewal != true =>
              generic(
                Icons.call,
                event.localContent?.rtcStart == true
                    ? "started a call"
                    : "joined the call",
              ),
            RtcMemberContent(membership: .leave) => generic(
              Icons.call_end,
              "left the call",
            ),
            _ => null,
          };

    final child =
        shown ??
        (!textOnly && !showHiddenEvents
            ? null
            : event.redactedBy != null
            ? generic(
                Icons.delete,
                "sent ${event.stateKey == null ? "a reaction" : "a state event"} that was deleted",
              )
            : event.relationType == "m.replace"
            ? generic(
                Icons.edit,
                "edited a message",
                details: [
                  if (event.relatesTo case final id?) relatedLine(id),
                  if (event.content case MessageContent(:final body?))
                    ChangeLine(
                      added: [body].lock,
                      removedColor: removedColor,
                      addedColor: addedColor,
                      quoted: false,
                    ),
                ],
              )
            : switch (event.content) {
                ReactionContent(:final key?, :final shortcode) => generic(
                  Icons.add_reaction,
                  "reacted with",
                  spans: [
                    WidgetSpan(
                      alignment: .middle,
                      child: Tooltip(
                        message: shortcode ?? key,
                        child: ReactionKey(key, height: 20),
                      ),
                    ),
                  ],
                  details: [
                    if (event.relatesTo case final id?) relatedLine(id),
                  ],
                ),
                ReactionContent() => generic(
                  Icons.add_reaction,
                  "reacted to a message",
                  details: [
                    if (event.relatesTo case final id?) relatedLine(id),
                  ],
                ),
                RedactionContent(:final redacts, :final reason) => generic(
                  Icons.delete,
                  "deleted an event",
                  details: [
                    if (redacts ?? event.relatesTo case final id?)
                      relatedLine(id),
                    if (reason != null && reason.isNotEmpty)
                      Text(
                        "Reason: $reason",
                        style: theme.textTheme.labelMedium,
                      ),
                  ],
                ),
                PollResponseContent(:final answers) => generic(
                  Icons.how_to_vote,
                  answers.isEmpty
                      ? "removed their vote in a poll"
                      : "voted in a poll",
                  details: [
                    if (event.relatesTo case final id?) relatedLine(id),
                  ],
                ),
                MembershipContent(:final displayName, :final avatarUrl) => () {
                  final previous = switch (event.previousContent) {
                    final MembershipContent previous => previous,
                    _ => null,
                  };
                  final nameChanged = previous?.displayName != displayName;
                  final avatarChanged = previous?.avatarUrl != avatarUrl;

                  return generic(
                    Icons.person,
                    switch ((nameChanged, avatarChanged)) {
                      (true, true) => "changed their profile",
                      (true, false) when displayName == null =>
                        "removed their display name",
                      (true, false) => "changed their display name",
                      (false, true) when avatarUrl == null =>
                        "removed their avatar",
                      (false, true) => "changed their avatar",
                      (false, false) => "updated their membership",
                    },
                    details: [
                      if (nameChanged)
                        ChangeLine(
                          removed: [?previous?.displayName].lock,
                          added: [?displayName].lock,
                          removedColor: removedColor,
                          addedColor: addedColor,
                        ),
                    ],
                  );
                }(),
                _ => generic(
                  Icons.code,
                  "sent ${event.stateKey == null ? "an event" : "a state event"} of type ${event.type}",
                ),
              });

    final contextMenuCallback = getEventOptions == null
        ? null
        : (PositionedGestureDetails details) => context.showAdaptiveMenu(
            getEventOptions!(event).toList(),
            globalPosition: details.globalPosition,
          );

    final threadSummary = switch (onOpenThread) {
      final onOpenThread? when !textOnly && child is! MessageRenderer =>
        ThreadSummary(event, onTap: () => onOpenThread(event.eventId)),
      _ => null,
    };
    final belowIndent = child is MessageRenderer
        ? 4.0
        : 8 + GenericEventRenderer.textIndent(context);

    return Column(
      crossAxisAlignment: .start,
      children: [
        if (child != null)
          if (textOnly)
            child
          else ...[
            // Spacing between groups is outside the highlight, so it's even
            Padding(
              padding: .only(top: isGrouped ? 0 : 4),
              child: Builder(
                builder: (context) => FocusableActionDetector(
                  focusNode: focusNode,
                  actions: contextMenuCallback == null
                      ? null
                      : {
                          ActivateIntent: CallbackAction(
                            onInvoke: (_) {
                              final renderBox =
                                  context.findRenderObject() as RenderBox;
                              final topLeft = renderBox.localToGlobal(
                                Offset.zero,
                              );
                              context.showAdaptiveMenu(
                                getEventOptions!(event).toList(),
                                globalPosition: topLeft,
                              );
                              return null;
                            },
                          ),
                        },
                  child: Container(
                    width: double.infinity,
                    decoration: BoxDecoration(
                      // Rounds every corner, as HighlightWrapper's clip only
                      // reaches the ones at the row's edges
                      borderRadius: .circular(12),
                      color: focusNode.hasPrimaryFocus
                          ? theme.colorScheme.surfaceContainerHighest
                          : null,
                    ),
                    // Tapping focuses the event, e.g. showing when grouped
                    // messages were sent. A Listener, unlike a GestureDetector,
                    // sees taps without taking them from links, media and the
                    // like.
                    child: Listener(
                      behavior: .translucent,
                      onPointerDown: (pointer) => pointerDown.value = (
                        pointer.position,
                        pointer.timeStamp,
                      ),
                      onPointerUp: (pointer) {
                        if (pointerDown.value
                            case (final position, final timeStamp)
                            when (pointer.position - position).distance <
                                    kTouchSlop &&
                                pointer.timeStamp - timeStamp <
                                    kLongPressTimeout) {
                          focusNode.hasPrimaryFocus
                              ? focusNode.unfocus()
                              : focusNode.requestFocus();
                        }
                        pointerDown.value = null;
                      },
                      onPointerCancel: (_) => pointerDown.value = null,
                      child: GestureDetector(
                        onSecondaryTapUp: contextMenuCallback,
                        onLongPressStart: contextMenuCallback,
                        child: SwipeToReply(
                          onSwipe: onSwipe,
                          direction: swipeDirection,
                          Padding(
                            // Even on every side, so the highlight's centered. Lists
                            // add more space at their edges.
                            padding: .symmetric(
                              horizontal: 4,
                              vertical: child is MessageRenderer ? 4 : 0,
                            ),
                            child: Wrap(
                              verticalDirection: .up,
                              spacing: 6,
                              crossAxisAlignment: .center,
                              children: [
                                child,
                                if (child is! MessageRenderer &&
                                    child is! GenericEventRenderer)
                                  Timestamp(event.timestamp),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),

            ...[
              if (child is! MessageRenderer) ReactionRow(event),
              ?threadSummary,

              // Outside the message itself, so it doesn't move when swiped
              if (readReceiptsChat case final chat? when event.isShownAsMessage)
                ReadReceiptsRow(event.eventId, chat: chat),

              if (event.sendFailed)
                Padding(
                  padding: .only(bottom: 4),
                  child: Row(
                    spacing: 4,
                    children: [
                      Flexible(
                        child: Text(
                          event.sendError!,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.error,
                          ),
                        ),
                      ),
                      InkWell(
                        child: Text(
                          "Hide",
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.primary,
                            decoration: .underline,
                            decorationColor: theme.colorScheme.primary,
                          ),
                        ),
                        onTap: () => ref
                            .read(
                              RoomChatController.provider((
                                roomId: roomId,
                                contextualEvent: null,
                                threadRoot: null,
                              )).notifier,
                            )
                            .hideClientSticky(event.rowId),
                      ),
                    ],
                  ),
                ),
            ].map(
              (child) => Padding(
                padding: .only(left: belowIndent),
                child: child,
              ),
            ),
          ]
        else if (threadSummary != null)
          Padding(padding: .only(left: 4), child: threadSummary),

        if (isThreadRoot && !textOnly) Divider(height: 16),
      ],
    );
  }
}
