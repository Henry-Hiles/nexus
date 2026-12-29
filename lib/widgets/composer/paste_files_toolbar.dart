import "package:flutter_hooks/flutter_hooks.dart";
import "package:material_ui/material_ui.dart";
import "package:pasteboard/pasteboard.dart";

class const PasteFilesToolbar(
  final EditableTextState editableText, {
  required final Future<bool> Function() pasteFiles,
  required final bool canAttach,
  super.key,
}) extends HookWidget {
  @override
  Widget build(BuildContext context) {
    final items = editableText.contextMenuButtonItems
        .map(
          (item) => item.type == .paste
              ? item.copyWith(
                  onPressed: () async {
                    editableText.hideToolbar();
                    if (!await pasteFiles()) item.onPressed?.call();
                  },
                )
              : item,
        )
        .toList();

    final hasPaste = items.any((item) => item.type == .paste);
    final canPasteFiles =
        useFuture(
          useMemoized(
            () async =>
                !hasPaste &&
                canAttach &&
                ((await Pasteboard.files().onError((_, _) => const []))
                        .isNotEmpty ||
                    await Pasteboard.image.onError((_, _) => null) != null),
          ),
        ).data ??
        false;

    if (canPasteFiles) {
      final selectAll = items.indexWhere((item) => item.type == .selectAll);
      items.insert(
        selectAll == -1 ? items.length : selectAll,
        .new(
          type: .paste,
          onPressed: () {
            editableText.hideToolbar();
            pasteFiles();
          },
        ),
      );
    }

    return AdaptiveTextSelectionToolbar.buttonItems(
      anchors: editableText.contextMenuAnchors,
      buttonItems: items,
    );
  }
}
