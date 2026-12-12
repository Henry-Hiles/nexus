# flutter_webrtc's libwebrtc, from the libwebrtc-wrapper fork with its Wayland
# screen sharing fixes, system picker and maximum capture size, until a
# webrtc-build release has them. Built against LiveKit's static WebRTC, from
# the same webrtc-sdk commit as webrtc-build's m150.7871.10, which takes
# seconds where building WebRTC takes hours.
{
  lib,
  llvmPackages_23,
  fetchFromGitHub,
  fetchurl,
  fetchzip,
  pkg-config,
  glib,
  libx11,
  libxcomposite,
  libxdamage,
  libxext,
  libxfixes,
  libxrandr,
  libgbm,
  libdrm,
  libjpeg_turbo,
}:
let
  inherit (llvmPackages_23) stdenv;
  libraries = [
    glib
    libx11
    libxcomposite
    libxdamage
    libxext
    libxfixes
    libxrandr
    libgbm
    libdrm
    libjpeg_turbo
  ];
  webrtcCommit = "a6e44487fb2a1bf9d6e741fe25cb21d21d478215";
  arch =
    {
      x86_64-linux = "x64";
      aarch64-linux = "arm64";
    }
    .${stdenv.hostPlatform.system};

  webrtc = fetchzip {
    url = "https://github.com/livekit/rust-sdks/releases/download/webrtc-${
      builtins.substring 0 7 webrtcCommit
    }/webrtc-linux-${arch}-release.zip";
    hash =
      {
        x64 = "sha256-m5DbSko+tD/IO2MY7hRPbuU5yxWodWqW06Z8F8Kuz+0=";
        arm64 = "sha256-tXzY+sKkpn30Va2KhuxsuBdX4N9czjKXI9rvRKR8qaE=";
      }
      .${arch};
  };

  # What LiveKit's WebRTC leaves out, but the wrapper uses
  webrtcSources =
    lib.mapAttrsToList
      (
        path: hash:
        fetchurl {
          url = "https://raw.githubusercontent.com/webrtc-sdk/webrtc/${webrtcCommit}/${path}";
          name = baseNameOf path;
          inherit hash;
        }
      )
      {
        "api/field_trials.cc" = "sha256-k5I07gJ2V7iF4oJykRJroFhz6dVnnjqNWJLFTen+BEE=";
        "api/video_codecs/builtin_video_decoder_factory.cc" =
          "sha256-8KQRs0cmdBa9c30sPZocEpllgNUj0+M9KJ2Ti6lZyPo=";
        "api/video_codecs/builtin_video_encoder_factory.cc" =
          "sha256-qFDuo84/caCTgh3n4CK6bhPMrzXdXJdqHlPWCQ2Kjws=";
        "media/engine/internal_decoder_factory.cc" = "sha256-dZXK8LzgDx7NHDCt36y1Dy5KzaB6SEXYRWODfJ2hnxs=";
        "media/engine/internal_encoder_factory.cc" = "sha256-/9z+F8F8xaIqgu14wDBWPw/prN9jCRgy0gwXsJif50A=";
        "sdk/media_constraints.cc" = "sha256-9zct/4CM2wFh2CF6XqIjJv8TPYT760ymFNQs+nVEJig=";
      };
in
stdenv.mkDerivation {
  pname = "libwebrtc";
  version = "150.7871.10-nexus";

  src = fetchFromGitHub {
    owner = "Henry-Hiles";
    repo = "libwebrtc-wrapper";
    rev = "41132fee7206351b5f4b3ff7064b8a9ecb04af62";
    hash = "sha256-/D5z3rOlfXVYb4rSw+cEFeKI16KLleAoKqVUMlq0pD0=";
  };

  nativeBuildInputs = [
    pkg-config
    llvmPackages_23.lld
  ];

  buildInputs = libraries;

  postPatch = ''
    cp ${./custom_audio_transport_impl.h} src/internal/custom_audio_transport_impl.h
    substituteInPlace src/rtc_peerconnection_factory_impl.cc \
      --replace-fail "CopyGlobalFieldTrials(), audio_transport_factory_);" "CopyGlobalFieldTrials());"
  '';

  buildPhase = ''
    runHook preBuild

    webrtc=${webrtc}
    # As LiveKit built WebRTC, plus what its desktop capture adds, as the
    # wrapper's classes hold its options
    flags="-std=c++20 -fno-exceptions -frtti -fPIC -O2 -fvisibility=hidden -w
      -nostdinc++ -isystem $webrtc/include/buildtools/third_party/libc++
      -isystem $webrtc/include/third_party/libc++/src/include
      -isystem $webrtc/include/third_party/libc++abi/src/include
      -I$webrtc/include $(echo -I$webrtc/include/out-*-release/gen)
      -I$webrtc/include/third_party/abseil-cpp
      -I$webrtc/include/third_party/libyuv/include
      -I$webrtc/include/third_party/libjpeg_turbo/src
      -I$webrtc/include/third_party/boringssl/src/include
      -I$webrtc/include/third_party/perfetto/include
      -I. -Iinclude $(pkg-config --cflags gio-2.0 gio-unix-2.0)
      $(sed -n 's/^defines = //p' $webrtc/webrtc.ninja | sed 's/\\"//g')
      -DWEBRTC_USE_X11 -DUSE_LIBYUV -DRTC_DESKTOP_DEVICE"
    export flags

    sources=$(sed -n '/^rtc_shared_library/,/^rtc_test/p' BUILD.gn |
      grep -o '"src/[^"]*\.cc"' | tr -d '"' |
      grep -v -e /win/ -e custom_audio_transport_impl.cc | sort -u)
    mkdir obj
    printf '%s\n' $sources ${lib.concatStringsSep " " webrtcSources} |
      xargs -P "$NIX_BUILD_CORES" -I{} sh -c \
        'clang++ $flags -c "{}" -o "obj/$(echo "{}" | tr / _).o"'

    clang++ -shared -fuse-ld=lld -nostdlib++ -Wl,--no-undefined \
      -Wl,--gc-sections -Wl,-soname,libwebrtc.so -o libwebrtc.so \
      -Wl,-rpath,${lib.makeLibraryPath libraries} \
      obj/*.o $webrtc/lib/libwebrtc.a \
      -lgio-2.0 -lglib-2.0 -lgobject-2.0 -lX11 -lXcomposite -lXdamage -lXext \
      -lXfixes -lXrandr -lgbm -ldrm -ljpeg -ldl -lpthread -lm -lgcc_s

    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall
    install -D libwebrtc.so -t $out/lib
    cp -r include $out/include
    runHook postInstall
  '';

  meta.platforms = [
    "x86_64-linux"
    "aarch64-linux"
  ];
}
