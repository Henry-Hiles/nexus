{
  pkgs,
  lib,
  boring_webrtc,
}:
let
  buildEnv = import ./build_env.nix { inherit pkgs lib boring_webrtc; };
in
if pkgs.stdenv.hostPlatform.isDarwin then
  # Without a C compiler, so Xcode's is used, and Flutter from outside
  pkgs.mkShellNoCC { inherit (buildEnv.darwin) packages; }
else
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
