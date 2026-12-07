import "dart:convert";
import "dart:io";
import "dart:isolate";
import "dart:typed_data";

import "package:flutter/widgets.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";
import "package:nexus/controllers/client.dart";
import "package:nexus/models/requests/download_media.dart";

/// The tool an image declares in its metadata that it was AI-generated with, or null if it doesn't.
/// Metadata can easily be stripped, so this only catches AI images that admit it.
class SlopDetectorController(final DownloadMediaRequest request)
    extends AsyncNotifier<String?> {
  @override
  Future<String?> build() async {
    try {
      final file = await ref
          .read(ClientController.provider.notifier)
          .downloadMedia(request);
      final path = file.path;
      return await Isolate.run(() => _detect(File(path).readAsBytesSync()));
    } catch (error, stackTrace) {
      debugPrintStack(label: error.toString(), stackTrace: stackTrace);
      return null;
    }
  }

  static const _aiSourceTypes = [
    "digitalsourcetype/trainedAlgorithmicMedia",
    "digitalsourcetype/compositeWithTrainedAlgorithmicMedia",
  ];

  static String? _detect(Uint8List bytes) {
    final text = latin1.decode(bytes);
    if (!_aiSourceTypes.any(text.contains)) return null;
    return _claimGenerator(text) ?? "an unknown tool";
  }

  static final _claimGeneratorPattern = RegExp(
    r"claim_generator_info.{0,32}?dname(x.|[\x60-\x77])",
    dotAll: true,
  );

  static String? _claimGenerator(String text) {
    final match = _claimGeneratorPattern.firstMatch(text);
    if (match == null) return null;
    final header = match[1]!;
    final length = header.length == 2
        ? header.codeUnitAt(1)
        : header.codeUnitAt(0) - 0x60;
    if (length == 0 || match.end + length > text.length) return null;
    final name = text.substring(match.end, match.end + length);
    return utf8.decode(latin1.encode(name), allowMalformed: true);
  }

  static final provider = AsyncNotifierProvider.family
      .autoDispose<SlopDetectorController, String?, DownloadMediaRequest>(
        SlopDetectorController.new,
      );
}
