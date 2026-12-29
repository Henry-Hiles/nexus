import "dart:async";

import "package:collection/collection.dart";
import "package:material_ui/material_ui.dart";
import "package:flutter_hooks/flutter_hooks.dart";
import "package:hooks_riverpod/hooks_riverpod.dart";
import "package:hooks_riverpod/misc.dart";
import "package:fast_immutable_collections/fast_immutable_collections.dart";
import "package:nexus/helpers/hooks/pusk_list_controller.dart";
import "package:nexus/models/settings_category.dart";
import "package:nexus/helpers/extensions/better_when.dart";
import "package:nexus/widgets/common/highlight_wrapper.dart";
import "package:pusk_list/pusk_list.dart";

class const SettingsCategoryPage(
  final int index, {
  required final ProviderListenable<
    AsyncValue<IMap<String, IList<SettingsCategory>>>
  >
  sectionsProvider,
  final int? initialHighlight,
  super.key,
}) extends HookConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final highlight = useState<int?>(initialHighlight);
    final listController = usePuskListController();
    final sectionsValue = ref.watch(sectionsProvider);
    final scrolled = useRef(false);

    // Retried until the list has loaded
    useEffect(() {
      if (initialHighlight == null || scrolled.value) return null;
      Timer? timer;
      var disposed = false;

      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (disposed || scrolled.value || !listController.isAttached) return;
        scrolled.value = true;

        listController.animateToIndex(
          initialHighlight!,
          alignment: 0.5,
          duration: Durations.extralong1,
          curve: Curves.easeInOut,
        );
        timer = .new(Durations.extralong4, () {
          highlight.value = null;
        });
      });

      return () {
        disposed = true;
        timer?.cancel();
      };
    }, [sectionsValue.hasValue]);

    return sectionsValue.betterWhen(
      skipLoadingOnReload: true,
      data: (sections) => Scaffold(
        appBar: AppBar(
          title: Text(sections.values.flattenedToList[index].title),
        ),
        floatingActionButton:
            sections.values.flattenedToList[index].floatingActionButton,
        body: SafeArea(
          child: PuskList(
            controller: listController,
            padding: .symmetric(vertical: 12, horizontal: 8),
            itemCount: sections.values.flattenedToList[index].settings.length,
            itemKey: (index) => index,
            estimatedExtent: 72,
            itemBuilder: (_, settingIndex) {
              final setting =
                  sections.values.flattenedToList[index].settings[settingIndex];
              return Padding(
                padding: .only(bottom: 4),
                child: HighlightWrapper(
                  setting.builder(
                    setting.title,
                    setting.description,
                    setting.icon,
                  ),
                  isHighlighted: highlight.value == settingIndex,
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
