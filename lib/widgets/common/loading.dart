import "package:m3e_loading_indicator/m3e_loading_indicator.dart";
import "package:material_ui/material_ui.dart";

class const Loading({super.key, final double? dimension})
    extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: .all(16),
      child: M3ELoadingIndicator(
        constraints: dimension == null ? null : .tight(.square(dimension!)),
      ),
    ),
  );
}
