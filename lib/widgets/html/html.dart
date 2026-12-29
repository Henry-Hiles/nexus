import "dart:math";

import "package:collection/collection.dart";
import "package:flutter/gestures.dart";
import "package:flutter_hooks/flutter_hooks.dart";
import "package:hooks_riverpod/hooks_riverpod.dart";
import "package:html/dom.dart" as dom;
import "package:html/parser.dart";
import "package:m3e_loading_indicator/m3e_loading_indicator.dart";
import "package:material_ui/material_ui.dart";
import "package:nexus/helpers/extensions/get_link_info.dart";
import "package:nexus/helpers/extensions/linkified_spans.dart";
import "package:nexus/helpers/extensions/show_image_viewer.dart";
import "package:nexus/helpers/launch_helper.dart";
import "package:nexus/helpers/mxc_image.dart";
import "package:nexus/widgets/common/expandable_image.dart";
import "package:nexus/widgets/html/code_block.dart";
import "package:nexus/widgets/html/details.dart";
import "package:nexus/widgets/html/mention_chip.dart";
import "package:nexus/widgets/html/quoted.dart";
import "package:nexus/widgets/html/spoiler.dart";

class const Html(
  final String html, {
  final String? roomId,
  final TextStyle? textStyle,
  super.key,
}) extends HookConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final style = DefaultTextStyle.of(context).style.merge(textStyle);

    final (rendered, recognizers) = useMemoized(() {
      final renderer = HtmlRenderer(context, ref, [], roomId: roomId);
      return (
        renderer.render(parseFragment(html).nodes, style),
        renderer.recognizers,
      );
    }, [html, style, Theme.of(context), roomId]);
    useEffect(
      () => () {
        for (final recognizer in recognizers) {
          recognizer.dispose();
        }
      },
      [recognizers],
    );

    return rendered;
  }
}

/// Builds one paragraph of an [Html], adding the link recognizers it makes to
/// [recognizers] so they can be disposed.
class HtmlRenderer(
  final BuildContext context,
  final WidgetRef ref,
  final List<GestureRecognizer> recognizers, {
  final String? roomId,
}) {
  final spans = <InlineSpan>[];

  var pendingBreaks = 0;

  static const lineBreak = TextSpan(text: "\n");
  static final whitespace = RegExp("[ \t\n\r\f]+");
  static final hexColor = RegExp(r"^#[0-9a-fA-F]{6}$");

  bool get atLineStart =>
      spans.isEmpty || pendingBreaks > 0 || identical(spans.last, lineBreak);

  Widget render(Iterable<dom.Node> nodes, TextStyle style) {
    for (final node in nodes) {
      walk(node, style);
    }
    return Text.rich(TextSpan(children: spans));
  }

  Widget paragraph(Iterable<dom.Node> nodes, TextStyle style) => HtmlRenderer(
    context,
    ref,
    recognizers,
    roomId: roomId,
  ).render(nodes, style);

  void add(InlineSpan span) {
    // Breaks only go between spans, so none are at the start or end, and a
    // <br> already counts as one
    final breaks =
        pendingBreaks - (identical(spans.lastOrNull, lineBreak) ? 1 : 0);
    if (spans.isNotEmpty && breaks > 0) {
      spans.add(TextSpan(text: "\n" * breaks));
    }
    spans.add(span);
    pendingBreaks = 0;
  }

  void requestBreaks(int count) => pendingBreaks = max(pendingBreaks, count);

  GestureRecognizer linkRecognizer(String url) {
    final recognizer = TapGestureRecognizer()
      ..onTap = () => ref.read(LaunchHelper.provider).launchUrl(.parse(url));
    recognizers.add(recognizer);
    return recognizer;
  }

  TextStyle decorated(TextStyle style, TextDecoration decoration) =>
      style.copyWith(decoration: .combine([?style.decoration, decoration]));

  TextStyle linkStyle(TextStyle style) => decorated(
    style,
    .underline,
  ).copyWith(color: Theme.of(context).colorScheme.primary);

  /// Adds [node], with [recognizer] on its text if it's in a link.
  void walk(dom.Node node, TextStyle style, {GestureRecognizer? recognizer}) {
    switch (node) {
      case dom.Text(:final data):
        // Collapses whitespace like browsers, but not non-breaking spaces
        final collapsed = data.replaceAll(whitespace, " ");
        final text = atLineStart ? collapsed.trimLeft() : collapsed;
        if (text.isEmpty) return;

        if (recognizer == null) {
          text
              .linkifiedSpans(
                roomId: roomId,
                style: style,
                linkStyle: linkStyle(style),
                linkRecognizer: linkRecognizer,
              )
              .forEach(add);
        } else {
          add(
            TextSpan(
              text: text,
              style: style,
              recognizer: recognizer,
              mouseCursor: SystemMouseCursors.click,
            ),
          );
        }

      case final dom.Element element
          when !element.attributes.containsKey("data-mx-profile-fallback"):
        addElement(element, style, recognizer: recognizer);
    }
  }

  void addElement(
    dom.Element element,
    TextStyle style, {
    GestureRecognizer? recognizer,
  }) {
    final attributes = element.attributes;

    void children(TextStyle style, {int breaks = 0, GestureRecognizer? link}) {
      requestBreaks(breaks);
      for (final node in element.nodes) {
        walk(node, style, recognizer: link ?? recognizer);
      }
      requestBreaks(breaks);
    }

    void inline(Widget child, {PlaceholderAlignment alignment = .middle}) =>
        add(WidgetSpan(alignment: alignment, child: child));

    void block(Widget child) {
      requestBreaks(1);
      add(WidgetSpan(child: child));
      requestBreaks(1);
    }

    Color? color(String? hex) => switch (hex) {
      final hex? when hexColor.hasMatch(hex) => Color(
        0xff000000 | int.parse(hex.substring(1), radix: 16),
      ),
      _ => null,
    };

    switch (element.localName) {
      case "br":
        add(lineBreak);

      case "b" || "strong":
        children(style.copyWith(fontWeight: .bold));

      case "i" || "em":
        children(style.copyWith(fontStyle: .italic));

      case "u":
        children(decorated(style, .underline));

      case "s" || "del":
        children(decorated(style, .lineThrough));

      case "span" when attributes.containsKey("data-mx-spoiler"):
        inline(Spoiler(paragraph(element.nodes, style)), alignment: .bottom);

      case "span" || "font":
        children(
          style.copyWith(
            color: color(
              attributes["data-mx-color"] ??
                  (element.localName == "font" ? attributes["color"] : null),
            ),
            backgroundColor: color(attributes["data-mx-bg-color"]),
          ),
        );

      case "sup" || "sub":
        inline(
          paragraph(
            element.nodes,
            style.copyWith(fontSize: (style.fontSize ?? 14) * 0.75),
          ),
          alignment: element.localName == "sup" ? .top : .bottom,
        );

      case "code":
        add(
          TextSpan(
            text: element.text,
            style: style.copyWith(
              fontFamily: "bundled-mono",
              backgroundColor: Theme.of(context)
                  .colorScheme
                  .surfaceContainerHighest,
            ),
            recognizer: recognizer,
          ),
        );

      case "a":
        switch (attributes["href"]) {
          case final href? when href.linkInfo != null:
            add(
              WidgetSpan(
                alignment: .baseline,
                baseline: .alphabetic,
                child: MentionChip(href, roomId),
              ),
            );
          case final href?:
            children(linkStyle(style), link: linkRecognizer(href));
          case null:
            children(style);
        }

      case "img":
        if (Uri.tryParse(attributes["src"] ?? "") case final src?
            when src.isScheme("mxc")) {
          final isEmote = attributes.containsKey("data-mx-emoticon");
          final height =
              int.tryParse(attributes["height"] ?? "") ?? (isEmote ? 32 : 300);
          final image = Image(
            image: MxcImage(ref, .new(mxc: src)),
            semanticLabel: attributes["alt"] ?? attributes["title"],
            errorBuilder: (context, _, _) => Text(
              "Image Failed to Load",
              style: .new(color: Theme.of(context).colorScheme.error),
            ),
            height: height.toDouble(),
            // Emotes are given a fixed size, so they don't each relayout the
            // message when they load
            width:
                (int.tryParse(attributes["width"] ?? "") ??
                        (isEmote ? height : null))
                    ?.toDouble(),
            fit: isEmote ? .contain : null,
            loadingBuilder: (_, child, loadingProgress) =>
                loadingProgress == null ? child : const M3ELoadingIndicator(),
          );

          inline(
            isEmote
                // An InkWell each makes emote spam slow to build
                ? MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: GestureDetector(
                      onTap: () => context.showImageViewer(ref, .new(mxc: src)),
                      child: image,
                    ),
                  )
                : ExpandableImage(.new(mxc: src), child: image),
          );
        }

      case "h1" || "h2" || "h3" || "h4" || "h5" || "h6":
        const scales = [2.0, 1.5, 1.17, 1.0, 0.83, 0.67];
        children(
          style.copyWith(
            fontSize:
                (style.fontSize ?? 14) *
                scales[int.parse(element.localName!.substring(1)) - 1],
            fontWeight: .bold,
          ),
          breaks: 2,
        );

      case "p":
        children(style, breaks: 2);

      // Also table and list parts outside of a table or list
      case "div" ||
          "li" ||
          "summary" ||
          "caption" ||
          "thead" ||
          "tbody" ||
          "tr" ||
          "th" ||
          "td":
        children(style, breaks: 1);

      case "pre":
        block(
          CodeBlock(
            element.text.trimRight(),
            lang:
                element.children
                    .firstWhereOrNull((child) => child.localName == "code")
                    ?.classes
                    .firstWhereOrNull((name) => name.startsWith("language-"))
                    ?.substring("language-".length) ??
                "",
          ),
        );

      case "blockquote":
        block(Quoted(paragraph(element.nodes, style)));

      case "hr":
        block(Divider());

      case "ul" || "ol":
        final start = int.tryParse(attributes["start"] ?? "") ?? 1;
        block(
          Column(
            crossAxisAlignment: .start,
            mainAxisSize: .min,
            children: element.children
                .where((child) => child.localName == "li")
                .indexed
                .map(
                  (item) => Row(
                    crossAxisAlignment: .start,
                    mainAxisSize: .min,
                    spacing: 6,
                    children: [
                      Text(
                        element.localName == "ol" ? "${start + item.$1}." : "•",
                        style: style,
                      ),
                      Flexible(child: paragraph(item.$2.nodes, style)),
                    ],
                  ),
                )
                .toList(),
          ),
        );

      case "details":
        final summary = element.children.firstWhereOrNull(
          (child) => child.localName == "summary",
        );
        block(
          Details(
            paragraph(summary?.nodes ?? const [], style),
            paragraph(element.nodes.where((node) => node != summary), style),
          ),
        );

      case "table":
        final caption = element.children.firstWhereOrNull(
          (child) => child.localName == "caption",
        );
        final rows = element.children
            .expand(
              (child) => switch (child.localName) {
                "tr" => [child],
                "thead" ||
                "tbody" => child.children.where((row) => row.localName == "tr"),
                _ => const <dom.Element>[],
              },
            )
            .map(
              (row) => row.children
                  .where((cell) => const {"th", "td"}.contains(cell.localName))
                  .toList(),
            )
            .toList();
        final columns = rows.map((row) => row.length).maxOrNull ?? 0;

        block(
          Column(
            crossAxisAlignment: .start,
            mainAxisSize: .min,
            children: [
              if (caption != null) paragraph(caption.nodes, style),
              if (columns > 0)
                SingleChildScrollView(
                  scrollDirection: .horizontal,
                  child: Table(
                    border: .all(color: Theme.of(context).dividerColor),
                    defaultColumnWidth: const IntrinsicColumnWidth(),
                    children: rows
                        .map(
                          (row) => TableRow(
                            children: [
                              ...row.map(
                                (cell) => Padding(
                                  padding: .all(4),
                                  child: paragraph(
                                    cell.nodes,
                                    cell.localName == "th"
                                        ? style.copyWith(fontWeight: .bold)
                                        : style,
                                  ),
                                ),
                              ),
                              ...List.filled(
                                columns - row.length,
                                const SizedBox.shrink(),
                              ),
                            ],
                          ),
                        )
                        .toList(),
                  ),
                ),
            ],
          ),
        );
    }
  }
}
