import "package:flutter_riverpod/flutter_riverpod.dart";
import "package:nexus/controllers/client.dart";

/// Whether the homeserver can host calls. Without it, the user can still join
/// calls hosted on other members' homeservers.
class CallsSupportedController extends AsyncNotifier<bool> {
  @override
  Future<bool> build() => ref
      .watch(ClientController.provider.notifier)
      .supportsCalls()
      // Homeservers without MatrixRTC support
      .catchError((Object _) => false);

  static final provider = AsyncNotifierProvider<CallsSupportedController, bool>(
    CallsSupportedController.new,
  );
}
