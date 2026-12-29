import "dart:async";
import "dart:convert";
import "dart:io";
import "dart:isolate";
import "dart:ui" as ui;

import "package:avif_native/avif_native.dart";
import "package:flutter/foundation.dart";
import "package:flutter/widgets.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";
import "package:flutter_svg/flutter_svg.dart";
import "package:nexus/controllers/client.dart";
import "package:nexus/models/requests/download_media.dart";

class MxcImage(final WidgetRef ref, final DownloadMediaRequest request)
    extends ImageProvider<MxcImage> {
  @override
  // Synchronous, so cached images show in the first frame rather than a frame
  // later, which made emote spam relayout and flicker as it scrolled in
  Future<MxcImage> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(MxcImage key, ImageDecoderCallback decode) =>
      MultiFrameImageStreamCompleter(codec: _loadAsync(decode), scale: 1.0);

  Future<ui.Codec> _loadAsync(ImageDecoderCallback decode) async {
    try {
      final file = await ref
          .read(ClientController.provider.notifier)
          .downloadMedia(request);
      final bytes = await File(file.path).readAsBytes();

      // Flutter can't decode AVIF on Linux/Windows (or older Android/iOS), so we do it ourselves
      if (String.fromCharCodes(bytes.skip(4).take(8))
          case "ftypavif" || "ftypavis") {
        return AvifCodec(await _decodeAvifInIsolate(bytes));
      }

      // flutter_svg only parses the SVG into drawing commands, so scripts and external resources are never loaded
      // The document itself must start as XML: raster formats can embed SVGs in metadata (e.g. C2PA manifests in JPEGs)
      final head = utf8
          .decode(bytes.take(1024).toList(), allowMalformed: true)
          .replaceFirst("\uFEFF", "")
          .trimLeft();
      if (head.startsWith("<") && head.contains("<svg")) {
        return SingleImageCodec(await _rasterizeSvg(bytes));
      }

      return await decode(await .fromUint8List(bytes));
    } catch (_) {
      scheduleMicrotask(() => PaintingBinding.instance.imageCache.evict(this));
      rethrow;
    }
  }

  static Future<AvifImageData> _decodeAvifInIsolate(Uint8List bytes) =>
      Isolate.run(() => decodeAvif(bytes));

  /// Renders the SVG in [bytes] so its longest side is [svgSize] pixels, so it stays sharp when zoomed in.
  static Future<ui.Image> _rasterizeSvg(Uint8List bytes) async {
    final info = await vg.loadPicture(SvgBytesLoader(bytes), null);
    final size = info.size.isEmpty ? const Size.square(svgSize) : info.size;
    final scale = svgSize / size.longestSide;

    final recorder = ui.PictureRecorder();
    Canvas(recorder)
      ..scale(scale)
      ..drawPicture(info.picture);
    info.picture.dispose();

    final picture = recorder.endRecording();
    try {
      return await picture.toImage(
        (size.width * scale).ceil(),
        (size.height * scale).ceil(),
      );
    } finally {
      picture.dispose();
    }
  }

  static const svgSize = 2048.0;

  @override
  bool operator ==(Object other) =>
      other is MxcImage && other.request == request;

  @override
  int get hashCode => request.hashCode;
}

class AvifCodec(final AvifImageData data) implements ui.Codec {
  var _frameIndex = 0;

  @override
  int get frameCount => data.frames.length;

  // libavif uses -2 for unknown, which we treat as infinite like browsers do
  @override
  int get repetitionCount =>
      data.repetitionCount < 0 ? -1 : data.repetitionCount;

  @override
  Future<ui.FrameInfo> getNextFrame() {
    final frame = data.frames[_frameIndex++ % frameCount];
    final completer = Completer<ui.FrameInfo>();
    ui.decodeImageFromPixels(
      frame.rgba,
      frame.width,
      frame.height,
      .rgba8888,
      (image) => completer.complete(SimpleFrameInfo(frame.duration, image)),
    );
    return completer.future;
  }

  @override
  void dispose() {}
}

class SimpleFrameInfo(
  @override final Duration duration,
  @override final ui.Image image,
) implements ui.FrameInfo;

class SingleImageCodec(final ui.Image image) implements ui.Codec {
  @override
  int get frameCount => 1;

  @override
  int get repetitionCount => 0;

  @override
  Future<ui.FrameInfo> getNextFrame() =>
      .value(SimpleFrameInfo(.zero, image.clone()));

  @override
  void dispose() => image.dispose();
}
