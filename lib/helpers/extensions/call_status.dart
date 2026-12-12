import "package:livekit_client/livekit_client.dart";

extension CallStatus on Room? {
  /// What's happening with the connection to the call, unless it's connected.
  String? get callStatus => switch (this?.connectionState) {
    null || .connecting => "Joining call...",
    .reconnecting => "Reconnecting...",
    .connected || .disconnected => null,
  };
}
