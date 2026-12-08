import "dart:io";

import "package:file_selector/file_selector.dart";
import "package:flutter_file_dialog/flutter_file_dialog.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";
import "package:mime/mime.dart";
import "package:nexus/controllers/image_picker.dart";
import "package:nexus/controllers/portal.dart";
import "package:xdg_desktop_portal/xdg_desktop_portal.dart";

class FileDialogHelper(final Ref ref) {
  Future<bool> saveFile(File file, String filename) async {
    final mimeType = lookupMimeType(
      file.path,
      headerBytes: await file
          .openRead(0, defaultMagicNumbersMaxLength)
          .expand((bytes) => bytes)
          .toList(),
    );

    // Only add an extension if the filename doesn't already have a known one
    final filenameWithExtension =
        mimeType == null || lookupMimeType(filename) != null
        ? filename
        : "$filename.${extensionFromMime(mimeType)}";

    if (Platform.isAndroid || Platform.isIOS) {
      return await FlutterFileDialog.saveFile(
            params: .new(
              sourceFilePath: file.path,
              fileName: filenameWithExtension,
            ),
          ) !=
          null;
    }

    final destination = Platform.isLinux
        ? await getLinuxSaveLocation(filenameWithExtension)
        : (await getSaveLocation(suggestedName: filenameWithExtension))?.path;
    if (destination == null) return false;

    await file.copy(destination);
    return true;
  }

  Future<String?> getLinuxSaveLocation(String filename) async {
    final portal = await ref.read(PortalController.provider.future);

    try {
      final result = await portal.fileChooser
          .saveFile(title: "Save file", currentName: filename)
          .first;

      return switch (result.uris.firstOrNull) {
        final uri? => Uri.parse(uri).toFilePath(),
        null => null,
      };
    } on XdgPortalRequestCancelledException catch (_) {
      return null;
    }
  }

  /// Lets the user pick a file, or only images if [images] is true. Returns
  /// null if the user cancelled.
  Future<XFile?> pickFile({bool images = false}) async {
    // FlutterFileDialog is better but only supports Android/iOS
    if ((Platform.isAndroid || Platform.isIOS) && !images) {
      return switch (await FlutterFileDialog.pickFile()) {
        final path? => .new(path),
        null => null,
      };
    }

    if (!Platform.isLinux) {
      return images
          ? ref.read(ImagePickerController.provider).pickImage(source: .gallery)
          : openFile();
    }

    return (await pickLinuxFiles(images: images)).firstOrNull;
  }

  Future<List<XFile>> pickImages() => Platform.isLinux
      ? pickLinuxFiles(images: true, multiple: true)
      : ref.read(ImagePickerController.provider).pickMultiImage();

  Future<List<XFile>> pickLinuxFiles({
    bool images = false,
    bool multiple = false,
  }) async {
    final portal = await ref.read(PortalController.provider.future);

    try {
      final result = await portal.fileChooser
          .openFile(
            title: multiple
                ? images
                      ? "Pick images"
                      : "Pick files"
                : images
                ? "Pick image"
                : "Pick file",
            multiple: multiple,
            filters: [
              if (images)
                .new("Images", [XdgFileChooserMimeTypePattern("image/*")]),
            ],
          )
          .first;

      return [for (final uri in result.uris) .new(Uri.parse(uri).toFilePath())];
    } on XdgPortalRequestCancelledException catch (_) {
      return [];
    }
  }

  static final provider = Provider<FileDialogHelper>(FileDialogHelper.new);
}
