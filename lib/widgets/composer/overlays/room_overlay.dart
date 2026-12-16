import "package:hooks_riverpod/hooks_riverpod.dart";
import "package:flutter_hooks/flutter_hooks.dart";
import "package:material_ui/material_ui.dart";
import "package:nexus/models/tagger_option.dart";
import "package:nexus/widgets/composer/overlays/tagger_options.dart";
import "package:nexus/controllers/rooms.dart";
import "package:nexus/controllers/via.dart";
import "package:nexus/helpers/extensions/weighted_search.dart";
import "package:nexus/widgets/avatars/avatar_or_hash.dart";

class const RoomOverlay(
  final String query, {
  required final void Function(String markdown) onPick,
  required final ObjectRef<TaggerKeyHandler?> keyHandler,
  super.key,
}) extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rooms = ref.watch(RoomsController.provider);
    return TaggerOptions(
      query,
      keyHandler: keyHandler,
      rooms.values
          .search(
            query,
            (room) => [
              (room.metadata?.name, 3),
              (room.metadata?.canonicalAlias, 2),
              (room.metadata?.id, 1),
            ],
          )
          .map((room) {
            final name =
                room.metadata?.name ??
                room.metadata?.canonicalAlias ??
                room.metadata?.id ??
                "Unknown Room";
            return TaggerOption(
              leading: AvatarOrHash(
                room.metadata?.avatar,
                name,
                fallback: Icon(Icons.numbers),
              ),
              title: name,
              subtitle: room.metadata?.topic,
              onSelect: () {
                final alias = room.metadata?.canonicalAlias;
                onPick(
                  alias == null || alias.isEmpty
                      ? "[#$name](matrix:roomid/${room.metadata?.id.substring(1)}${ref.read(ViaController.provider(room)).viaQuery})"
                      : "[#$name](matrix:r/${alias.substring(1)})",
                );
              },
            );
          })
          .toList(),
    );
  }
}
