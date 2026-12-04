import "package:fast_immutable_collections/fast_immutable_collections.dart";
import "package:material_ui/material_ui.dart";
import "package:hooks_riverpod/hooks_riverpod.dart";
import "package:nexus/controllers/pinned_events.dart";
import "package:nexus/helpers/hooks/chat_scroll.dart";
import "package:nexus/models/event.dart";
import "package:nexus/widgets/common/error_dialog.dart";
import "package:nexus/widgets/common/loading.dart";
import "package:nexus/widgets/renderers/event.dart";

final class const PinnedEventsDrawer(
  final String roomId, {
  required final IList<PopupMenuEntry> Function(Event event) getEventOptions,
  required final JumpToEvent jumpToEvent,
  super.key,
}) extends HookConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pinsProvider = ref.watch(PinnedEventsController.provider(roomId));
    final theme = Theme.of(context);

    return Drawer(
      width: 400,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          scrolledUnderElevation: 0,
          leading: Icon(Icons.push_pin),
          title: Text("Pinned Events"),
          actionsPadding: .only(right: 4),
          actions: [
            IconButton(
              onPressed: Scaffold.of(context).closeEndDrawer,
              icon: Icon(Icons.close),
              tooltip: "Close pinned events",
            ),
          ],
        ),
        body: switch (pinsProvider) {
          AsyncData(:final value) when value.isEmpty => Center(
            child: Column(
              mainAxisSize: .min,
              children: [
                Icon(
                  Icons.push_pin_outlined,
                  size: 48,
                  color: theme.colorScheme.onSurface,
                ),
                SizedBox(height: 12),
                Text("No pinned events", style: theme.textTheme.headlineSmall),
              ],
            ),
          ),
          AsyncData(:final value) ||
          AsyncLoading(:final value?) => ListView.builder(
            padding: .all(8),
            reverse: true,
            itemCount: value.length,
            itemBuilder: (context, index) {
              final rowId = value.reversed[index];

              return InkWell(
                borderRadius: .circular(12),
                onTap: () {
                  Navigator.of(context).pop();
                  jumpToEvent(rowId);
                },
                child: Padding(
                  padding: .symmetric(vertical: 4, horizontal: 4),
                  child: IgnorePointer(
                    child: EventRenderer(
                      rowId,
                      roomId: roomId,
                      maxLines: 2,
                      getEventOptions: getEventOptions,
                    ),
                  ),
                ),
              );
            },
          ),
          AsyncLoading() => Loading(),
          AsyncError(:final error, :final stackTrace) => ErrorDialog(
            error,
            stackTrace,
          ),
        },
      ),
    );
  }
}
