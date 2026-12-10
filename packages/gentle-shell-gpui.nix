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
  version ? "0.1.36",
  hash ? "sha256-CRXUBuLUfaoinYEF3+U0kWqV66Rs4nF77YdFe+/mvVM=",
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

    # Both binaries: the window opens a session through `gentle-shell-server`,
    # which its installers put beside the app and which it looks for there.
    install -Dm755 gentle-shell-gpui $out/bin/gentle-shell-gpui
    install -Dm755 gentle-shell-server $out/bin/gentle-shell-server
    install -Dm644 gentle-shell-gpui.png \
      $out/share/icons/hicolor/512x512/apps/gentle-shell-gpui.png
    install -Dm644 gentle-shell-gpui.desktop \
      $out/share/applications/gentle-shell-gpui.desktop

    # The app is GPUI, not GTK: it reads the compositor's scale factor directly
    # and never consults GDK_SCALE, so no wrapper variable can resize it. Its
    # own Interface size setting is the knob (`Ctrl -` / Appearance, 50-150%),
    # and upstream's minimum of 50% covers a doubled Wayland scale.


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
