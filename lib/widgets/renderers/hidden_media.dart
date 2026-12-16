import "package:flutter_blurhash/flutter_blurhash.dart";
import "package:flutter_hooks/flutter_hooks.dart";
import "package:material_ui/material_ui.dart";

/// Shows a placeholder for media until it is tapped, so it isn't loaded before
/// then. Used for spoilers (MSC4193), and for all media when the user chooses.
class const HiddenMedia(
  final Widget child, {
  required final bool spoiler,
  final String? reason,
  final String? blurHash,
  final int? width,
  final int? height,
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
          fit: .expand,
          children: [
            if (blurHash case final blurHash?) BlurHash(hash: blurHash),
            Center(
              child: Padding(
                padding: .all(12),
                child: Chip(
                  avatar: Icon(spoiler ? Icons.visibility_off : Icons.download),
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
          ],
        ),
      ),
    );

    return ClipRRect(
      borderRadius: .circular(8),
      child: width != null && height != null
          ? AspectRatio(aspectRatio: width! / height!, child: placeholder)
          : SizedBox(
              width: 300,
              height: blurHash == null ? 64 : 200,
              child: placeholder,
            ),
    );
  }
}
