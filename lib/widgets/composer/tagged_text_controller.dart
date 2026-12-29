import "dart:math";

import "package:collection/collection.dart";
import "package:fast_immutable_collections/fast_immutable_collections.dart";
import "package:material_ui/material_ui.dart";
import "package:nexus/helpers/extensions/escape_link_text.dart";

typedef TextTag = ({int start, int end, String markdown});

typedef TagSearch = ({String trigger, String query, int start});

class TaggedTextController({super.text}) extends TextEditingController {
  /// Mentions and custom emoji, labelled by the first or second group.
  static final pattern = RegExp(
    r"\[([@#](?:[^\]\\]|\\.)*)\]\(matrix:(?:u|roomid|r)/[^)\s]+\)"
    r'|!\[(:[^\]\s]+:)\]\(mxc://[^)\s]+(?: "(?:[^"\\]|\\.)*")?\)',
  );

  static final searchPattern = RegExp(r"(?:^|\s)([@#:])([\w.:+-]*)$");

  factory TaggedTextController.fromMarkdown(String markdown) {
    String labelOf(Match match) => match[1]?.unescapedLinkText ?? match[2]!;
    final (:tags, removed: _) = pattern.allMatches(markdown).fold(
      (tags: const IList<TextTag>.empty(), removed: 0),
      (previous, match) {
        final start = match.start - previous.removed;
        final label = labelOf(match);
        return (
          tags: previous.tags.add((
            start: start,
            end: start + label.length,
            markdown: match[0]!,
          )),
          removed: previous.removed + match[0]!.length - label.length,
        );
      },
    );

    return TaggedTextController(
      text: markdown.replaceAllMapped(pattern, labelOf),
    )..tags = tags;
  }

  IList<TextTag> tags = const .empty();

  /// The start of the search that was dismissed, so it stays hidden.
  int? dismissedSearch;

  String get markdown => tags
      .sortedBy<num>((tag) => -tag.start)
      .fold(
        text,
        (text, tag) => text.replaceRange(tag.start, tag.end, tag.markdown),
      );

  TagSearch? get search {
    final search = searchIn(value, tags);
    return search?.start == dismissedSearch ? null : search;
  }

  static TagSearch? searchIn(TextEditingValue value, IList<TextTag> tags) {
    final TextEditingValue(:text, :selection) = value;
    if (!selection.isValid || !selection.isCollapsed) return null;
    final cursor = selection.baseOffset;
    final match = searchPattern.firstMatch(text.substring(0, cursor));
    if (match == null) return null;

    final start = cursor - match[2]!.length - 1;
    if (tags.any((tag) => tag.start < cursor && tag.end > start)) return null;
    return (trigger: match[1]!, query: match[2]!, start: start);
  }

  void dismissSearch() {
    dismissedSearch = search?.start;
    notifyListeners();
  }

  /// Replaces the selection, or the text from [from] to the cursor, with
  /// [markdown] and a space, as a tag if it's a mention or custom emoji.
  void insert(String markdown, {int? from}) {
    final end = selection.isValid ? selection.end : text.length;
    final start = from ?? (selection.isValid ? selection.start : end);
    final match = pattern.matchAsPrefix(markdown);
    final isTag = match != null && match.end == markdown.length;
    final label = isTag ? match[1]?.unescapedLinkText ?? match[2]! : markdown;

    value = .new(
      text: text.replaceRange(start, end, "$label "),
      selection: .collapsed(offset: start + label.length + 1),
    );

    if (isTag) {
      tags = tags.add((
        start: start,
        end: start + label.length,
        markdown: markdown,
      ));
      notifyListeners();
    }
  }

  /// Moves the tags after each edit, dropping those edited inside, and
  /// deleting the whole of a tag that's partly deleted.
  @override
  set value(TextEditingValue newValue) {
    final old = text;
    if (old != newValue.text && tags.isNotEmpty) {
      final cursor = newValue.selection.isValid
          ? newValue.selection.end
          : newValue.text.length;
      final maxSuffix = min(old.length, newValue.text.length - cursor);
      var suffix = 0;
      while (suffix < maxSuffix &&
          old[old.length - 1 - suffix] ==
              newValue.text[newValue.text.length - 1 - suffix]) {
        suffix++;
      }
      final maxStart = min(old.length, newValue.text.length) - suffix;
      var start = 0;
      while (start < maxStart && old[start] == newValue.text[start]) {
        start++;
      }
      var oldEnd = old.length - suffix;
      var newEnd = newValue.text.length - suffix;

      final touched = tags.where(
        (tag) => tag.start < oldEnd && tag.end > start,
      );
      if (newEnd == start && touched.isNotEmpty) {
        start = min(start, touched.map((tag) => tag.start).min);
        oldEnd = max(oldEnd, touched.map((tag) => tag.end).max);
        newEnd = start;
        newValue = .new(
          text: old.replaceRange(start, oldEnd, ""),
          selection: .collapsed(offset: start),
        );
      }

      final shift = newEnd - oldEnd;
      tags = .new(
        tags
            .where((tag) => tag.end <= start || tag.start >= oldEnd)
            .map(
              (tag) => tag.start >= oldEnd
                  ? (
                      start: tag.start + shift,
                      end: tag.end + shift,
                      markdown: tag.markdown,
                    )
                  : tag,
            ),
      );
    }

    // Typing on keeps a search dismissed, but moving out of it, e.g. by
    // deleting its trigger character, doesn't
    if (searchIn(newValue, tags)?.start != dismissedSearch) {
      dismissedSearch = null;
    }
    super.value = newValue;
  }

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    if (tags.isEmpty) {
      return super.buildTextSpan(
        context: context,
        style: style,
        withComposing: withComposing,
      );
    }

    final tagStyle = TextStyle(
      color: Theme.of(context).colorScheme.primary,
      fontWeight: .bold,
    );
    final sorted = tags.sortedBy<num>((tag) => tag.start);
    return .new(
      style: style,
      children: [
        ...sorted.indexed.expand(
          (entry) => [
            TextSpan(
              text: text.substring(
                entry.$1 == 0 ? 0 : sorted[entry.$1 - 1].end,
                entry.$2.start,
              ),
            ),
            TextSpan(
              text: text.substring(entry.$2.start, entry.$2.end),
              style: tagStyle,
            ),
          ],
        ),
        TextSpan(text: text.substring(sorted.lastOrNull?.end ?? 0)),
      ],
    );
  }
}
