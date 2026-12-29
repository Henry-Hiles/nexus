import "package:fast_immutable_collections/fast_immutable_collections.dart";
import "package:html/dom.dart";
import "package:html/parser.dart";
import "package:nexus/controllers/via.dart";
import "package:nexus/helpers/extensions/escape_link_text.dart";
import "package:nexus/helpers/extensions/get_filename.dart";
import "package:nexus/helpers/extensions/get_link_info.dart";
import "package:nexus/models/content/message.dart";
import "package:nexus/models/event.dart";
import "package:nexus/models/image_pack.dart";

extension EditSource on Event {
  /// This message as composer text, with mentions, rooms and custom emoji as
  /// the markdown links the composer makes for them, so they can be restored
  /// into tags.
  ///
  /// Starts with the text commands for its message type, like "/me ".
  String get editSource {
    if (localContent?.editSource case final source?) return source;
    if (content case final MessageContent content) {
      final prefix = switch (content) {
        EmoteMessageContent() => "/me ",
        NoticeMessageContent() => "/notice ",
        _ => "",
      };

      return switch ((content, content.caption)) {
        (_, null) => "",
        (
          TextMessageContent(format: .html, :final formattedBody?) ||
              NoticeMessageContent(format: .html, :final formattedBody?) ||
              EmoteMessageContent(format: .html, :final formattedBody?) ||
              ImageMessageContent(format: .html, :final formattedBody?) ||
              FileMessageContent(format: .html, :final formattedBody?) ||
              AudioMessageContent(format: .html, :final formattedBody?) ||
              VideoMessageContent(format: .html, :final formattedBody?),
          _,
        ) =>
          "$prefix${_source(parseFragment(formattedBody)).replaceAll(RegExp(r"\n{3,}"), "\n\n").trim()}",
        (_, final caption?) => "$prefix$caption",
      };
    }

    return "";
  }

  static const _blocks = {
    "p",
    "div",
    "blockquote",
    "h1",
    "h2",
    "h3",
    "h4",
    "h5",
    "h6",
    "ul",
    "ol",
    "tr",
  };

  static String _children(Node node) => node.nodes.map(_source).join();

  static String _source(Node node) => switch (node) {
    Text(:final text) => text,
    Element(localName: "mx-reply") => "",
    Element(localName: "br") => "\n",
    Element(localName: "li") => "- ${_children(node).trim()}\n",
    Element(localName: "pre") => "```\n${node.text.trimRight()}\n```\n",
    Element(localName: "img", :final attributes)
        when attributes.containsKey("data-mx-emoticon") &&
            attributes["src"] != null =>
      ImagePack.emojiMarkdown(
        (attributes["alt"] ?? attributes["title"] ?? "emoji").replaceAll(
          ":",
          "",
        ),
        attributes["src"]!,
        description: attributes["title"]?.replaceFirst("Emoji: ", ""),
      ),
    Element(localName: "a", :final attributes) => switch (attributes["href"]
        ?.linkInfo) {
      (:final identifier, eventId: null, :final via) => switch (identifier[0]) {
        "@" =>
          "[@${node.text.replaceFirst("@", "").escapedLinkText}](matrix:u/${identifier.substring(1)})",
        "#" =>
          "[#${node.text.replaceFirst("#", "").escapedLinkText}](matrix:r/${identifier.substring(1)})",
        "!" =>
          "[#${node.text.replaceFirst("#", "").escapedLinkText}](matrix:roomid/${identifier.substring(1)}${via.toSet().lock.viaQuery})",
        _ => _children(node),
      },
      _ when node.text == attributes["href"] => node.text,
      _ when attributes["href"] != null =>
        "[${_children(node)}](${attributes["href"]})",
      _ => _children(node),
    },
    Element(:final localName) when _blocks.contains(localName) =>
      "\n${_children(node)}\n",
    _ => _children(node),
  };
}
