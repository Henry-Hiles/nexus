import "dart:async";

import "package:fast_immutable_collections/fast_immutable_collections.dart";
import "package:flutter/foundation.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";
import "package:flutter_webrtc/flutter_webrtc.dart";

/// The screens and windows that can be shared, kept up to date while watched.
class ScreenSourcesController
    extends AsyncNotifier<IList<DesktopCapturerSource>> {
  static const types = <SourceType>[.Screen, .Window];

  @override
  Future<IList<DesktopCapturerSource>> build() async {
    final subscriptions = [
      desktopCapturer.onAdded.stream.listen((source) {
        if (state.value case final sources?) {
          state = AsyncData(sources.add(source));
        }
      }),
      desktopCapturer.onRemoved.stream.listen((source) {
        if (state.value case final sources?) {
          state = AsyncData(sources.remove(source));
        }
      }),
      // Sources change their names and thumbnails in place
      desktopCapturer.onNameChanged.stream.listen((_) => ref.notifyListeners()),
      desktopCapturer.onThumbnailChanged.stream.listen(
        (_) => ref.notifyListeners(),
      ),
    ];
    // Changes are only reported when sources are updated
    final timer = Timer.periodic(
      const .new(seconds: 3),
      (_) => desktopCapturer.updateSources(types: types).catchError((
        Object error,
      ) {
        debugPrint("Failed to update screen sources: $error");
        return false;
      }),
    );
    ref.onDispose(() {
      timer.cancel();
      for (final subscription in subscriptions) {
        subscription.cancel();
      }
    });

    return .new(await desktopCapturer.getSources(types: types));
  }

  static final provider =
      AsyncNotifierProvider.autoDispose<
        ScreenSourcesController,
        IList<DesktopCapturerSource>
      >(ScreenSourcesController.new);
}
