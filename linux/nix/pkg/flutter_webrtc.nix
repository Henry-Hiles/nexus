# nixpkgs' builder, with libwebrtc from the libwebrtc-wrapper fork with its
# screen sharing changes, which its releases don't have yet
{
  callPackage,
  path,
}:
let
  builder = callPackage "${path}/pkgs/development/compilers/dart/package-source-builders/flutter_webrtc" { };
  libwebrtc = callPackage ./libwebrtc { };
in
args:
(builder args).overrideAttrs (old: {
  passthru = old.passthru // { inherit libwebrtc; };
})
