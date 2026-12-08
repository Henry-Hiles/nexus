import "package:flutter_hooks/flutter_hooks.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";
import "package:m3e_buttons/m3e_buttons.dart";
import "package:material_ui/material_ui.dart";
import "package:nexus/controllers/slop_detector.dart";
import "package:nexus/helpers/extensions/save_attachment.dart";
import "package:nexus/helpers/extensions/size_to_string.dart";
import "package:nexus/helpers/mxc_image.dart";
import "package:nexus/models/requests/download_media.dart";
import "package:nexus/widgets/common/error_dialog.dart";
import "package:nexus/widgets/common/slop_badge.dart";

extension ShowImageViewer on BuildContext {
  /// Shows the image from [request] fullscreen, zoomable. Tapping the image toggles the controls.
  ///
  /// The download button suggests [downloadFilename], falling back to the media ID.
  void showImageViewer(
    WidgetRef ref,
    DownloadMediaRequest request, {
    String? downloadFilename,
    int? size,
  }) => showDialog(
    context: this,
    builder: (context) => HookBuilder(
      builder: (context) {
        final controlsShown = useState(true);

        return SafeArea(
          child: Stack(
            children: [
              Positioned.fill(
                child: GestureDetector(
                  onTap: () => controlsShown.value = !controlsShown.value,
                  child: InteractiveViewer(
                    maxScale: 10,
                    child: Image(
                      errorBuilder: (_, error, stackTrace) => ErrorDialog(
                        "Loading failed for ${request.mxc}\nError: $error",
                        stackTrace,
                      ),
                      image: MxcImage(ref, request),
                    ),
                  ),
                ),
              ),
              Positioned.fill(
                child: IgnorePointer(
                  ignoring: !controlsShown.value,
                  child: AnimatedOpacity(
                    opacity: controlsShown.value ? 1 : 0,
                    duration: Durations.short4,
                    child: Stack(
                      children: [
                        Align(
                          alignment: .topLeft,
                          child: Padding(
                            padding: .all(32),
                            child: Column(
                              mainAxisSize: .min,
                              crossAxisAlignment: .start,
                              spacing: 8,
                              children: [
                                if (size != null)
                                  Card(
                                    margin: .zero,
                                    child: Padding(
                                      padding: .symmetric(
                                        horizontal: 12,
                                        vertical: 8,
                                      ),
                                      child: Text(size.sizeAsString),
                                    ),
                                  ),
                                Consumer(
                                  builder: (_, ref, _) => switch (ref
                                      .watch(
                                        SlopDetectorController.provider(
                                          request,
                                        ),
                                      )
                                      .value) {
                                    final generator? => SlopBadge(
                                      generator,
                                      expanded: true,
                                    ),
                                    null => SizedBox.shrink(),
                                  },
                                ),
                              ],
                            ),
                          ),
                        ),
                        Align(
                          alignment: .topRight,
                          child: Padding(
                            padding: .all(32),
                            child: Row(
                              mainAxisSize: .min,
                              spacing: 8,
                              children: [
                                M3EButton(
                                  onPressed: () => context.saveAttachment(
                                    ref,
                                    request.mxc,
                                    encrypted: request.encrypted,
                                    filename: downloadFilename,
                                  ),
                                  child: Icon(Icons.download),
                                ),
                                M3EButton(
                                  onPressed: Navigator.of(context).pop,
                                  child: Icon(Icons.close),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    ),
  );
}
