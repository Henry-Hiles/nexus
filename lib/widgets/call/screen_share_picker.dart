import "package:flutter_riverpod/flutter_riverpod.dart";
import "package:material_ui/material_ui.dart";
import "package:nexus/controllers/screen_sources.dart";
import "package:nexus/helpers/extensions/better_when.dart";

/// Picks a screen or window to share, popping with its source ID.
class const ScreenSharePicker({super.key}) extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);

    return AlertDialog(
      title: const Text("Share your screen"),
      content: SizedBox(
        width: 640,
        height: 400,
        child: ref
            .watch(ScreenSourcesController.provider)
            .betterWhen(
              data: (sources) => sources.isEmpty
                  ? const Center(child: Text("There's nothing to share"))
                  : GridView.extent(
                      maxCrossAxisExtent: 200,
                      mainAxisSpacing: 8,
                      crossAxisSpacing: 8,
                      children: sources
                          .map(
                            (source) => Card.outlined(
                              clipBehavior: .antiAlias,
                              child: InkWell(
                                onTap: () =>
                                    Navigator.of(context).pop(source.id),
                                child: Column(
                                  children: [
                                    Expanded(
                                      child: switch (source.thumbnail) {
                                        final thumbnail?
                                            when thumbnail.isNotEmpty =>
                                          Image.memory(
                                            thumbnail,
                                            fit: .contain,
                                          ),
                                        _ => Icon(
                                          source.type == .Screen
                                              ? Icons.monitor
                                              : Icons.web_asset,
                                          size: 48,
                                        ),
                                      },
                                    ),
                                    Padding(
                                      padding: const .all(8),
                                      child: Text(
                                        source.name,
                                        maxLines: 1,
                                        overflow: .ellipsis,
                                        style: theme.textTheme.labelLarge,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          )
                          .toList(),
                    ),
            ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text("Cancel"),
        ),
      ],
    );
  }
}
