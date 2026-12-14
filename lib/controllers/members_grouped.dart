import "package:fast_immutable_collections/fast_immutable_collections.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";
import "package:nexus/controllers/members_by_status.dart";
import "package:nexus/controllers/room_power_levels.dart";
import "package:nexus/models/configs/members_by_status.dart";
import "package:nexus/models/event.dart";

/// Derived from the members as they are, rather than awaiting them, as it
/// rebuilds whenever the power levels change, and builds awaiting a future
/// that later fails in another zone, like a test's, report it as uncaught.
class MembersGroupedController(final MembersByStatusConfig config)
    extends Notifier<AsyncValue<IList<MapEntry<int?, ISet<Event>>>>> {
  @override
  AsyncValue<IList<MapEntry<int?, ISet<Event>>>> build() {
    final powerLevels = ref.watch(
      RoomPowerLevelsController.provider(config.roomId),
    );

    return switch (ref.watch(MembersByStatusController.provider(config))) {
      AsyncError(:final error, :final stackTrace) => .error(error, stackTrace),
      AsyncValue(value: final members?) => .data(
        members
            .fold<IMap<int?, ISet<Event>>>(.new(), (result, event) {
              final groupKey = powerLevels.creators.contains(event.stateKey!)
                  ? null
                  : powerLevels.levelOf(event.stateKey!).toInt();

              return result.update(
                groupKey,
                (value) => value.add(event),
                ifAbsent: () => .new({event}),
              );
            })
            .toEntryIList(
              compare: (a, b) => (b?.key ?? double.infinity).compareTo(
                a?.key ?? double.infinity,
              ),
            ),
      ),
      _ => const .loading(),
    };
  }

  static final provider =
      NotifierProvider.family<
        MembersGroupedController,
        AsyncValue<IList<MapEntry<int?, ISet<Event>>>>,
        MembersByStatusConfig
      >(MembersGroupedController.new);
}
