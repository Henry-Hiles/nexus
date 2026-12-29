import "package:fast_immutable_collections/fast_immutable_collections.dart";
import "package:flutter_hooks/flutter_hooks.dart";
import "package:hooks_riverpod/hooks_riverpod.dart";
import "package:material_ui/material_ui.dart";
import "package:material_adaptive_sheets/material_adaptive_sheets.dart";
import "package:nexus/controllers/client_state.dart";
import "package:nexus/controllers/profile.dart";
import "package:nexus/controllers/room_profile.dart";
import "package:nexus/helpers/extensions/better_when.dart";
import "package:nexus/helpers/extensions/get_localpart.dart";
import "package:nexus/helpers/hooks/saving.dart";
import "package:nexus/main.dart";
import "package:nexus/models/profile_response.dart";
import "package:nexus/widgets/avatars/avatar_or_hash.dart";
import "package:nexus/widgets/avatars/editable_avatar.dart";
import "package:nexus/widgets/settings/inline_text_field.dart";

/// Edits the avatar and display name the current user has in [roomId],
/// saving them only when done.
class const RoomProfileSheet(final String roomId, {super.key})
    extends HookConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final userId = ref.watch(ClientStateController.provider)?.userId ?? "";
    final saving = Saving.use();
    final changes = useState(const IMap<String, Object?>.empty());
    void setField(String field, Object? value) =>
        changes.value = changes.value.add(field, value);

    Future<void> done() async {
      if (changes.value.isNotEmpty) {
        await saving.run(
          () => ref
              .read(RoomProfileController.provider(roomId).notifier)
              .setFields(changes.value),
        );
      }
      if (context.mounted) Navigator.of(context).pop();
    }

    Future<void> applyGlobal() async {
      final profile = (await ref.read(
        ProfileController.provider(userId).future,
      )).profile;
      changes.value = changes.value.addAll(
        .new({
          Profile.displayNameKey: profile.displayName,
          Profile.avatarUrlKey: profile.avatarUrl?.toString(),
        }),
      );
    }

    return SheetLayout(
      title: Text("Room Profile"),
      actions: [
        TextButton(
          onPressed: saving.active
              ? null
              : () => applyGlobal().onError(showError),
          child: Text("Use Global Profile"),
        ),
        TextButton(onPressed: Navigator.of(context).pop, child: Text("Cancel")),
        TextButton(
          onPressed: saving.active ? null : () => done().onError(showError),
          child: Text("Done"),
        ),
      ],
      children: [
        Text(
          "Your avatar and display name in this room only. Changing your global profile may replace them.",
        ),
        ref
            .watch(RoomProfileController.provider(roomId))
            .betterWhen(
              skipLoadingOnReload: true,
              data: (member) {
                final displayName =
                    changes.value.containsKey(Profile.displayNameKey)
                    ? changes.value[Profile.displayNameKey] as String?
                    : member?.displayName;
                final avatarUrl =
                    changes.value.containsKey(Profile.avatarUrlKey)
                    ? switch (changes.value[Profile.avatarUrlKey]) {
                        final String url => Uri.tryParse(url),
                        _ => null,
                      }
                    : member?.avatarUrl;
                final name = displayName ?? userId.localpart ?? userId;

                return Column(
                  spacing: 8,
                  children: [
                    EditableAvatar(
                      hasAvatar: avatarUrl != null,
                      onChanged: (url) async =>
                          setField(Profile.avatarUrlKey, url?.toString()),
                      child: AvatarOrHash(avatarUrl, name, dimension: 200),
                    ),
                    InlineTextField(
                      value: displayName,
                      hint: userId.localpart ?? userId,
                      style: Theme.of(context).textTheme.headlineLarge,
                      onChanged: member == null || saving.active
                          ? null
                          : (value) => setField(
                              Profile.displayNameKey,
                              value.isEmpty ? null : value,
                            ),
                    ),
                  ],
                );
              },
            ),
      ],
    );
  }
}
