import "package:flutter/gestures.dart";
import "package:linkify/linkify.dart";
import "package:material_ui/material_ui.dart";
import "package:nexus/helpers/extensions/get_link_info.dart";
import "package:nexus/helpers/matrix_linkifier.dart";
import "package:nexus/widgets/html/mention_chip.dart";

extension LinkifiedSpans on String {
  /// Splits this text into spans, with mentions as chips and other links
  /// tappable with the recognizer [linkRecognizer] gives for their URL.
  Iterable<InlineSpan> linkifiedSpans({
    required TextStyle linkStyle,
    required GestureRecognizer Function(String url) linkRecognizer,
    TextStyle? style,
    String? roomId,
  }) => linkifyText(this).map(
    (element) => switch (element) {
      LinkableElement(:final url) when url.linkInfo != null => WidgetSpan(
        alignment: .baseline,
        baseline: .alphabetic,
        child: MentionChip(url, roomId),
      ),
      LinkableElement(:final text, :final url) => TextSpan(
        text: text,
        style: linkStyle,
        mouseCursor: SystemMouseCursors.click,
        recognizer: linkRecognizer(url),
      ),
      _ => TextSpan(text: element.text, style: style),
    },
  );
}
