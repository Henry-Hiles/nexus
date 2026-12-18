import "dart:math";

import "package:flutter/semantics.dart";
import "package:flutter/services.dart";
import "package:flutter_hooks/flutter_hooks.dart";
import "package:material_ui/material_ui.dart";
import "package:nexus/models/suggestion.dart";

typedef SuggestionKeyHandler = KeyEventResult Function(KeyEvent event);

/// Suggestions for what's being typed, which the arrow keys highlight and
/// Enter picks. Rows that can't be picked can go in [header] and [footer].
class const SuggestionList(
  final Object? query,
  final List<Suggestion> options, {
  required final ObjectRef<SuggestionKeyHandler?> keyHandler,
  final List<Widget> header = const [],
  final List<Widget> footer = const [],
  super.key,
}) extends HookWidget {
  @override
  Widget build(BuildContext context) {
    // Kept with its query, so that a new search starts at the top
    final highlight = useState((query: query, index: 0));
    final selected = options.isEmpty
        ? -1
        : highlight.value.query == query
        ? min(highlight.value.index, options.length - 1)
        : 0;
    final previous = usePrevious(selected);
    final selectedKey = useMemoized(GlobalKey.new);

    useEffect(() {
      final ScrollPositionAlignmentPolicy policy = selected < (previous ?? 0)
          ? .keepVisibleAtStart
          : .keepVisibleAtEnd;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (selectedKey.currentContext case final context?) {
          Scrollable.ensureVisible(
            context,
            alignmentPolicy: policy,
            duration: Durations.short2,
          );
        }
      });
      return null;
    }, [selected]);

    KeyEventResult handleKey(KeyEvent event) {
      if (selected < 0 ||
          event is KeyUpEvent ||
          HardwareKeyboard.instance.isShiftPressed) {
        return .ignored;
      }

      switch (event.logicalKey) {
        case .arrowDown || .arrowUp:
          final step = event.logicalKey == .arrowDown ? 1 : -1;
          final index = (selected + step).clamp(0, options.length - 1);
          highlight.value = (query: query, index: index);
          SemanticsService.sendAnnouncement(
            View.of(context),
            "${options[index].title}, ${index + 1} of ${options.length}",
            Directionality.of(context),
          );
          return .handled;
        case .enter when event is KeyDownEvent:
          options[selected].onSelect();
          return .handled;
        default:
          return .ignored;
      }
    }

    final latest = useRef(handleKey)..value = handleKey;
    useEffect(() {
      if (options.isEmpty) return null;
      KeyEventResult handler(KeyEvent event) => latest.value(event);
      keyHandler.value = handler;
      // Another list, e.g. for a new trigger character, may have replaced it
      return () {
        if (keyHandler.value == handler) keyHandler.value = null;
      };
    }, [keyHandler, options.isEmpty]);

    if (options.isEmpty && header.isEmpty && footer.isEmpty) {
      return SizedBox(width: .infinity);
    }

    final theme = Theme.of(context);
    return Card(
      color: theme.colorScheme.surfaceContainer,
      margin: .only(bottom: 8),
      clipBehavior: .antiAlias,
      child: ConstrainedBox(
        constraints: .new(maxHeight: 380),
        child: ListView(
          shrinkWrap: true,
          padding: .all(8),
          children: [
            ...header,
            ...options.indexed.map(
              (entry) => ListTile(
                key: entry.$1 == selected ? selectedKey : null,
                selected: entry.$1 == selected,
                selectedTileColor: theme.colorScheme.secondaryContainer,
                shape: RoundedRectangleBorder(
                  borderRadius: .all(.circular(12)),
                ),
                leading: entry.$2.leading,
                title: Text(entry.$2.title),
                subtitle: entry.$2.subtitle == null
                    ? null
                    : Text(
                        entry.$2.subtitle!,
                        maxLines: 1,
                        overflow: .ellipsis,
                      ),
                onTap: entry.$2.onSelect,
              ),
            ),
            ...footer,
          ],
        ),
      ),
    );
  }
}
