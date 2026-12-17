import "package:material_ui/material_ui.dart";

final class const SectionHeader(
  final String text, {
  final EdgeInsetsGeometry padding = const .fromLTRB(16, 16, 16, 8),
  super.key,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: padding,
      child: Text(
        text,
        style: theme.textTheme.titleSmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}
