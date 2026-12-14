import "package:flutter_riverpod/flutter_riverpod.dart";
import "package:nexus/models/call_target.dart";

/// The call whose notification switched to this account, to handle once it has.
class CallRequestController extends Notifier<CallTarget?> {
  @override
  CallTarget? build() => null;

  static final provider = NotifierProvider<CallRequestController, CallTarget?>(
    CallRequestController.new,
  );
}
