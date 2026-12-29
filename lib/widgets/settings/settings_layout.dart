import "dart:async";

import "package:collection/collection.dart";
import "package:fast_immutable_collections/fast_immutable_collections.dart";
import "package:material_ui/material_ui.dart";
import "package:flutter_hooks/flutter_hooks.dart";
import "package:hooks_riverpod/hooks_riverpod.dart";
import "package:hooks_riverpod/misc.dart";
import "package:m3e_card_list/m3e_card_list.dart";
import "package:navigation_rail_m3e/navigation_rail_m3e.dart";
import "package:nexus/helpers/hooks/pusk_list_controller.dart";
import "package:nexus/helpers/extensions/better_when.dart";
import "package:nexus/helpers/extensions/weighted_search.dart";
import "package:nexus/models/settings_category.dart";
import "package:nexus/widgets/pages/settings_category.dart";
import "package:nexus/widgets/common/section_header.dart";
import "package:nexus/widgets/common/highlight_wrapper.dart";
import "package:nexus/widgets/common/m3e_rail_theme.dart";
import "package:pusk_list/pusk_list.dart";

/// A settings screen split into categories: a list of them that opens each
/// as its own page on narrow screens, or a rail beside the selected one.
class const SettingsLayout({
  required final String title,
  required final ProviderListenable<
    AsyncValue<IMap<String, IList<SettingsCategory>>>
  >
  sectionsProvider,
  final List<Widget> actions = const [],
  super.key,
}) extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) => LayoutBuilder(
    builder: (_, constraints) => HookBuilder(
      builder: (context) {
        final categoriesArePages = constraints.maxWidth < 550;

        final selected = useState(0);

        final highlightedMatch = useState<(int, int)?>(null);
        final listController = usePuskListController();

        final searchBar = SearchAnchor.bar(
          barHintText: "Search...",
          isFullScreen: categoriesArePages,
          suggestionsBuilder: (suggestionsContext, controller) async {
            // Only searched once shown, by which point these have loaded
            final categories =
                ref.read(sectionsProvider).value ?? const IMap.empty();
            final matches = categories.values.flattenedToList
                .asMap()
                .entries
                .expand(
                  (categoryEntry) =>
                      categoryEntry.value.settings.asMap().entries.map(
                        (settingEntry) => (
                          (categoryEntry.key, settingEntry.key),
                          settingEntry.value,
                        ),
                      ),
                )
                .search(
                  controller.text,
                  (match) => [(match.$2.title, 2), (match.$2.description, 1)],
                );

            return matches.map(
              (match) => ListTile(
                onTap: () async {
                  if (context.mounted) Navigator.of(suggestionsContext).pop();
                  controller.text = "";

                  if (categoriesArePages) {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (context) => SettingsCategoryPage(
                          match.$1.$1,
                          sectionsProvider: sectionsProvider,
                          initialHighlight: match.$1.$2,
                        ),
                      ),
                    );
                  } else {
                    selected.value = match.$1.$1;
                    highlightedMatch.value = match.$1;
                    // Wait for the selected category's list to be built
                    await WidgetsBinding.instance.endOfFrame;
                    if (listController.isAttached) {
                      unawaited(
                        listController.animateToKey(
                          match.$1,
                          alignment: 0.5,
                          duration: Durations.extralong1,
                          curve: Curves.easeInOut,
                        ),
                      );
                    }
                    await Future.delayed(Durations.extralong4, () {
                      if (highlightedMatch.value == match.$1) {
                        highlightedMatch.value = null;
                      }
                    });
                  }
                },
                leading: Icon(match.$2.icon),
                title: Text(match.$2.title),
                subtitle: Text(match.$2.description),
              ),
            );
          },
        );

        final settingsContent = Scaffold(
          appBar: AppBar(
            title: Text(title),
            actionsPadding: .symmetric(horizontal: 12),
            actions: actions,
          ),
          floatingActionButton: categoriesArePages
              ? null
              : ref
                    .watch(sectionsProvider)
                    .value
                    ?.values
                    .flattenedToList
                    .elementAtOrNull(selected.value)
                    ?.floatingActionButton,
          body: ref
              .watch(sectionsProvider)
              .betterWhen(
                skipLoadingOnReload: true,
                data: (sections) => categoriesArePages
                    ? CustomScrollView(
                        slivers: [
                          SliverToBoxAdapter(
                            child: Padding(
                              padding: EdgeInsets.all(12).copyWith(bottom: 8),
                              child: searchBar,
                            ),
                          ),
                          ...sections
                              .mapTo(
                                (section, categories) => [
                                  SliverToBoxAdapter(
                                    child: SectionHeader(
                                      section,
                                      padding: const .fromLTRB(16, 20, 16, 8),
                                    ),
                                  ),
                                  SliverM3ECardList(
                                    padding: .symmetric(
                                      horizontal: 4,
                                      vertical: 8,
                                    ),
                                    margin: .symmetric(horizontal: 12),
                                    color: Theme.of(context)
                                        .colorScheme
                                        .surfaceContainerHigh,
                                    itemCount: categories.length,
                                    onTap: (index) => Navigator.of(context)
                                        .push(
                                          MaterialPageRoute(
                                            builder: (context) =>
                                                SettingsCategoryPage(
                                                  sections
                                                      .values
                                                      .flattenedToList
                                                      .indexOf(
                                                        categories[index],
                                                      ),
                                                  sectionsProvider:
                                                      sectionsProvider,
                                                ),
                                          ),
                                        ),
                                    itemBuilder: (context, index) => ListTile(
                                      leading: Icon(categories[index].icon),
                                      title: Text(categories[index].title),
                                    ),
                                  ),
                                ],
                              )
                              .flattened,
                        ],
                      )
                    : Row(
                        children: [
                          M3ERailTheme(
                            builder: (_) => NavigationRailM3E(
                              type: .alwaysExpand,
                              trailing: searchBar,
                              scrollable: true,
                              sections: sections
                                  .mapTo(
                                    (
                                      categoryGroup,
                                      categories,
                                    ) => NavigationRailM3ESection(
                                      header: Text(categoryGroup),
                                      destinations: categories
                                          .map(
                                            (category) =>
                                                NavigationRailM3EDestination(
                                                  icon: Icon(category.icon),
                                                  label: category.title,
                                                ),
                                          )
                                          .toList(),
                                    ),
                                  )
                                  .toList(),
                              selectedIndex: selected.value,
                              onDestinationSelected: (value) =>
                                  selected.value = value,
                            ),
                          ),
                          VerticalDivider(),
                          Expanded(
                            child: Builder(
                              builder: (context) {
                                final settings = sections
                                    .values
                                    .flattenedToList[selected.value]
                                    .settings;

                                return PuskList(
                                  controller: listController,
                                  padding: .symmetric(vertical: 12),
                                  itemCount: settings.length,
                                  itemKey: (index) => (selected.value, index),
                                  estimatedExtent: 72,
                                  itemBuilder: (_, index) {
                                    final setting = settings[index];
                                    return Padding(
                                      padding: .only(bottom: 4),
                                      child: HighlightWrapper(
                                        setting.builder(
                                          setting.title,
                                          setting.description,
                                          setting.icon,
                                        ),
                                        isHighlighted:
                                            highlightedMatch.value ==
                                            (selected.value, index),
                                      ),
                                    );
                                  },
                                );
                              },
                            ),
                          ),
                        ],
                      ),
              ),
        );

        return constraints.maxWidth < 650
            ? settingsContent
            : Dialog(
                constraints: .loose(.new(900, 600)),
                clipBehavior: .antiAlias,
                child: settingsContent,
              );
      },
    ),
  );
}
