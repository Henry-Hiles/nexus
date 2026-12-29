import "package:fast_immutable_collections/fast_immutable_collections.dart";
import "package:flutter_hooks/flutter_hooks.dart";
import "package:material_ui/material_ui.dart";
import "package:material_adaptive_sheets/material_adaptive_sheets.dart";

/// Chooses which of a room's [aliases] it publishes, and which one of those is canonical.
class const AliasesSheet({
  required final ISet<String> aliases,
  required final String? canonical,
  required final ISet<String> alternatives,

  /// The canonical alias, and the other published ones. Null shows them read-only.
  required final void Function(String? canonical, ISet<String> alternatives)?
  onSave,
  super.key,
}) extends HookWidget {
  @override
  Widget build(BuildContext context) {
    final chosenCanonical = useState(canonical);
    final published = useState(alternatives.addAll([?canonical]));

    void setPublished(String alias, bool isPublished) {
      published.value = isPublished
          ? published.value.add(alias)
          : published.value.remove(alias);
      if (!isPublished && chosenCanonical.value == alias) {
        chosenCanonical.value = null;
      }
    }

    return SheetLayout(
      title: Text("Aliases"),
      actions: [
        TextButton(
          onPressed: Navigator.of(context).pop,
          child: Text(onSave == null ? "Close" : "Cancel"),
        ),
        if (onSave case final onSave?)
          TextButton(
            onPressed: () {
              Navigator.of(context).pop();
              onSave(
                chosenCanonical.value,
                published.value.removeAll([?chosenCanonical.value]),
              );
            },
            child: Text("Save"),
          ),
      ],
      children: [
        if (onSave == null)
          Text("You don't have permission to change the room's aliases.")
        else ...[
          Text(
            "Star an item to set it as the room's canonical alias, the alias used to advertise and access the room",
          ),
          Text(
            "Other checked items will be set as alternate aliases, which can still be used to join/access the room but are not as prominently advertised.",
          ),
        ],
        if (aliases.isEmpty)
          Text(
            onSave == null
                ? "No aliases"
                : "No aliases, add a local alias first",
          )
        else
          ...aliases.map(
            (alias) => CheckboxListTile(
              value: published.value.contains(alias),
              onChanged: onSave == null
                  ? null
                  : (checked) => setPublished(alias, checked ?? false),
              title: Text(alias, overflow: .ellipsis),
              secondary: IconButton(
                tooltip: chosenCanonical.value == alias
                    ? "Canonical alias"
                    : "Make canonical alias",
                isSelected: chosenCanonical.value == alias,
                icon: Icon(Icons.star_border),
                selectedIcon: Icon(Icons.star),
                onPressed: onSave == null
                    ? null
                    : () {
                        chosenCanonical.value = alias;
                        setPublished(alias, true);
                      },
              ),
            ),
          ),
      ],
    );
  }
}
