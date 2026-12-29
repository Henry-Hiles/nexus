{
  pkgs,
  lib,
  boring_webrtc,
}:
{
  packages =
    with pkgs;
    [
      stdenv.cc
      # webcrypto's build hook runs CMake with the Unix Makefiles generator
      gnumake
      go
      git
      ffmpeg-headless
      boring_webrtc.packages.${pkgs.stdenv.hostPlatform.system}.rust

      libGL
      (flutter.override {
        extraPkgConfigPackages = [
          # audioplayers plays audio through GStreamer
          gst_all_1.gstreamer
          gst_all_1.gst-plugins-base
        ];
      })
    ]
    ++ lib.optionals pkgs.stdenv.hostPlatform.isLinux [
      wayland
      (callPackage ./pkg/hook_pkg_config.nix { inherit boring_webrtc; })
    ];

  env = lib.optionalAttrs pkgs.stdenv.hostPlatform.isLinux {
    # For ffigen, in scripts/generate.dart, and bindgen, in boring_webrtc's hook
    LIBCLANG_PATH = lib.makeLibraryPath [ pkgs.libclang ];
    "NIX_LDFLAGS_${pkgs.stdenv.cc.suffixSalt}" = lib.concatMapStringsSep " " (
      pkg: "-L${lib.getLib pkg}/lib"
    ) (boring_webrtc.lib.buildInputs pkgs);
    # nativeapi includes XInput2.h and GTK's Wayland headers, which need these, but xi.pc and gdk-3.0.pc
    # only list them privately, so its hook's pkg-config doesn't return them. Hooks only get NIX_ variables.
    "NIX_CFLAGS_COMPILE_${pkgs.stdenv.cc.suffixSalt}" =
      lib.concatMapStringsSep " " (pkg: "-isystem ${lib.getDev pkg}/include")
        (
          with pkgs;
          [
            libxext
            libxfixes
            wayland
          ]
        );
    # better_player loads libmpv at runtime to play videos
    LD_LIBRARY_PATH = "./build/native_assets/linux:${
      lib.makeLibraryPath (
        [
          pkgs.zlib
          pkgs.mpv-unwrapped
        ]
        ++ (boring_webrtc.lib.runtimeLibraries pkgs)
      )
    }";
    # audioplayers links GStreamer by name only, without its library directory
    LIBRARY_PATH = lib.makeLibraryPath [
      pkgs.gst_all_1.gstreamer
      pkgs.gst_all_1.gst-plugins-base
      pkgs.glib
    ];
    GST_PLUGIN_SYSTEM_PATH_1_0 = lib.makeSearchPathOutput "lib" "lib/gstreamer-1.0" (
      with pkgs.gst_all_1;
      [
        gstreamer
        gst-plugins-base
        gst-plugins-good
        gst-libav
      ]
    );
  };

  # What builds on Apple's platforms take besides Flutter, as nixpkgs' doesn't build for them
  darwin.packages = with pkgs; [
    go
    # webcrypto's build hook
    cmake
    boring_webrtc.packages.${pkgs.stdenv.hostPlatform.system}.rust
  ];

  # The Android SDK and NDK, for the dev shell and the tests on Android
  android =
    let
      ndkVersion = "28.2.13676358";
      sdk = pkgs.androidenv.composeAndroidPackages {
        toolsVersion = "26.1.1";
        platformToolsVersion = "37.0.1";
        buildToolsVersions = [
          "35.0.0"
          "36.0.0"
        ];
        cmakeVersions = [ "3.22.1" ];
        platformVersions = [
          "34"
          "35"
          "36"
          "37.0"
        ];
        abiVersions = [
          "armeabi-v7a"
          "arm64-v8a"
        ];
        includeNDK = true;
        ndkVersions = [ ndkVersion ];
      };
    in
    {
      packages = [ sdk.platform-tools ];
      env = rec {
        ANDROID_HOME = "${sdk.androidsdk}/libexec/android-sdk";
        ANDROID_SDK_ROOT = ANDROID_HOME;
        ANDROID_NDK_HOME = "${ANDROID_HOME}/ndk/${ndkVersion}";
        JAVA_HOME = "${pkgs.jdk21}";

        GRADLE_OPTS = "-Dorg.gradle.project.android.aapt2FromMavenOverride=${ANDROID_HOME}/build-tools/36.0.0/aapt2";
      };
    };
}
