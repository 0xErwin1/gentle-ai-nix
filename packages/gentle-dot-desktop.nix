# Gentle Dot's desktop app: the Tauri 2 shell (apps/desktop) that draws the
# rose and the panel, owns the global shortcut and the tray, and starts the
# daemon. Built the way upstream's own Linux install script builds it
# (scripts/linux/setup-debian.sh: the Tauri prerequisites, `tauri build
# --no-bundle`), with the two Nix differences the script cannot make:
#
# - The UI Tauri embeds at compile time (tauri.conf.json's `frontendDist`) is
#   the Vite build the daemon package already produced, pointed at through the
#   same config key, so this derivation compiles Rust only and the panel the app
#   serves is byte-identical to the one the daemon serves in a browser.
# - The app spawns the daemon it recorded at build time by default; upstream's
#   documented external-daemon contract -- set both `GENTLE_DOT_NODE` and
#   `GENTLE_DOT_DAEMON_SCRIPT` -- is what the wrapper here sets as defaults,
#   pointing at the daemon package passed in. Both stay overridable in the
#   environment. What no wrapper can fix is the daemon's `PATH`: the app
#   replaces it with the one cargo's build script recorded (daemon/launch.rs),
#   which inside a Nix build is the sandbox's -- every from-source package of
#   this app makes the same tradeoff upstream makes when it records the
#   building machine's PATH.
#
# sherpa-onnx (the optional local voice model's runtime) is linked statically
# from the prebuilt libraries its build script would otherwise download at
# build time; the versions file pins that archive per Nix system, and only
# x86_64-linux is listed so far. The default rustPlatform's rustc satisfies
# upstream's floor (1.90, tauri-plugin-single-instance's edition 2024), unlike
# gentle-shell-gpui-main.nix whose crate declares a newer rust-version.
{
  lib,
  stdenv,
  rustPlatform,
  fetchFromGitHub,
  fetchurl,
  pkg-config,
  wrapGAppsHook3,
  nodejs,
  webkitgtk_4_1,
  gtk3,
  glib,
  libsoup_3,
  cairo,
  gdk-pixbuf,
  libxcb,
  libxkbcommon,
  alsa-lib,
  gst_all_1,
  zlib,
  libayatana-appindicator,
  dbus,

  # Which channel to build from; the channels live in gentle-dot-versions.nix.
  release ? (import ./gentle-dot-versions.nix).main,

  # The daemon package this app starts through GENTLE_DOT_NODE and
  # GENTLE_DOT_DAEMON_SCRIPT. The flake passes its gentle-dot-daemon attribute;
  # there is no default because the app is unusable without one.
  daemon,
}:

let
  # The static sherpa-onnx libraries the pinned Cargo.lock resolves for the
  # system being built: the archive name is upstream's own table in the
  # crate's build.rs (`archive_name`, static, linux/x86_64).
  sherpa =
    release.sherpaOnnxStatic.${stdenv.hostPlatform.system}
      or (throw "gentle-dot-desktop: no pinned sherpa-onnx static libraries for ${stdenv.hostPlatform.system}");
  sherpaArchive = fetchurl {
    url = "https://github.com/k2-fsa/sherpa-onnx/releases/download/v${sherpa.version}/${sherpa.asset}";
    inherit (sherpa) hash;
  };
in
rustPlatform.buildRustPackage (finalAttrs: {
  pname = "gentle-dot-desktop";
  inherit (release) version;

  src = fetchFromGitHub {
    owner = "Gentleman-Programming";
    repo = "gentle-dot";
    inherit (release) rev;
    hash = release.archiveHash;
  };

  # The crate lives in apps/desktop/src-tauri of a pnpm workspace whose root
  # holds no Cargo.toml: cargoRoot names it for the vendored-sources setup and
  # the lockfile check, buildAndTestSubdir for cargo itself. Upstream's own
  # .cargo/config.toml only pins Apple-toolchain linkers for macOS targets, so
  # nothing here needs removing for the Linux build.
  cargoRoot = "apps/desktop/src-tauri";
  buildAndTestSubdir = "apps/desktop/src-tauri";
  cargoLock.lockFile = "${finalAttrs.src}/apps/desktop/src-tauri/Cargo.lock";

  postPatch = ''
    # The UI to embed: the daemon package's build of packages/ui/dist/app
    # (upstream's tauri.conf.json points at the same files inside the tree).
    substituteInPlace apps/desktop/src-tauri/tauri.conf.json \
      --replace-fail '"../../../packages/ui/dist/app"' '"${daemon}/lib/gentle-dot/packages/ui/dist/app"'
    # tray-icon's libappindicator-sys dlopens the library by name, which never
    # resolves from a Nix store RUNPATH: point it at the store file instead,
    # the same patch nixpkgs' own Tauri packages carry.
    substituteInPlace "$cargoDepsCopy"/libappindicator-sys-*/src/lib.rs \
      --replace-fail "libayatana-appindicator3.so.1" "${libayatana-appindicator}/lib/libayatana-appindicator3.so.1"
  '';

  # The prebuilt static sherpa-onnx libraries, unpacked where the crate's
  # build script expects them: SHERPA_ONNX_LIB_DIR is the crate's own
  # offline-pinning hook, so no download happens during the Rust build.
  preBuild = ''
    mkdir -p "$NIX_BUILD_TOP/sherpa-onnx"
    tar -xjf ${sherpaArchive} -C "$NIX_BUILD_TOP/sherpa-onnx" --strip-components=1
    export SHERPA_ONNX_LIB_DIR="$NIX_BUILD_TOP/sherpa-onnx/lib"
  '';

  # The app's test suite drives a window and a WebKitGTK view; it is upstream's
  # CI job, not a build-time gate here.
  doCheck = false;

  nativeBuildInputs = [
    pkg-config
    wrapGAppsHook3
  ];

  buildInputs = [
    webkitgtk_4_1
    gtk3
    glib
    libsoup_3
    cairo
    gdk-pixbuf
    libxcb
    libxkbcommon
    alsa-lib
    gst_all_1.gstreamer
    gst_all_1.gst-plugins-base
    zlib
    # tao and the connector-secrets store link the dbus crate's libdbus-1.
    dbus
    # The tray's dlopen target, whose store path postPatch embeds.
    libayatana-appindicator
    # sherpa-onnx links C++ statically, so the binary carries a NEEDED entry
    # for libstdc++.so.6.
    stdenv.cc.cc.lib
  ];

  # The daemon this app starts and the node that runs it, as the wrapper's
  # defaults (wrapGAppsHook3's own wrapper): set-default keeps both overridable
  # in the environment, which is the contract launch_spec gives them. Appended
  # in preFixup because the hook resets its array when the build starts.
  preFixup = ''
    gappsWrapperArgs+=(
      --set-default GENTLE_DOT_NODE ${lib.getExe nodejs}
      --set-default GENTLE_DOT_DAEMON_SCRIPT ${daemon}/lib/gentle-dot/packages/daemon/src/cli.ts
    )
  '';

  # The launcher, icons and menu entry scripts/linux/common.sh installs, with
  # the store paths it would have filled with $HOME ones.
  postInstall = ''
        install -Dm644 apps/desktop/src-tauri/icons/32x32.png \
          $out/share/icons/hicolor/32x32/apps/gentle-dot.png
        install -Dm644 apps/desktop/src-tauri/icons/64x64.png \
          $out/share/icons/hicolor/64x64/apps/gentle-dot.png
        install -Dm644 apps/desktop/src-tauri/icons/128x128.png \
          $out/share/icons/hicolor/128x128/apps/gentle-dot.png
        install -Dm644 apps/desktop/src-tauri/icons/128x128@2x.png \
          $out/share/icons/hicolor/256x256/apps/gentle-dot.png
        install -Dm644 apps/desktop/src-tauri/icons/icon.png \
          $out/share/icons/hicolor/512x512/apps/gentle-dot.png
        mkdir -p $out/share/applications
        cat > $out/share/applications/gentle-dot.desktop <<EOF
    [Desktop Entry]
    Type=Application
    Name=Gentle Dot
    Comment=Your always-on assistant
    Exec=$out/bin/gentle-dot
    Icon=gentle-dot
    Terminal=false
    Categories=Utility;
    StartupWMClass=gentle-dot
    Actions=toggle;

    [Desktop Action toggle]
    Name=Show or hide the panel
    Exec=$out/bin/gentle-dot --toggle
    EOF
  '';

  meta = {
    description = "Gentle Dot's desktop app: the Tauri shell that draws the rose, the panel and the tray";
    homepage = "https://github.com/Gentleman-Programming/gentle-dot";
    license = lib.licenses.mit;
    mainProgram = "gentle-dot";
    platforms = [ "x86_64-linux" ];
  };
})
