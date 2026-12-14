import "dart:async";
import "dart:isolate";
import "dart:ui";

/// An isolate others in the process can reach by [name], so only one gomuks
/// uses the database.
class const IsolatePort(final String name) {
  /// Nexus's, while it's open.
  static const app = IsolatePort("nexus/app");

  /// A background run's, which Nexus opening takes over from.
  static const background = IsolatePort("nexus/background");

  /// Registers this isolate as [name], returning how to unregister it.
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

  /// Sends [message] to the isolate registered as [name], returning whether it
  /// answered, as registrations can outlive their isolates.
  Future<bool> send([String? message]) async {
    final isolate = IsolateNameServer.lookupPortByName(name);
    if (isolate == null) return false;
    final reply = ReceivePort();
    try {
      isolate.send([message, reply.sendPort]);
      return await reply.first.timeout(
        const .new(seconds: 2),
        onTimeout: () => false,
      ) as bool;
    } finally {
      reply.close();
    }
  }
}
