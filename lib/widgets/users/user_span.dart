import "package:flutter/gestures.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";
import "package:material_ui/material_ui.dart";
import "package:material_adaptive_sheets/material_adaptive_sheets.dart";
import "package:nexus/controllers/author.dart";
import "package:nexus/controllers/user.dart";
import "package:nexus/helpers/extensions/displayname_color.dart";
import "package:nexus/helpers/extensions/get_localpart.dart";
import "package:nexus/helpers/extensions/show_user_popover.dart";
import "package:nexus/models/event.dart";

// ignore: prefer_const_constructors_in_immutables
class UserSpan(
  BuildContext context,
  String name, {
  required String userId,
  required TapGestureRecognizer recognizer,
  String? roomId,

  /// When set, opens the event's per-message profile if it has one.
  Event? event,
  super.style,
  super.children,
}) extends TextSpan {
  this
    : super(
        text: name,
        recognizer: recognizer
          ..onTapUp = (details) {
            if (!context.mounted) return;

            final anchor = context.globalRectAt(details.globalPosition);
            if (event != null) {
              context.showSenderPopover(event, anchor: anchor);
            } else {
              context.showUserPopover(userId, roomId: roomId, anchor: anchor);
            }
          },
      );

  factory UserSpan.sender(
    BuildContext context,
    WidgetRef ref,
    Event event, {
    required TapGestureRecognizer recognizer,
  }) {
    final color = ref.displaynameColor(event.roomId, event.sender);

    return UserSpan(
      context,
      ref
              .watch(AuthorController.provider(.fromEvent(event)))
              .value
              ?.displayName ??
          event.sender.localpart!,
      userId: event.sender,
      roomId: event.roomId,
      event: event,
      recognizer: recognizer,
      style: TextStyle(color: color, fontWeight: .bold),
      children: [
        if (event.pmp != null)
          TextSpan(
            text:
                "(${ref.watch(UserController.provider(.new(roomId: event.roomId, userId: event.sender))).value?.displayName ?? event.sender.localpart})",
            recognizer: recognizer,
            style: Theme.of(context).textTheme.labelSmall
                ?.copyWith(color: color, fontWeight: .bold),
          ),
      ],
    );
  }
}
