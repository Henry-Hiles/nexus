import "package:flutter/gestures.dart";
import "package:material_ui/material_ui.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";
import "package:nexus/helpers/extensions/linkified_spans.dart";
import "package:nexus/helpers/launch_helper.dart";

final class const LinkifiedText(
  final String text, {
  final String? roomId,
  final int? maxLines,
  final TextStyle? style,
  super.key,
}) extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) => Text.rich(
    TextSpan(
      style: style,
      children: text
          .linkifiedSpans(
            roomId: roomId,
            linkStyle: .new(
              color: Theme.of(context).colorScheme.primary,
              decoration: .underline,
            ),
            linkRecognizer: (url) =>
                TapGestureRecognizer()
                  ..onTap = () =>
                      ref.read(LaunchHelper.provider).launchUrl(.parse(url)),
          )
          .toList(),
    ),
    maxLines: maxLines,
    overflow: maxLines == null ? null : .ellipsis,
  );
}
