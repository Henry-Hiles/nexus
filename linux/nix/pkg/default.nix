{
  lib,
  callPackage,
  mpv-unwrapped,
  gst_all_1,
  ffmpeg-headless,
  libxext,
  libxfixes,
  libpulseaudio,
  alsa-lib,
  pipewire,
  libclang,
  flutter347,
  stdenv,
  runCommand,
  yq,
  src,
  commit ? "dev",
}:

let
  pubspec = lib.importJSON (
    runCommand "pubspec.json" { nativeBuildInputs = [ yq ]; } ''
      yq . ${src}/pubspec.yaml > $out
    ''
  );
in
flutter347.buildFlutterApplication {
  pname = "nexus";
  version = lib.head (lib.splitString "+" pubspec.version);
  inherit src;

  preBuild = ''
    export PATH=${callPackage ./hook_pkg_config.nix { }}/bin:$PATH
    cp ${callPackage ./gomuks.nix { inherit src; }}/lib/* .
    packageRunCustom nexus generate source/scripts test
    packageRun build_runner build
  '';

  flutterBuildFlags = [
    "--dart-define=GIT_COMMIT=${commit}"
  ];

  buildInputs = [
    # audioplayers plays audio through GStreamer, and wrapGAppsHook adds
    # these plugins to the wrapper's GST_PLUGIN_SYSTEM_PATH_1_0
    gst_all_1.gstreamer
    gst_all_1.gst-plugins-base
    gst_all_1.gst-plugins-good
    gst_all_1.gst-libav
    # nativeapi includes XInput2.h, which needs these, but xi.pc only lists them privately
    libxext
    libxfixes
  ];

  env.LIBCLANG_PATH = lib.makeLibraryPath [ libclang ];

  autoPubspecLock = src + "/pubspec.lock";

  customSourceBuilders = {
    avif_native = callPackage ./avif_native.nix { };
    livekit_ffi = callPackage ./livekit_ffi.nix { };
    flutter_webrtc = callPackage ./flutter_webrtc.nix { };
  };

  gitHashes = {
    linkify = "sha256-TpMD6+0zyY6i9l+6d8ErnVufmepCv362rCtnbOht/z4=";
    location = "sha256-RL+l46pBhv75xP7ASJuazyYoi9vI35TSYAV11mkjAwY=";
    fab_m3e = "sha256-5V9m6yY0jimx2gh7lQHYg4HDKQ4Wrl0ATmBhw5DkQMI=";
    flutter_webrtc = "sha256-rjfkV7OlYhz7UXH/7WVzus7W24hQRWXYGp6OO7zTopY=";
    fluttertagger = "sha256-AYsV0qjFgnlQxGiRBYJ2xrfHNnKKh5OhvzPT7bdm5Yw=";
    livekit_client = "sha256-SXJWQ0uv8tbPEJCanFtYs6/D5x8T7u47JcS9dyzRGMU=";
    m3e_design = "sha256-5V9m6yY0jimx2gh7lQHYg4HDKQ4Wrl0ATmBhw5DkQMI=";
    navigation_rail_m3e = "sha256-5V9m6yY0jimx2gh7lQHYg4HDKQ4Wrl0ATmBhw5DkQMI=";
    unifiedpush_android = "sha256-egh6GGhV8awEKRhtWvvT5zrtcbyZ11kr6Xb4s9MuO/w=";
    unifiedpush_linux = "sha256-KQKyBPL2ORK9O89C4K3RHGve/lvFaU1vIjSDnj6+bj4=";
    unifiedpush_platform_interface = "sha256-KQKyBPL2ORK9O89C4K3RHGve/lvFaU1vIjSDnj6+bj4=";
    xdg_desktop_portal = "sha256-8GgiXHGv+wy6hJgj/rZxbymMitNVmdDLAnedZm9STSc=";
  };

  postInstall = ''
    install -D assets/bundled/icon.svg $out/share/icons/hicolor/scalable/apps/nexus.svg
    install -Dm755 linux/*.desktop -t $out/share/applications
    install -Dm644 linux/*.metainfo.xml -t $out/share/metainfo
    install -Dm644 linux/*.service -t $out/share/dbus-1/services
    # better_player loads libmpv at runtime to play videos
    # gomuks uses ffmpeg and ffprobe for video thumbnails and metadata
    wrapProgram $out/bin/nexus \
      --suffix LD_LIBRARY_PATH : $out/app/nexus/lib \
      --prefix LD_LIBRARY_PATH : ${
        lib.makeLibraryPath [
          mpv-unwrapped
          # libwebrtc loads one of these for call audio, aborting without either
          libpulseaudio
          alsa-lib
          # and this for screen sharing on Wayland
          pipewire
        ]
      } \
      --prefix PATH : ${lib.makeBinPath [ ffmpeg-headless ]}
  '';

  meta = {
    description = "A simple and user-friendly Matrix client";
    license = lib.licenses.gpl3Only;
    mainProgram = "nexus";
    platforms = lib.platforms.unix;

    # https://github.com/NixOS/nixpkgs/blob/c59305bab2065cfecc4944690d9eedbb56f3a9fa/pkgs/development/compilers/flutter/build-support/build-flutter-application.nix#L15
    broken = stdenv.hostPlatform.isDarwin;

    maintainers = with lib.maintainers; [ quadradical ];
  };
}
