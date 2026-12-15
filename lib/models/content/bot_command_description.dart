import "dart:convert";

import "package:collection/collection.dart";
import "package:crypto/crypto.dart";
import "package:fast_immutable_collections/fast_immutable_collections.dart";
import "package:freezed_annotation/freezed_annotation.dart";
import "package:nexus/helpers/extensions/get_link_info.dart";
import "package:nexus/helpers/extensions/get_localpart.dart";
import "package:nexus/models/content/content.dart";

part "bot_command_description.freezed.dart";
part "bot_command_description.g.dart";

@Freezed(toJson: false, fromJson: false)
@JsonSerializable()
class const BotCommandDescriptionContent({
  final String command = "",
  final IList<BotParameter> parameters = const .empty(),
  @JsonKey(fromJson: BotCommandDescriptionContent.plainText)
  final String? description,
}) extends Content with _$BotCommandDescriptionContent {
  // The plain text from an extensible events m.text block
  static String? plainText(Object? json) => switch (json) {
    {"m.text": final List representations} =>
      representations
          .map(
            (representation) => switch (representation) {
              {"mimetype": final String mimetype}
                  when mimetype != "text/plain" =>
                null,
              {"body": final String body} => body,
              _ => null,
            },
          )
          .nonNulls
          .firstOrNull,
    _ => null,
  };

  String stateKey(String sender) =>
      base64.encode(sha256.convert(utf8.encode(command + sender)).bytes);

  bool get isValid =>
      command.trim().isNotEmpty &&
      parameters.map((parameter) => parameter.key).toISet().length ==
          parameters.length &&
      parameters.every((parameter) => parameter.schema.isValid());

  @override
  Map<String, Object?> toJson() => _$BotCommandDescriptionContentToJson(this);

  // Malformed descriptions, like the empty content of a removed command, are
  // invalid and so hidden, rather than parse errors
  factory BotCommandDescriptionContent.fromJson(Map<String, Object?> json) {
    try {
      return _$BotCommandDescriptionContentFromJson(json);
    } catch (_) {
      return const .new();
    }
  }
}

@Freezed(toJson: false, fromJson: false)
@JsonSerializable()
class const BotParameter({
  required final String key,
  required final BotParameterSchema schema,
  final bool optional = false,
  @JsonKey(fromJson: BotCommandDescriptionContent.plainText)
  final String? description,
}) with _$BotParameter {
  Map<String, Object?> toJson() => _$BotParameterToJson(this);

  factory BotParameter.fromJson(Map<String, Object?> json) =>
      _$BotParameterFromJson(json);
}

@Freezed(unionKey: "schema_type")
sealed class BotParameterSchema with _$BotParameterSchema {
  const BotParameterSchema._();

  static final separator = RegExp(r"[\s,]+");

  const factory BotParameterSchema.primitive({required BotPrimitiveType type}) =
      PrimitiveSchema;

  const factory BotParameterSchema.literal({
    required Object value,
    BotPrimitiveType? literalType,
  }) = LiteralSchema;

  const factory BotParameterSchema.union({
    required IList<BotParameterSchema> variants,
  }) = UnionSchema;

  const factory BotParameterSchema.array({required BotParameterSchema items}) =
      ArraySchema;

  bool isValid({BotParameterSchema? parent}) => switch (this) {
    PrimitiveSchema() => true,
    LiteralSchema(:final value, :final literalType) => switch ((
      value,
      literalType,
    )) {
      (String(), null || .string) ||
      (int(), null || .integer) ||
      (bool(), null || .boolean) => true,
      _ => false,
    },
    UnionSchema(:final variants) =>
      (parent == null || parent is ArraySchema) &&
          variants.isNotEmpty &&
          variants.every(
            (variant) =>
                variant is! UnionSchema && variant.isValid(parent: this),
          ),
    ArraySchema(:final items) => parent == null && items.isValid(parent: this),
  };

  String get label => switch (this) {
    PrimitiveSchema(:final type) => type.label,
    LiteralSchema(:final value) => "$value",
    UnionSchema(:final variants) =>
      variants.map((variant) => variant.label).join(" | "),
    ArraySchema(:final items) => "${items.label}...",
  };

  String get expected => switch (this) {
    PrimitiveSchema(:final type) => type.expected,
    LiteralSchema(:final value) => '"$value"',
    UnionSchema(:final variants) =>
      variants.map((variant) => variant.expected).join(" or "),
    ArraySchema(:final items) => items.expected,
  };

  bool allows(BotPrimitiveType type) => switch (this) {
    PrimitiveSchema(type: final allowed) => allowed == type,
    LiteralSchema() => false,
    UnionSchema(:final variants) => variants.any(
      (variant) => variant.allows(type),
    ),
    ArraySchema(:final items) => items.allows(type),
  };

  IList<Object> get literals => switch (this) {
    PrimitiveSchema() => const .empty(),
    LiteralSchema(:final value) => [value].lock,
    UnionSchema(:final variants) =>
      variants.expand((variant) => variant.literals).toIList(),
    ArraySchema(:final items) => items.literals,
  };

  Object? parse(String text, {required String roomId}) => switch (this) {
    PrimitiveSchema(:final type) => type.parse(text, roomId: roomId),
    LiteralSchema(:final value) => "$value" == text ? value : null,
    UnionSchema(:final variants) =>
      variants
          .map((variant) => variant.parse(text, roomId: roomId))
          .nonNulls
          .firstOrNull,
    ArraySchema(:final items) => items.parse(text, roomId: roomId),
  };

  ({Object? value, String? error}) parseText(
    String text, {
    required String roomId,
  }) {
    final parts = (this is ArraySchema ? text.split(separator) : [text.trim()])
        .where((part) => part.isNotEmpty)
        .map((part) => (part, parse(part, roomId: roomId)))
        .toIList();

    return switch (parts.firstWhereOrNull((part) => part.$2 == null)) {
      (final part, _) => (value: null, error: '"$part" isn\'t $expected.'),
      null when parts.isEmpty => (value: null, error: null),
      null when this is ArraySchema => (
        value: parts.map((part) => part.$2).nonNulls.toList(),
        error: null,
      ),
      null => (value: parts.first.$2, error: null),
    };
  }

  factory BotParameterSchema.fromJson(Map<String, Object?> json) =>
      _$BotParameterSchemaFromJson(json);
}

enum BotPrimitiveType(final String label, final String expected) {
  @JsonValue("string")
  string("text", "text"),
  @JsonValue("integer")
  integer("number", "a whole number"),
  @JsonValue("boolean")
  boolean("yes/no", "yes or no"),
  @JsonValue("user_id")
  userId("user", "a user ID like @alice:example.org"),
  @JsonValue("server_name")
  serverName("server", "a server name like example.org"),
  @JsonValue("room_alias")
  roomAlias("room alias", "a room alias like #room:example.org"),
  @JsonValue("room_id")
  roomId("room", "a room ID or link like !abc:example.org"),
  @JsonValue("event_id")
  eventId("event", r"a message link or event ID like $abc");

  /// Whether [identifier] has [sigil], then a localpart, then a valid server
  /// name after the first colon (which room and event IDs may omit), within
  /// the 255 byte limit of Matrix identifiers.
  static bool isIdentifier(
    String identifier,
    String sigil, {
    bool serverOptional = false,
  }) =>
      identifier.startsWith(sigil) &&
      utf8.encode(identifier).length <= 255 &&
      switch (identifier.indexOf(":")) {
        -1 => serverOptional && identifier.length > 1,
        final colon =>
          colon > 1 && identifier.substring(colon + 1).isValidServerName,
      };

  Object? parse(String text, {required String roomId}) {
    final (:identifier, :eventId, :via) =
        text.linkInfo ??
        (identifier: text, eventId: null, via: const IList<String>.empty());
    final vias = via.where((server) => server.isValidServerName).toList();

    return switch (this) {
      .string => text,
      // In the range canonical JSON allows
      .integer => switch (int.tryParse(text, radix: 10)) {
        final value? when value.abs() <= 9007199254740991 => value,
        _ => null,
      },
      .boolean => switch (text.toLowerCase()) {
        "true" || "yes" => true,
        "false" || "no" => false,
        _ => null,
      },
      // Historical user IDs allow any printable ASCII in the localpart
      .userId
          when isIdentifier(identifier, "@") &&
              RegExp(r"^@[\x21-\x39\x3B-\x7E]+:").hasMatch(identifier) =>
        identifier,
      .roomAlias when isIdentifier(identifier, "#") => identifier,
      .serverName when text.isValidServerName => text,
      .roomId
          when isIdentifier(identifier, "!", serverOptional: true) &&
              eventId == null =>
        {"type": "room_id", "id": identifier, if (vias.isNotEmpty) "via": vias},
      .eventId
          when isIdentifier(identifier, "!", serverOptional: true) &&
              eventId != null &&
              isIdentifier(eventId, r"$", serverOptional: true) =>
        {
          "type": "event_id",
          "id": identifier,
          "event_id": eventId,
          if (vias.isNotEmpty) "via": vias,
        },
      .eventId when isIdentifier(identifier, r"$", serverOptional: true) => {
        "type": "event_id",
        "id": roomId,
        "event_id": identifier,
      },
      _ => null,
    };
  }
}
