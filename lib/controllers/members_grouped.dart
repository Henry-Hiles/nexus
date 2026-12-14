import "package:collection/collection.dart";
import "package:fast_immutable_collections/fast_immutable_collections.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";
import "package:nexus/controllers/members_by_status.dart";
import "package:nexus/controllers/room_power_levels.dart";
import "package:nexus/models/configs/members_by_status.dart";
import "package:nexus/models/event.dart";

/// Not awaiting the members, which reports failures in other zones, like
/// tests', as uncaught.
class MembersGroupedController(final MembersByStatusConfig config)
    extends Notifier<AsyncValue<IList<MapEntry<int?, IList<Event>>>>> {
  @override
  AsyncValue<IList<MapEntry<int?, IList<Event>>>> build() {
    final powerLevels = ref.watch(
      RoomPowerLevelsController.provider(config.roomId),
    );

    return switch (ref.watch(MembersByStatusController.provider(config))) {
      AsyncError(:final error, :final stackTrace) => .error(error, stackTrace),
      AsyncValue(value: final members?) => .data(
        members
            .groupListsBy(
              (event) => powerLevels.creators.contains(event.stateKey!)
                  ? null
                  : powerLevels.levelOf(event.stateKey!).toInt(),
            )
            .entries
            .sortedBy<num>((group) => -(group.key ?? double.infinity))
            .map((group) => MapEntry(group.key, group.value.lock))
            .toIList(),
      ),
      _ => const .loading(),
    };
  }

  static final provider =
      NotifierProvider.family<
        MembersGroupedController,
        AsyncValue<IList<MapEntry<int?, IList<Event>>>>,
        MembersByStatusConfig
      >(MembersGroupedController.new);
}
