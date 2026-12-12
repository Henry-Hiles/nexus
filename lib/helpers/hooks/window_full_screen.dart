import "package:flutter_hooks/flutter_hooks.dart";
import "package:nexus/helpers/desktop_platform.dart";
import "package:window_manager/window_manager.dart";

/// Makes the app's window fullscreen on desktop while the widget using this
/// is shown.
void useWindowFullScreen() => useEffect(() {
  if (!isDesktopPlatform) return null;
  final window = WindowManager.instance.getCurrent();
  if (window == null || window.isFullScreen) return null;

  window.isFullScreen = true;
  return () => window.isFullScreen = false;
}, []);
