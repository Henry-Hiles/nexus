# livekit_ffi's build hook downloads its prebuilt library, which the sandbox
# can't do, so fetch it here and put it where the hook looks first
{
  stdenv,
  fetchzip,
}:
{ version, src, ... }:
let
  triple =
    {
      x86_64-linux = "x86_64-unknown-linux-gnu";
      aarch64-linux = "aarch64-unknown-linux-gnu";
    }
    .${stdenv.hostPlatform.system};
  library = fetchzip {
    url = "https://github.com/livekit/rust-sdks/releases/download/livekit-ffi/v${version}/build-${triple}.zip";
    stripRoot = false;
    hash =
      {
        x86_64-linux = "sha256-nA4flLOlNSiAviGW1PI1Ja/H9FARtL6Eh2rQmNa9VPc=";
        aarch64-linux = "sha256-SfFMHpT5Mde50X5axRT5yNJgz1j1XdyXNhbS4TKEmRs=";
      }
      .${stdenv.hostPlatform.system};
  };
in
stdenv.mkDerivation {
  pname = "livekit_ffi";
  inherit version src;
  inherit (src) passthru;

  dontBuild = true;
  installPhase = ''
    cp -r . $out
    cp ${library}/liblivekit_ffi.so $out/
  '';
}
