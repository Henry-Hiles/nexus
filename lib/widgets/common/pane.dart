import "package:material_ui/material_ui.dart";

/// One of the panes a wide window is split into, set apart from the window's
/// background and the other panes.
class const Pane({
  required final Widget child,
  final double? width,
  final double? height,

  final bool isDrawer = false,
  super.key,
}) extends StatelessWidget {
  static const double spacing = 12;
  static const double radius = 32;

  @override
  Widget build(BuildContext context) {
    final drawerTheme = DrawerTheme.of(context);
    return SizedBox(
      width: width,
      height: height,
      child: Material(
        color: Theme.of(context).colorScheme.surface,
        shape: RoundedRectangleBorder(borderRadius: .circular(radius)),
        clipBehavior: .antiAlias,
        child: isDrawer
            ? DrawerTheme(
                data: drawerTheme.copyWith(
                  backgroundColor: Colors.transparent,
                  elevation: 0,
                ),
                child: child,
              )
            : child,
      ),
    );
  }
}
