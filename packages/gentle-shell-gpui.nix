# Gentle Shell Desktop, the GPUI/Tauri window that shows Gentle Shell sessions.
#
# Upstream ships prebuilt archives per platform rather than a buildable source
# tree we could compile here (a Rust workspace plus WebKitGTK), so this packages
# the published artifact the way codegraph.nix packages its own: fetch the exact
# release file, patch the ELF's library paths, and install what the archive
# carries. Only `x86_64-linux` is published; upstream's macOS and Windows builds
# are a `.dmg`/`.zip` and a `.exe`, which a Linux package cannot install.
{
  lib,
  stdenv,
  fetchurl,
  autoPatchelfHook,
  wrapGAppsHook3,
  makeWrapper,
  webkitgtk_4_1,
  gtk3,
  glib,
  libsoup_3,
  cairo,
  gdk-pixbuf,
  xorg,
  libxkbcommon,
  alsa-lib,
  version ? "0.1.30",
  hash ? "sha256-ML5cFyayvan2uyYrYRv5bLjm3lxP5xEZQoYcJz0MXwQ=",
}:

stdenv.mkDerivation {
  pname = "gentle-shell-gpui";
  inherit version;

  src = fetchurl {
    url = "https://github.com/Gentleman-Programming/gentle-shell-gpui/releases/download/v${version}/gentle-shell-gpui-${version}-linux-x86_64.tar.gz";
    inherit hash;
  };

  # The archive is a directory named after the version, holding the binary, its
  # icon and a `.desktop` entry: there is nothing to build, only files to place
  # where a desktop session finds them.
  sourceRoot = "gentle-shell-gpui-${version}";

  nativeBuildInputs = [
    autoPatchelfHook
    wrapGAppsHook3
    makeWrapper
  ];

  # Resolved from the binary's own NEEDED entries: the window is a WebKitGTK 4.1
  # view inside GTK 3, and it talks X11 through xcb and xkbcommon.
  buildInputs = [
    webkitgtk_4_1
    gtk3
    glib
    libsoup_3
    cairo
    gdk-pixbuf
    xorg.libxcb
    libxkbcommon
    alsa-lib
  ];

  dontBuild = true;
  dontConfigure = true;

  installPhase = ''
    runHook preInstall

    install -Dm755 gentle-shell-gpui $out/bin/gentle-shell-gpui
    install -Dm644 gentle-shell-gpui.png \
      $out/share/icons/hicolor/512x512/apps/gentle-shell-gpui.png
    install -Dm644 gentle-shell-gpui.desktop \
      $out/share/applications/gentle-shell-gpui.desktop

    # The window sizes its web view from the scale factor GTK reports, and a
    # fractional display can make that too large. Upstream exposes no zoom
    # setting, so this wrapper hands back the toolkit's own knob: set
    # GENTLE_SHELL_GPUI_SCALE (and optionally GENTLE_SHELL_GPUI_DPI_SCALE) to
    # override what the session reports.
    wrapProgram $out/bin/gentle-shell-gpui \
      --run 'if [ -n "''${GENTLE_SHELL_GPUI_SCALE:-}" ]; then export GDK_SCALE="$GENTLE_SHELL_GPUI_SCALE"; fi' \
      --run 'if [ -n "''${GENTLE_SHELL_GPUI_DPI_SCALE:-}" ]; then export GDK_DPI_SCALE="$GENTLE_SHELL_GPUI_DPI_SCALE"; fi'

    runHook postInstall
  '';

  meta = {
    description = "Gentle Shell Desktop, a native window for Gentle Shell sessions";
    homepage = "https://github.com/Gentleman-Programming/gentle-shell-gpui";
    license = lib.licenses.mit;
    platforms = [ "x86_64-linux" ];
    mainProgram = "gentle-shell-gpui";
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
  };
}
