import "package:material_ui/material_ui.dart";
import "package:material_adaptive_sheets/material_adaptive_sheets.dart";
import "package:nexus/models/event.dart";
import "package:nexus/widgets/users/pmp_popover.dart";
import "package:nexus/widgets/users/user_bottom_sheet.dart";

extension ShowUserPopover on BuildContext {
  void showUserPopover(String userId, {String? roomId, Rect? anchor}) =>
      showAdaptivePopover(
        (context) => UserBottomSheet(userId, roomId: roomId),
        anchor: anchor,
      );

  /// Opens the event's per-message profile if it has one, otherwise the
  /// sender's profile.
  void showSenderPopover(Event event, {Rect? anchor}) => switch (event.pmp) {
    final pmp? => showAdaptivePopover(
      (context) => PmpPopover(event, pmp),
      anchor: anchor,
    ),
    null => showUserPopover(event.sender, roomId: event.roomId, anchor: anchor),
  };
}
