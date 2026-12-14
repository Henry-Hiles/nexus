import "package:dynamic_color/dynamic_color.dart";
import "package:material_ui/material_ui.dart";

/// Green colors for positive things, like accepting knocks or new pins,
/// harmonized so they fit the current theme.
class const SuccessColors(final ColorScheme scheme)
    extends ThemeExtension<SuccessColors> {
  static SuccessColors forScheme(ColorScheme colorScheme) => .new(
    .fromSeed(
      seedColor: Colors.green.harmonizeWith(colorScheme.primary),
      brightness: colorScheme.brightness,
    ),
  );

  @override
  SuccessColors copyWith({ColorScheme? scheme}) => .new(scheme ?? this.scheme);

  @override
  SuccessColors lerp(SuccessColors? other, double t) =>
      other == null ? this : .new(.lerp(scheme, other.scheme, t));
}

extension SuccessScheme on ThemeData {
  ColorScheme get successScheme =>
      (extension<SuccessColors>() ?? .forScheme(colorScheme)).scheme;
}
