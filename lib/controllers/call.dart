import "package:flutter_riverpod/flutter_riverpod.dart";

/// The room of the call the user is in, if any.
class CallController extends Notifier<String?> {
  @override
  String? build() => null;

  void set(String? roomId) => state = roomId;

  static final provider = NotifierProvider<CallController, String?>(
    CallController.new,
  );
}
