import "package:boring_webrtc/boring_webrtc.dart";

extension CallStatus on Room? {
  /// What's happening with the connection to the call, unless it's connected.
  String? get callStatus => switch (this?.connectionState) {
    null => "Joining call...",
    .reconnecting => "Reconnecting...",
    .connected || .disconnected => null,
  };
}
