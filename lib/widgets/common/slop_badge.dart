import "package:material_ui/material_ui.dart";

/// Warns that an image declares it was AI generated with [generator].
/// When [expanded], the generator is shown inline instead of in a tooltip.
final class const SlopBadge(
  final String generator, {
  final bool expanded = false,
  super.key,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final message = "AI generated with $generator";
    final badge = Container(
      padding: expanded
          ? .symmetric(horizontal: 12, vertical: 8)
          : .symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: colorScheme.errorContainer,
        borderRadius: .all(.circular(expanded ? 12 : 6)),
      ),
      child: Row(
        mainAxisSize: .min,
        spacing: expanded ? 8 : 4,
        children: [
          Icon(
            Icons.warning,
            size: expanded ? 20 : 14,
            color: colorScheme.onErrorContainer,
          ),
          Flexible(
            child: Text(
              expanded ? message : "AI",
              style: (expanded ? textTheme.bodyMedium : textTheme.labelSmall)
                  ?.copyWith(color: colorScheme.onErrorContainer),
            ),
          ),
        ],
      ),
    );
    return expanded ? badge : Tooltip(message: message, child: badge);
  }
}
