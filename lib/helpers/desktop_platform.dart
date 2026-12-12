import "dart:io";

/// Whether Nexus is running on a desktop OS, however big its window is.
bool get isDesktopPlatform =>
    Platform.isLinux || Platform.isMacOS || Platform.isWindows;
