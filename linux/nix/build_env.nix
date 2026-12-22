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
    ++ lib.optionals pkgs.stdenv.isLinux [
      wayland
      (callPackage ./pkg/hook_pkg_config.nix {
        extraPackages = boring_webrtc.lib.pkgConfigPackages pkgs;
      })
    ];

  env = lib.optionalAttrs pkgs.stdenv.isLinux {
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
    LIBRARY_PATH = lib.makeLibraryPath ([
      pkgs.gst_all_1.gstreamer
      pkgs.gst_all_1.gst-plugins-base
      pkgs.glib
    ]);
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
}
