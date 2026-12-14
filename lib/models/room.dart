import "package:fast_immutable_collections/fast_immutable_collections.dart";
import "package:freezed_annotation/freezed_annotation.dart";
import "package:nexus/models/event.dart";
import "package:nexus/models/read_receipt.dart";
import "package:nexus/models/room_call.dart";
import "package:nexus/models/room_metadata.dart";

part "room.freezed.dart";
part "room.g.dart";

// Compared by identity, as rooms are only replaced when they change, and
// comparing their events deeply on every sync is slow
@Freezed(toJson: false, fromJson: false, equal: false)
@JsonSerializable()
class const Room({
  @JsonKey(name: "meta") final RoomMetadata? metadata,

  /// [timeline] is an IMap of timelineRowId to eventRowId
  @JsonKey(fromJson: Room.timelineTupleJsonToIMap)
  final IMap<int, int?> timeline = const .empty(),

  /// [clientSticky] is an ISet of eventRowId
  @JsonKey(includeFromJson: false, includeToJson: false)
  final ISet<int> clientSticky = const .empty(),

  /// The room's call, once it's had one
  @JsonKey(includeToJson: false) final RoomCall? rtc,

  /// [events] is an IMap of eventRowId to event
  @JsonKey(fromJson: Room.eventsJsonToIMap)
  final IMap<int, Event> events = const .empty(),

  /// [relations] is an IMap of event ID to the eventRowIds relating to it
  @JsonKey(includeFromJson: false, includeToJson: false)
  final IMap<String, ISet<int>> relations = const .empty(),

  /// [eventIds] is an IMap of event ID to eventRowId
  @JsonKey(includeFromJson: false, includeToJson: false)
  final IMap<String, int> eventIds = const .empty(),

  final bool reset = false,
  @JsonKey(includeFromJson: false, includeToJson: false)
  final bool resetClientSticky = false,

  @JsonKey(includeFromJson: false, includeToJson: false)
  final bool hasFetchedState = false,

  @JsonKey(includeFromJson: false, includeToJson: false)
  final bool hasFetchedMembers = false,

  final IMap<String, IMap<String, int>> state = const .empty(),

  final IMap<String, IList<ReadReceipt>> receipts = const .empty(),

  @JsonKey(fromJson: Room.accountDataJsonToIMap)
  final IMap<String, Map<String, dynamic>> accountData = const .empty(),
  final bool dismissNotifications = false,
  final bool hasMore = true,

  // IList<Notification> notifications,
}) with _$Room {
  static IMap<int, int?> timelineTupleJsonToIMap(List<dynamic> json) =>
      .fromEntries(
        json.map(
          (timelineTuple) => .new(
            timelineTuple["timeline_rowid"],
            timelineTuple["event_rowid"],
          ),
        ),
      );

  static IMap<String, Map<String, dynamic>> accountDataJsonToIMap(
    Map<String, dynamic> json,
  ) => .fromEntries(
    json.entries.map(
      (entry) =>
          .new(entry.key, Map<String, dynamic>.from(entry.value["content"])),
    ),
  );

  static IMap<int, Event> eventsJsonToIMap(List<dynamic> json) => .fromEntries(
    json.map((eventJson) {
      final event = Event.fromJson(eventJson);
      return .new(event.rowId, event);
    }),
  );

  Map<String, Object?> toJson() => _$RoomToJson(this);

  factory Room.fromJson(Map<String, Object?> json) => _$RoomFromJson(json);
}
