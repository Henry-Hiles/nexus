import "package:fast_immutable_collections/fast_immutable_collections.dart";
import "package:html/dom.dart";
import "package:html/parser.dart";

extension TruncateHtml on String {
  /// This HTML cut down to at most [maxLength] characters of text and
  /// [maxElements] elements, ending in an ellipsis if anything was cut.
  ({String html, bool truncated}) truncatedHtml({
    required int maxLength,
    required int maxElements,
  }) {
    // Cuts the children of [node] down to the [budget], returning what's left
    // of it, which is negative once anything was cut.
    ({int length, int elements}) truncate(
      Node node,
      ({int length, int elements}) budget,
    ) => node.nodes.toIList().fold(budget, (budget, child) {
      // Everything after a cut is removed
      if (budget.length < 0 || budget.elements < 0) {
        child.remove();
        return budget;
      }

      switch (child) {
        case Text(:final data) when data.runes.length > budget.length:
          child.data =
              "${String.fromCharCodes(data.runes.take(budget.length))}…";
          return (length: -1, elements: budget.elements);

        case Text(:final data):
          return (
            length: budget.length - data.runes.length,
            elements: budget.elements,
          );

        case Element() when budget.elements == 0:
          child.replaceWith(Text("…"));
          return (length: budget.length, elements: -1);

        case Element():
          return truncate(child, (
            length: budget.length,
            elements: budget.elements - 1,
          ));

        default:
          return budget;
      }
    });

    final fragment = parseFragment(this);
    final left = truncate(fragment, (length: maxLength, elements: maxElements));

    return (
      html: fragment.outerHtml,
      truncated: left.length < 0 || left.elements < 0,
    );
  }

  /// This text cut down to at most [maxLength] characters, ending in an
  /// ellipsis if anything was cut.
  ({String text, bool truncated}) truncatedText({required int maxLength}) =>
      runes.length > maxLength
      ? (
          text: "${String.fromCharCodes(runes.take(maxLength))}…",
          truncated: true,
        )
      : (text: this, truncated: false);
}
