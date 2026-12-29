import "package:fast_immutable_collections/fast_immutable_collections.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";
import "package:nexus/controllers/image_pack_sources.dart";
import "package:nexus/controllers/rooms.dart";
import "package:nexus/helpers/extensions/room_image_packs.dart";
import "package:nexus/models/content/content.dart";
import "package:nexus/models/image_pack.dart";

class ImagePacksController(final String roomId)
    extends AsyncNotifier<IList<ImagePack>> {
  @override
  Future<IList<ImagePack>> build() async {
    final sources = await ref.watch(
      ImagePackSourcesController.provider(roomId).future,
    );

    // Only what imagePacks reads, so other room updates don't rebuild packs
    ref.watch(
      RoomsController.provider.select(
        (rooms) => sources.map((source) {
          final room = rooms[source.roomId];
          return (
            room?.state[EventType.legacyImagePack.type],
            room?.state[EventType.imagePack.type],
            room?.metadata?.name,
          );
        }).toIList(),
      ),
    );
    final rooms = ref.read(RoomsController.provider);
    final packs = sources.expand((source) {
      final packs =
          rooms[source.roomId]?.imagePacks(source.roomId) ?? const .empty();

      return switch (source.stateKey) {
        final stateKey? => [?packs[stateKey]],
        null => packs.values,
      };
    });

    return .new(
      packs
          .whereNoDuplicates(by: (pack) => pack.id)
          .where(
            (pack) => pack.emoticons.isNotEmpty || pack.stickers.isNotEmpty,
          ),
    );
  }

  static final provider = AsyncNotifierProvider.autoDispose
      .family<ImagePacksController, IList<ImagePack>, String>(
        ImagePacksController.new,
      );
}
