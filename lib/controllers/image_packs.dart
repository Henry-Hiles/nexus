import "package:fast_immutable_collections/fast_immutable_collections.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";
import "package:nexus/controllers/image_pack_sources.dart";
import "package:nexus/controllers/rooms.dart";
import "package:nexus/helpers/extensions/room_image_packs.dart";
import "package:nexus/models/image_pack.dart";

class ImagePacksController(final String roomId)
    extends AsyncNotifier<IList<ImagePack>> {
  @override
  Future<IList<ImagePack>> build() async {
    final sources = await ref.watch(
      ImagePackSourcesController.provider(roomId).future,
    );

    final rooms = ref.watch(
      RoomsController.provider.select(
        (rooms) => sources.map((source) => rooms[source.roomId]).toIList(),
      ),
    );
    final packs = sources.indexed.expand((entry) {
      final (index, source) = entry;
      final packs = rooms[index]?.imagePacks(source.roomId) ?? const .empty();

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
