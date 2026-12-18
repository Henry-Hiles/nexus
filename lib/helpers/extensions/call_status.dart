import "package:boring_livekit/boring_livekit.dart";

extension CallStatus on Room? {
  /// What's happening with the connection to the call, unless it's connected.
  String? get callStatus => switch (this?.connectionState) {
    null => "Joining call...",
    .reconnecting => "Reconnecting...",
    .connected || .disconnected => null,
  };
}
