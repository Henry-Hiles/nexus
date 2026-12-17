import "package:material_ui/material_ui.dart";
import "package:nexus/helpers/extensions/success_scheme.dart";

extension SchemeToTheme on ColorScheme {
  ThemeData get theme {
    final textTheme = ThemeData(
      fontFamily: "bundled-sans",
      fontFamilyFallback: [
        "emoji",
        // TODO: Remove once on Flutter 3.50, whose Linux arm64 engine uses
        // fontconfig and so understands the "emoji" alias
        "Noto Color Emoji",
        "Twemoji",
      ],
      brightness: brightness,
    ).textTheme;
    return .from(colorScheme: this).copyWith(
      cardTheme: .new(color: surfaceContainer, elevation: 0),
      badgeTheme: .new(backgroundColor: primary, textColor: onPrimary),
      // The 2024 M3 indicators and sliders, which are opt-in until year2023
      // defaults to false
      // ignore: deprecated_member_use
      progressIndicatorTheme: const .new(year2023: false),
      // ignore: deprecated_member_use
      sliderTheme: const .new(year2023: false),
      popupMenuTheme: .new(
        shape: RoundedRectangleBorder(borderRadius: .circular(16)),
        color: surfaceContainerHigh,
      ),
      // So ink at the edges of a sheet doesn't spill past its rounded corners
      bottomSheetTheme: .new(clipBehavior: .antiAlias),
      appBarTheme: AppBarTheme(
        titleSpacing: 0,
        backgroundColor: surfaceContainerLow,
      ),
      tooltipTheme: .new(
        textStyle: textTheme.labelLarge?.copyWith(
          fontSize: 16,
          fontWeight: .w600,
        ),
        padding: .all(8),
        decoration: BoxDecoration(
          color: surfaceContainerHighest,
          borderRadius: .circular(8),
        ),
      ),
      iconButtonTheme: .new(variant: .material3Expressive),
      textTheme: textTheme,
      inputDecorationTheme: const InputDecorationTheme(
        border: OutlineInputBorder(),
      ),
      extensions: [SuccessColors.forScheme(this)],
    );
  }
}
