{
  pkgs,
  lib,
  boring_webrtc,
}:
let
  buildEnv = import ./build_env.nix { inherit pkgs lib boring_webrtc; };
in
pkgs.mkShell {
  packages =
    buildEnv.packages
    ++ buildEnv.android.packages
    # For scripts/build_avif_native.sh
    ++ (with pkgs; [
      cmake
      jq
      meson
      ninja
      python3
    ]);

  env = buildEnv.android.env // buildEnv.env;
}
