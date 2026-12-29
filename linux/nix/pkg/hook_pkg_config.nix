# boring_webrtc's pkg-config for build hooks, with what nativeapi's hook needs too
{
  pkgs,
  boring_webrtc,
}:
boring_webrtc.lib.hookPkgConfig pkgs (
  with pkgs;
  [
    gtk3
    libx11
    libxi
  ]
)
