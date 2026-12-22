{
  stdenvNoCC,
  pkg-config,
  pkg-config-unwrapped,
  makeWrapper,
  gtk3,
  libx11,
  libxi,
  extraPackages ? [ ],
}:

# Build hooks run with a filtered environment that drops PKG_CONFIG_PATH, so
# nativeapi's and boring_webrtc's hooks can only find their libraries through a
# pkg-config on PATH.
# TODO: Drop on next non-patch release of Flutter
stdenvNoCC.mkDerivation {
  name = "hook-pkg-config";
  dontUnpack = true;

  nativeBuildInputs = [
    pkg-config
    makeWrapper
  ];

  buildInputs = [
    gtk3
    libx11
    libxi
  ]
  ++ extraPackages;

  installPhase = ''
    makeWrapper ${pkg-config-unwrapped}/bin/pkg-config $out/bin/pkg-config \
      --prefix PKG_CONFIG_PATH : "$PKG_CONFIG_PATH"
  '';
}
