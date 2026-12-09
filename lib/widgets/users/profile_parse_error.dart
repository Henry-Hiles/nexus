import "package:material_ui/material_ui.dart";

/// Shown when a profile (global or per-message) failed to parse, so missing
/// fields aren't silently hidden.
class const ProfileParseError(final String error, {super.key})
    extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Tooltip(
      message: error,
      child: Row(
        mainAxisSize: .min,
        spacing: 4,
        children: [
          Icon(Icons.error_outline, size: 16, color: colorScheme.error),
          Flexible(
            child: Text(
              "Couldn't parse this profile",
              style: TextStyle(color: colorScheme.error),
            ),
          ),
        ],
      ),
    );
  }
}
