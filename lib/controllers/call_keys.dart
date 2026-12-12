import "package:fast_immutable_collections/fast_immutable_collections.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";
import "package:nexus/controllers/call.dart";
import "package:nexus/models/call_key.dart";

/// The media keys gomuks has sent for the call the user is in.
class CallKeysController extends Notifier<IList<CallKey>> {
  @override
  IList<CallKey> build() {
    ref.watch(CallController.provider);
    return const .empty();
  }

  void add(CallKey key) {
    if (key.roomId == ref.read(CallController.provider)) {
      state = state.add(key);
    }
  }

  static final provider = NotifierProvider<CallKeysController, IList<CallKey>>(
    CallKeysController.new,
  );
}
