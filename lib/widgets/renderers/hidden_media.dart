import "package:flutter_blurhash/flutter_blurhash.dart";
import "package:flutter_hooks/flutter_hooks.dart";
import "package:material_ui/material_ui.dart";
import "package:nexus/helpers/extensions/size_to_string.dart";

/// Shows a placeholder for media until it is tapped, so it isn't loaded before
/// then. Used for spoilers (MSC4193), and for all media when the user chooses.
class const HiddenMedia(
  final Widget child, {
  required final bool spoiler,
  final String? reason,
  final String? blurHash,
  final int? width,
  final int? height,
  final int? size,
  super.key,
}) extends HookWidget {
  @override
  Widget build(BuildContext context) {
    final revealed = useState(false);
    if (revealed.value) return child;

    final placeholder = Material(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: InkWell(
        onTap: () => revealed.value = true,
        child: Stack(
          alignment: .center,
          children: [
            if (blurHash case final blurHash?)
              Positioned.fill(
                child: Image(image: BlurHashImage(blurHash), fit: .fill),
              ),
            Center(
              heightFactor: 1,
              child: Padding(
                padding: .all(12),
                child: Chip(
                  avatar: Icon(spoiler ? Icons.visibility_off : Icons.download),
                  avatarBoxConstraints: .tightFor(width: 32),
                  label: Text(
                    switch (reason?.trim()) {
                      final reason? when spoiler && reason.isNotEmpty => reason,
                      _ when spoiler => "Spoiler",
                      _ => "Show media",
                    },
                    maxLines: 3,
                    overflow: .ellipsis,
                    textAlign: .center,
                  ),
                ),
              ),
            ),
            if (size case final size?)
              Positioned(
                top: 6,
                left: 6,
                child: Card(
                  margin: .zero,
                  child: Padding(
                    padding: .symmetric(horizontal: 8, vertical: 4),
                    child: Text(
                      size.sizeAsString,
                      style: Theme.of(context).textTheme.labelSmall,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );

    return ClipRRect(
      borderRadius: .circular(8),
      child: width != null && height != null
          ? AspectRatio(aspectRatio: width! / height!, child: placeholder)
          : ConstrainedBox(
              constraints: .new(maxWidth: 300),
              child: placeholder,
            ),
    );
  }
}
