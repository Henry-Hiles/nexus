import "package:flutter_hooks/flutter_hooks.dart";
import "package:material_ui/material_ui.dart";
import "package:nexus/helpers/extensions/linkify_html.dart";
import "package:nexus/helpers/extensions/truncate_html.dart";
import "package:nexus/widgets/common/linkified_text.dart";
import "package:nexus/widgets/html/html.dart";

/// A message's text, from its [html] if it has any.
///
/// Long messages are cut short until expanded, as rendering them in full
/// blocks the UI, which can get the app disconnected by the compositor.
class const MessageBody(
  final String body, {
  final String? html,
  final String? roomId,
  final TextStyle? style,
  final int? maxLines,
  super.key,
}) extends HookWidget {
  static const maxLength = 2000;
  static const maxElements = 100;

  @override
  Widget build(BuildContext context) {
    final expanded = useState(false);

    // Kept between builds, as parsing long HTML is slow
    final (:text, :truncated) = useMemoized(
      () => switch ((html, expanded.value)) {
        (final html?, true) => (text: html.linkifiedHtml, truncated: false),
        (final html?, false) => switch (html.truncatedHtml(
          maxLength: maxLength,
          maxElements: maxElements,
        )) {
          (:final html, :final truncated) => (
            text: html.linkifiedHtml,
            truncated: truncated,
          ),
        },
        (null, true) => (text: body, truncated: false),
        (null, false) => body.truncatedText(maxLength: maxLength),
      },
      [body, html, expanded.value],
    );

    final rendered = html == null
        ? LinkifiedText(text, roomId: roomId, style: style, maxLines: maxLines)
        : Html(text, roomId: roomId, textStyle: style);

    if (!truncated && !expanded.value) return rendered;

    return Column(
      crossAxisAlignment: .start,
      spacing: 8,
      children: [
        rendered,
        TextButton.icon(
          onPressed: () => expanded.value = !expanded.value,
          icon: Icon(expanded.value ? Icons.expand_less : Icons.expand_more),
          label: Text(expanded.value ? "Show less" : "Show more"),
        ),
      ],
    );
  }
}
