import "package:collection/collection.dart";
import "package:fast_immutable_collections/fast_immutable_collections.dart";
import "package:freezed_annotation/freezed_annotation.dart";
import "package:nexus/models/bot_command.dart";
import "package:nexus/models/composer_params.dart";
import "package:nexus/models/content/bot_command.dart";
import "package:nexus/models/content/bot_command_description.dart";

part "bot_command_draft.freezed.dart";

@Freezed(toJson: false, fromJson: false)
class const BotCommandDraft({
  required final BotCommand command,
  required final ComposerParams composer,
  final IMap<String, String> texts = const .empty(),
  final ISet<String> options = const .empty(),
  final String? focused,
}) with _$BotCommandDraft {
  IList<BotParameter> get shown => command.description.parameters
      .where(
        (parameter) => !parameter.optional || options.contains(parameter.key),
      )
      .toIList();

  IList<BotParameter> get hiddenOptions => command.description.parameters
      .where(
        (parameter) => parameter.optional && !options.contains(parameter.key),
      )
      .toIList();

  BotParameter? get focusedParameter => command.description.parameters
      .firstWhereOrNull((parameter) => parameter.key == focused);

  ({Object? value, String? error}) parse(BotParameter parameter) => parameter
      .schema
      .parseText(texts[parameter.key] ?? "", roomId: composer.roomId);

  IMap<String, Object> get arguments => .fromEntries(
    shown
        .map(
          (parameter) => switch (parse(parameter).value) {
            final value? => MapEntry(parameter.key, value),
            null => null,
          },
        )
        .nonNulls,
  );

  IMap<String, String> get errors => .fromEntries(
    shown
        .map(
          (parameter) => switch (parse(parameter).error) {
            final error? => MapEntry(parameter.key, error),
            null => null,
          },
        )
        .nonNulls,
  );

  IList<BotParameter> get missing => shown
      .where(
        (parameter) => !parameter.optional && parse(parameter).value == null,
      )
      .toIList();

  String? get problem => errors.isNotEmpty
      ? errors.entries.map((error) => "${error.key}: ${error.value}").join("\n")
      : missing.isNotEmpty
      ? "Fill in ${missing.map((parameter) => parameter.key).join(", ")} first."
      : null;

  /// Adds [vias] to room and event IDs that have none, as MSC4391 asks.
  BotCommandInput input(IList<String> Function(String roomId) vias) {
    Object withVias(Object value) => switch (value) {
      List() => value.whereType<Object>().map(withVias).toList(),
      final Map<String, Object> room && {"id": final String id}
          when !room.containsKey("via") =>
        switch (vias(id)) {
          final via when via.isEmpty => room,
          final via => {...room, "via": via.unlock},
        },
      _ => value,
    };

    return .new(
      command: command.description.command,
      arguments: arguments.map((key, value) => .new(key, withVias(value))),
    );
  }

  String get body => [
    command.prefix,
    ...shown
        .map(
          (parameter) => switch (texts[parameter.key]
              ?.split(BotParameterSchema.separator)
              .where((part) => part.isNotEmpty)
              .join(" ")) {
            final text? when text.isEmpty => null,
            final text? when parameter.optional => "--${parameter.key} $text",
            final text => text,
          },
        )
        .nonNulls,
  ].join(" ");
}
