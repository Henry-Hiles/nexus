import "dart:io";

import "package:flutter_riverpod/flutter_riverpod.dart";
import "package:nexus/controllers/portal.dart";
import "package:xdg_desktop_portal/xdg_desktop_portal.dart";

/// Whether the desktop shows and rings call notifications itself, through the
/// notification portal's `call.incoming` category (since version 2).
class PortalCallsSupportedController extends AsyncNotifier<bool> {
  @override
  Future<bool> build() async {
    if (!Platform.isLinux) return false;
    final notification = (await ref.watch(PortalController.provider.future))
        .notification;
    try {
      return await notification.getVersion() >= 2 &&
          (await notification.getSupportedOptions()).categories.contains(
            XdgNotificationCategory.callIncoming,
          );
    } catch (_) {
      // Portals without notifications, or before version 2
      return false;
    }
  }

  static final provider =
      AsyncNotifierProvider<PortalCallsSupportedController, bool>(
        PortalCallsSupportedController.new,
      );
}
