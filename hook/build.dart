import "dart:io";

import "package:collection/collection.dart";
import "package:hooks/hooks.dart";
import "package:code_assets/code_assets.dart";
import "package:nexus/helpers/extensions/get_xcode_sdk.dart";
import "package:path/path.dart";

Future<void> main(List<String> args) => build(args, (input, output) async {
  if (!input.config.buildCodeAssets) return;
  final codeConfig = input.config.code;
  final targetOS = codeConfig.targetOS;
  final targetArch = codeConfig.targetArchitecture;

  String libFileName;
  Map<String, String> extraEnv = {};
  IOSSdk? iosSdk;
  String? iosSdkPath;
  String? iosTargetTriple;
  switch (targetOS) {
    case OS.linux:
      libFileName = "libgomuks.so";
      break;
    case OS.iOS:
      // Go only supports buildmode=c-archive for ios, not c-shared, so the
      // archive built below gets linked into a dylib via a separate clang
      // invocation before being registered as a normal asset like macOS.
      libFileName = "libgomuks.dylib";
      final iosConfig = codeConfig.iOS;
      iosSdk = iosConfig.targetSdk;
      final minVersion = iosConfig.deploymentVersion.major;
      iosSdkPath = await getXCodeTool(sdkType: iosSdk.type);

      final archTriple = switch (targetArch) {
        Architecture.arm64 => "arm64",
        Architecture.x64 => "x86_64",
        _ => throw UnsupportedError(
          "Unsupported iOS architecture: $targetArch",
        ),
      };

      iosTargetTriple = iosSdk == IOSSdk.iPhoneSimulator
          ? "$archTriple-apple-ios$minVersion.0-simulator"
          : "$archTriple-apple-ios$minVersion.0";
      extraEnv = {
        "GOOS": "ios",
        "CC": await getXCodeTool(sdkType: iosSdk.type, findTool: "clang"),
        "CGO_CFLAGS": "-isysroot $iosSdkPath -target $iosTargetTriple",
        "CGO_LDFLAGS": "-isysroot $iosSdkPath -target $iosTargetTriple",
      };
      break;
    case OS.macOS:
      libFileName = "libgomuks.dylib";
      extraEnv = {
        "SDKROOT": await getXCodeTool(),
        "MACOSX_DEPLOYMENT_TARGET": codeConfig.macOS.deploymentVersion.major
            .toString(),
      };
      break;
    case OS.windows:
      libFileName = "libgomuks.dll";
      break;
    case OS.android:
      libFileName = "libgomuks.so";

      final targetNdkApi = codeConfig.android.targetNdkApi;

      // Treats empty variables as unset, since e.g. F-Droid sets ANDROID_NDK_HOME to "" without an NDK
      String? env(String name) => switch (Platform.environment[name]) {
        "" => null,
        final value => value,
      };

      Future<String?> findNdkFromSdk() async {
        final androidHome = env("ANDROID_HOME") ?? env("ANDROID_SDK_ROOT");
        if (androidHome == null) return null;

        final ndkDir = Directory(join(androidHome, "ndk"));
        if (!await ndkDir.exists()) return null;

        final versions = await ndkDir.list().toList();
        return versions.sortedBy((file) => file.path).lastOrNull?.path;
      }

      final ndkHome =
          env("ANDROID_NDK_HOME") ??
          env("ANDROID_NDK_ROOT") ??
          env("NDK_HOME") ??
          await findNdkFromSdk();

      if (ndkHome == null) {
        throw Exception(
          "Could not find Android NDK. Set ANDROID_NDK_HOME or install via sdkmanager.",
        );
      }

      // TODO: Someone please give me a way to detect host architecture so I can change this
      final hostTag =
          env("ANDROID_HOST_TAG") ?? "${Platform.operatingSystem}-x86_64";
      final ccTriple = switch (targetArch) {
        Architecture.arm64 => "aarch64-linux-android",
        Architecture.arm => "armv7a-linux-androideabi",
        Architecture.x64 => "x86_64-linux-android",
        Architecture.ia32 => "i686-linux-android",
        _ => throw UnsupportedError(
          "Unsupported Android architecture: $targetArch",
        ),
      };
      final cc =
          "$ndkHome/toolchains/llvm/prebuilt/$hostTag/bin/$ccTriple$targetNdkApi-clang";

      extraEnv = {"GOOS": "android", "CC": cc};
      break;
    default:
      throw UnsupportedError("Unsupported OS: $targetOS");
  }

  var libFile = input.packageRoot.resolve(libFileName);
  final gomuksBuildDir = input.packageRoot.resolve("gomuks/");
  final ffiDir = gomuksBuildDir.resolve("pkg/ffi/").toFilePath();
  final tags = [
    "sqlite_fts5",
    // goheif/dav1d is not supported on Android or iOS, would need to be fixed upstream
    "noheic",
  ].join(",");
  final goEnvironment = {
    "CGO_ENABLED": "1",
    "GOARCH": switch (targetArch) {
      Architecture.arm64 => "arm64",
      Architecture.arm => "arm",
      Architecture.x64 => "amd64",
      Architecture.ia32 => "386",
      _ => throw UnsupportedError("Unsupported architecture: $targetArch"),
    },
    ...extraEnv,
  };

  final prebuilt = await File.fromUri(libFile).exists();
  if (!prebuilt) {
    final buildDir = input.packageRoot.resolve("build/");
    libFile = buildDir.resolve("${targetArch.name}/$libFileName");

    final archiveFile = targetOS == OS.iOS
        ? buildDir.resolve("${targetArch.name}/libgomuks.a")
        : libFile;
    print(
      "Building Gomuks shared library $libFileName (${targetOS.name}/${targetArch.name}) to ${archiveFile.toFilePath()}...",
    );
    final result = await Process.run(
      "go",
      [
        "build",
        "-trimpath",
        "-ldflags=-s -w",
        "-tags",
        tags,
        "-o",
        archiveFile.toFilePath(),
        "-buildmode=${targetOS == OS.iOS ? "c-archive" : "c-shared"}",
      ],
      workingDirectory: ffiDir,
      environment: goEnvironment,
    );

    if (result.exitCode != 0) {
      throw Exception(
        "Failed to build Gomuks shared library\n${result.stderr}",
      );
    }

    if (targetOS == OS.iOS) {
      print("Linking $archiveFile into $libFile...");
      final linkResult = await Process.run("xcrun", [
        "--sdk",
        iosSdk!.type,
        "clang",
        "-dynamiclib",
        "-isysroot",
        iosSdkPath!,
        "-target",
        iosTargetTriple!,
        "-install_name",
        "@rpath/libgomuks.dylib",
        "-framework",
        "Security",
        "-framework",
        "CoreFoundation",
        "-framework",
        "SystemConfiguration",
        "-force_load",
        archiveFile.toFilePath(),
        "-o",
        libFile.toFilePath(),
      ]);
      if (linkResult.exitCode != 0) {
        throw Exception("Failed to link Gomuks dylib\n${linkResult.stderr}");
      }
    }
  }

  // Hooks only rerun when a dependency's contents change, and only see a
  // directory's listing, so this depends on each file gomuks is built from,
  // including workspace modules like a local mautrix-go. Not on the library
  // it builds, as Flutter rejects builds whose inputs change while they run.
  final List<Uri> dependencies;
  if (prebuilt) {
    dependencies = [libFile];
  } else {
    final sources = await Process.run(
      "go",
      [
        "list",
        "-deps",
        "-tags",
        tags,
        "-f",
        "{{if .Module}}{{if .Module.Main}}"
            "{{range .GoFiles}}{{\$.Dir}}/{{.}}\n{{end}}"
            "{{range .CgoFiles}}{{\$.Dir}}/{{.}}\n{{end}}"
            "{{range .CFiles}}{{\$.Dir}}/{{.}}\n{{end}}"
            "{{range .HFiles}}{{\$.Dir}}/{{.}}\n{{end}}"
            "{{range .EmbedFiles}}{{\$.Dir}}/{{.}}\n{{end}}"
            "{{end}}{{end}}",
        ".",
      ],
      workingDirectory: ffiDir,
      environment: goEnvironment,
    );
    if (sources.exitCode != 0) {
      throw Exception("Failed to list Gomuks sources\n${sources.stderr}");
    }
    dependencies = [
      ...(sources.stdout as String)
          .split("\n")
          .where((path) => path.isNotEmpty)
          .map(Uri.file),
      for (final file in ["go.mod", "go.sum", "go.work"])
        if (File.fromUri(gomuksBuildDir.resolve(file)).existsSync())
          gomuksBuildDir.resolve(file),
    ];
  }

  final generatedFile = "src/third_party/gomuks.g.dart";
  print("Adding $libFileName as asset...");
  output
    ..assets.code.add(
      CodeAsset(
        package: "nexus",
        name: generatedFile,
        linkMode: DynamicLoadingBundled(),
        file: libFile,
      ),
    )
    ..dependencies.addAll(dependencies);
  print("Done!");
});
