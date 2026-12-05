import "package:collection/collection.dart";
import "package:fast_immutable_collections/fast_immutable_collections.dart";
import "package:flutter_hooks/flutter_hooks.dart";
import "package:hooks_riverpod/hooks_riverpod.dart";
import "package:material_ui/material_ui.dart";
import "package:material_adaptive_sheets/material_adaptive_sheets.dart";
import "package:nexus/controllers/spaces.dart";
import "package:nexus/helpers/extensions/get_all_child_rooms.dart";
import "package:nexus/helpers/extensions/weighted_search.dart";
import "package:nexus/main.dart";
import "package:nexus/widgets/avatars/avatar_or_hash.dart";

/// A searchable list of joined rooms, most recent first, that calls [onPick] with the chosen room's ID.
class const RoomPickerSheet({
  required final Widget title,
  required final Future<void> Function(String roomId) onPick,
  super.key,
}) extends HookConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = useTextEditingController();
    final query = useValueListenable(controller).text;
    final spaces = ref.watch(SpacesController.provider).value ?? const .empty();

    final rooms =
        IMap.fromEntries(
              spaces
                  .expand((space) => space.allChildRooms)
                  .map((room) => room.metadata)
                  .nonNulls
                  .map((room) => MapEntry(room.id, room)),
            ).values
            .sortedBy((room) => room.sortingTimestamp)
            .reversed
            .search(
              query,
              (room) => [(room.name, 2), (room.canonicalAlias, 1)],
            );

    return SheetLayout(
      title: title,
      actions: [
        TextButton(onPressed: Navigator.of(context).pop, child: Text("Cancel")),
      ],
      children: [
        TextField(
          controller: controller,
          autofocus: true,
          decoration: .new(
            hintText: "Search rooms",
            prefixIcon: Icon(Icons.search),
          ),
        ),
        if (rooms.isEmpty)
          Text("No rooms found")
        else
          Column(
            children: rooms
                .map(
                  (room) => ListTile(
                    leading: AvatarOrHash(
                      room.avatar,
                      room.name ?? "Unnamed Room",
                      fallback: room.dmUserId == null
                          ? Icon(Icons.numbers)
                          : null,
                    ),
                    title: Text(
                      room.name ?? "Unnamed Room",
                      overflow: .ellipsis,
                    ),
                    onTap: () => onPick(room.id).onError(showError),
                  ),
                )
                .toList(),
          ),
      ],
    );
  }
}
