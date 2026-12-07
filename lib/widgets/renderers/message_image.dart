import "package:material_ui/material_ui.dart";
import "package:flutter_blurhash/flutter_blurhash.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";
import "package:nexus/controllers/slop_detector.dart";
import "package:nexus/helpers/mxc_image.dart";
import "package:nexus/models/info/image.dart" as i;
import "package:nexus/models/requests/download_media.dart";
import "package:nexus/widgets/common/expandable_image.dart";
import "package:nexus/widgets/common/loading.dart";

final class const MessageImage(
  final Uri url, {
  final i.ImageInfo? info,
  required final bool encrypted,
  final String? filename,
  super.key,
}) extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final request = DownloadMediaRequest(mxc: url, encrypted: encrypted);
    return ExpandableImage(
      request,
      downloadFilename: filename,
      size: info?.size,
      child: ClipRRect(
        borderRadius: .all(.circular(8)),
        child: Stack(
          children: [
            AspectRatio(
              aspectRatio: (info?.width ?? 1) / (info?.height ?? 1),
              child: Image(
                image: MxcImage(ref, request),
                width: info?.width?.toDouble(),
                fit: .fitWidth,
                loadingBuilder: (_, child, loadingProgress) =>
                    loadingProgress == null
                    ? child
                    : switch (info?.blurHash) {
                        final blurHash? =>
                          info?.width == null || info?.height == null
                              ? SizedBox(
                                  width: 200,
                                  height: 200,
                                  child: BlurHash(hash: blurHash),
                                )
                              : SizedBox(
                                  width: info!.width!.toDouble(),
                                  child: BlurHash(hash: blurHash),
                                ),
                        _ => Loading(),
                      },
                errorBuilder: (context, error, stackTrace) => Center(
                  child: Text(
                    "Image Failed to Load",
                    style: .new(color: Theme.of(context).colorScheme.error),
                  ),
                ),
              ),
            ),
            if (ref.watch(SlopDetectorController.provider(request)).value
                case final generator?)
              Positioned(top: 6, right: 6, child: SlopBadge(generator)),
          ],
        ),
      ),
    );
  }
}

final class const SlopBadge(final String generator, {super.key})
    extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Tooltip(
      message: "AI generated with $generator",
      child: Container(
        padding: .symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(
          color: colorScheme.errorContainer,
          borderRadius: .all(.circular(6)),
        ),
        child: Row(
          mainAxisSize: .min,
          spacing: 4,
          children: [
            Icon(Icons.warning, size: 14, color: colorScheme.onErrorContainer),
            Text(
              "AI",
              style: Theme.of(context).textTheme.labelSmall
                  ?.copyWith(color: colorScheme.onErrorContainer),
            ),
          ],
        ),
      ),
    );
  }
}
