import "dart:io";

import "package:fast_immutable_collections/fast_immutable_collections.dart";
import "package:material_ui/material_ui.dart";
import "package:freezed_annotation/freezed_annotation.dart";
import "package:nexus/models/name_color.dart";
import "package:nexus/models/room_order.dart";
import "package:nexus/models/show_and_send.dart";
import "package:nexus/models/swipe_to_reply.dart";

part "settings.freezed.dart";
part "settings.g.dart";

@Freezed(toJson: false, fromJson: false)
@JsonSerializable()
class const Settings({
  final ThemeMode theme = .system,
  final bool useDynamicTheming = true,
  final bool linuxMobileMode = false,
  final bool showAllInHome = false,
  final bool showMinimizeButton = false,
  final bool? showMaximizeButton,
  @JsonKey(
    readValue: Settings.readSwipeToReply,
    unknownEnumValue: SwipeToReplyDirection.off,
  )
  final SwipeToReplyDirection swipeToReply = .off,
  final bool mentionOnReply = true,
  final bool hideMembershipEvents = false,
  final bool showHiddenEvents = false,
  final bool hideMedia = false,
  @JsonKey(unknownEnumValue: RoomOrder.unreadFirst)
  final RoomOrder roomOrder = .unreadFirst,
  final NameColor nameColor = .powerLevel,
  final ShowAndSend typingIndicators = .showAndSend,
  final bool subprofiles = false,
  final bool latchSubprofiles = false,

  /// When not sending, read receipts are still sent privately, so that the
  /// user's other devices know what has been read.
  final ShowAndSend readReceipts = .showAndSend,
  final IList<String> directoryServers = const IListConst([
    "matrix.org",
    "matrixrooms.info",
  ]),
}) with _$Settings {
  /// Migrates the old boolean setting, where `true` meant swiping right.
  static Object? readSwipeToReply(Map<dynamic, dynamic> json, String key) =>
      switch (json[key]) {
        true => SwipeToReplyDirection.right.name,
        false => SwipeToReplyDirection.off.name,
        final value => value,
      };

  bool get maximizeButton => showMaximizeButton ?? !Platform.isLinux;

  Map<String, Object?> toJson() => _$SettingsToJson(this);

  factory Settings.fromJson(Map<String, Object?> json) =>
      _$SettingsFromJson(json);
}
