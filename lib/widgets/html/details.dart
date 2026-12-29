import "package:material_ui/material_ui.dart";
import "package:flutter_hooks/flutter_hooks.dart";

/// A `<details>` element, showing [child] when its [summary] is tapped.
class const Details(final Widget summary, final Widget child, {super.key})
    extends HookWidget {
  @override
  Widget build(BuildContext context) {
    final open = useState(false);

    return Column(
      crossAxisAlignment: .start,
      mainAxisSize: .min,
      children: [
        InkWell(
          onTap: () => open.value = !open.value,
          child: Row(
            mainAxisSize: .min,
            children: [
              Icon(open.value ? Icons.arrow_drop_down : Icons.arrow_right),
              Flexible(child: summary),
            ],
          ),
        ),
        if (open.value) Padding(padding: .only(left: 24), child: child),
      ],
    );
  }
}
