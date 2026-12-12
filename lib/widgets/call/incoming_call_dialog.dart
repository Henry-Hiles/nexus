import "package:hooks_riverpod/hooks_riverpod.dart";
import "package:material_ui/material_ui.dart";
import "package:nexus/controllers/active_account.dart";
import "package:nexus/controllers/incoming_calls.dart";
import "package:nexus/controllers/user.dart";
import "package:nexus/helpers/call_notifications_helper.dart";
import "package:nexus/main.dart";
import "package:nexus/models/call_target.dart";
import "package:nexus/models/room_call.dart";
import "package:nexus/widgets/avatars/avatar_or_hash.dart";

/// Asks whether to answer [call], which is ringing for the user.
class const IncomingCallDialog(final CallInvite call, {super.key})
    extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen(IncomingCallsController.provider, (_, calls) {
      if (!calls.any((invite) => invite.eventId == call.eventId)) {
        Navigator.of(context).removeRoute(ModalRoute.of(context)!);
      }
    });
    final theme = Theme.of(context);
    final caller = ref
        .watch(
          UserController.provider(
            .new(roomId: call.roomId, userId: call.sender),
          ),
        )
        .value;
    final callerName = caller?.displayName ?? call.sender;
    // Like its notification's buttons
    void respond(CallAction action) => ref
        .read(CallNotificationsHelper.provider)
        .handle(
          .new(
            action,
            accountId: ref.read(ActiveAccountController.provider),
            roomId: call.roomId,
            eventId: call.eventId,
          ),
        )
        .onError(showError);

    return AlertDialog(
      icon: AvatarOrHash(caller?.avatarUrl, callerName, dimension: 64),
      title: Text("$callerName is calling"),
      actionsAlignment: .center,
      actions: [
        TextButton.icon(
          onPressed: () => respond(.decline),
          icon: const Icon(Icons.call_end),
          label: const Text("Decline"),
          style: TextButton.styleFrom(foregroundColor: theme.colorScheme.error),
        ),
        FilledButton.icon(
          onPressed: () => respond(.answer),
          icon: const Icon(Icons.call),
          label: const Text("Join"),
        ),
      ],
    );
  }
}
