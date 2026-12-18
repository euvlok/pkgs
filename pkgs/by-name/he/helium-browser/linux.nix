{
  lib,
  addDriverRunpath,
  adwaita-icon-theme,
  alsa-lib,
  at-spi2-core,
  autoPatchelfHook,
  cairo,
  cups,
  dbus,
  expat,
  gcc-unwrapped,
  gdk-pixbuf,
  glib,
  gsettings-desktop-schemas,
  gtk3,
  gtk4,
  hicolor-icon-theme,
  libgbm,
  libglvnd,
  libkrb5,
  libpulseaudio,
  libva,
  libx11,
  libxcb,
  libxcomposite,
  libxcursor,
  libxdamage,
  libxext,
  libxfixes,
  libxkbcommon,
  libxrandr,
  makeFontsConf,
  makeShellWrapper,
  noto-fonts-cjk-sans,
  noto-fonts-cjk-serif,
  nspr,
  nss,
  pango,
  pciutils,
  pipewire,
  qt6,
  speechd-minimal,
  udev,
  vulkan-loader,
  wayland,
  wrapperFlags,
  xdg-utils,
}:

finalAttrs:
let
  inherit (finalAttrs.meta) mainProgram;
  inherit (addDriverRunpath) driverLink;
  fontsConf = makeFontsConf {
    fontDirectories = [
      noto-fonts-cjk-sans
      noto-fonts-cjk-serif
    ];
  };
in
{
  nativeBuildInputs = [
    autoPatchelfHook
    glib
    hicolor-icon-theme
    makeShellWrapper
    qt6.wrapQtAppsHook
  ];
  dontStrip = true;
  dontWrapQtApps = true;

  buildInputs = [
    alsa-lib
    at-spi2-core
    cairo
    cups
    dbus
    expat
    gcc-unwrapped.lib
    glib
    libgbm
    libx11
    libxcb
    libxcomposite
    libxdamage
    libxext
    libxfixes
    libxkbcommon
    libxrandr
    nspr
    nss
    pango
    qt6.qtbase
    udev

    # Populate XDG_ICON_DIRS and GSETTINGS_SCHEMAS_PATH
    adwaita-icon-theme
    gsettings-desktop-schemas
    gtk3
    gtk4
  ];

  # Helium dlopens these instead of linking them at build time
  runtimeDependencies = map lib.getLib [
    gdk-pixbuf
    gtk3
    gtk4
    libglvnd
    libkrb5
    libpulseaudio
    libva
    libxcursor
    pciutils
    pipewire
    speechd-minimal
    vulkan-loader
  ];

  # RUNPATH is not transitive: SwiftShader itself loads Wayland and XCB
  appendRunpaths = [
    "$ORIGIN"
    "${lib.getLib wayland}/lib"
    "${lib.getLib libxcb}/lib"
    "${driverLink}/lib"
  ];

  installPhase = ''
    runHook preInstall

    payload="$out/libexec/helium"
    launcher="$out/bin/${mainProgram}"
    desktop="$out/share/applications/helium.desktop"
    mkdir -p "$payload" "$out/bin"
    rm helium-wrapper libqt5_shim.so libvulkan.so.1
    mv * "$payload/"

    # ANGLE opens this path directly; use the loader that finds host drivers
    ln -s "${lib.getLib vulkan-loader}/lib/libvulkan.so.1" "$payload/libvulkan.so.1"

    install -Dm644 "$payload/helium.desktop" "$desktop"
    substituteInPlace "$desktop" --replace-fail 'Exec=helium' "Exec=$launcher"
    ln -s helium.desktop "$out/share/applications/${mainProgram}.desktop"
    install -Dm644 "$payload/product_logo_256.png" \
      "$out/share/icons/hicolor/256x256/apps/helium.png"

    makeShellWrapper "$payload/helium" "$launcher" \
      ${wrapperFlags} "''${qtWrapperArgs[@]}" \
      --set CHROME_WRAPPER "$launcher" \
      --set CHROME_VERSION_EXTRA nix \
      --set CHROME_DESKTOP helium.desktop \
      --set-default FONTCONFIG_FILE "${fontsConf}" \
      --set-default XDG_DATA_DIRS /usr/local/share:/usr/share \
      --prefix XDG_DATA_DIRS : "$out/share:''${XDG_ICON_DIRS:?}:''${GSETTINGS_SCHEMAS_PATH:?}:${driverLink}/share" \
      --suffix PATH : "${lib.getBin xdg-utils}/bin"

    runHook postInstall
  '';
}
