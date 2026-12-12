import "dart:async";
import "dart:isolate";
import "dart:ui";

/// An isolate that others in the same process can reach by [name]. On Android,
/// the app and background runs, like for pushes or notification buttons, hand
/// work over with these, as only one gomuks may use the database.
class const IsolatePort(final String name) {
  /// The app's, while Nexus is open, which background runs hand work to.
  static const app = IsolatePort("nexus/app");

  /// A background run's, which Nexus opening takes over from.
  static const background = IsolatePort("nexus/background");

  /// Registers this isolate as [name], whose messages [handle] handles.
  /// Returns a function that unregisters it.
  VoidCallback register(void Function(String? message) handle) {
    final port = ReceivePort()
      ..listen((request) {
        if (request case [final String? message, final SendPort reply]) {
          handle(message);
          reply.send(true);
        }
      });
    IsolateNameServer.removePortNameMapping(name);
    IsolateNameServer.registerPortWithName(port.sendPort, name);
    return () {
      IsolateNameServer.removePortNameMapping(name);
      port.close();
    };
  }

  /// Sends [message] to the isolate registered as [name], and returns whether
  /// it answered. A registration can outlive its isolate, as closing the app
  /// doesn't unregister it, hence the answer.
  Future<bool> send([String? message]) async {
    final isolate = IsolateNameServer.lookupPortByName(name);
    if (isolate == null) return false;
    final reply = ReceivePort();
    try {
      isolate.send([message, reply.sendPort]);
      return await reply.first.timeout(
        const Duration(seconds: 2),
        onTimeout: () => false,
      ) as bool;
    } finally {
      reply.close();
    }
  }
}
