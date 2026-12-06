import "package:flutter_hooks/flutter_hooks.dart";
import "package:pusk_list/pusk_list.dart";

PuskListController usePuskListController() {
  final controller = useMemoized(PuskListController.new);
  useEffect(() => controller.dispose, [controller]);
  return controller;
}
