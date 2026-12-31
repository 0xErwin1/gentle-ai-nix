# Gentle Shell Desktop built from its default branch, for anyone who wants the
# tip instead of waiting for a published release.
#
# The released package (`gentle-shell-gpui.nix`) installs upstream's prebuilt
# archive, which is the only binary upstream publishes: there is no nightly
# channel and no prerelease tag. This one compiles the same tree, so it carries
# whatever the pinned commit has, at the cost of a much longer build and the
# risk that a commit does not compile.
#
# The commit is one that passed upstream's CI; `main` itself is not a pin.
{
  lib,
  makeRustPlatform,
  rustPackages_1_100,
  fetchgit,
  pkg-config,
  wrapGAppsHook3,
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
  openssl,
  zlib,
}:

# The pinned revision's Cargo.toml declares `rust-version = "1.100"`, which
# the flake's default rustPlatform (the locked nixpkgs' rustc 1.99) does not
# satisfy, so this channel builds with that same locked nixpkgs' 1.100
# toolchain instead of waiting for the default to catch up.
let
  rustPlatform = makeRustPlatform {
    rustc = rustPackages_1_100.rustc;
    cargo = rustPackages_1_100.cargo;
  };
in
rustPlatform.buildRustPackage (finalAttrs: {
  pname = "gentle-shell-gpui";
  version = "0.1.40-main.90a5ebd7";

  src = fetchgit {
    url = "https://github.com/Gentleman-Programming/gentle-shell-gpui";
    rev = "90a5ebd7e811a0478e81749c15e0f99b49361173";
    hash = "sha256-oyYD9gIg1gzGkQS04FRQPTkrIHmdddGNvmUj4jeKoxM=";
  };

  # Upstream's own lockfile, used as committed: `--locked` is what its release
  # script builds with, so the dependency set is the one it shipped from.
  cargoLock.lockFile = "${finalAttrs.src}/Cargo.lock";
  # The window and the server it opens sessions through: the app looks for the
  # server beside itself, so both have to land in `$out/bin`.
  cargoBuildFlags = [
    "-p"
    "gentle-shell-gpui"
    "-p"
    "gentle-shell-server"
  ];

  # The app's suite drives a window and a WebKitGTK view; it is upstream's CI
  # job, not a build-time gate here.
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
    openssl
    zlib
  ];

  # The same three files the release archive carries, installed the same way.
  postInstall = ''
    install -Dm644 packaging/linux/gentle-shell-gpui.desktop \
      $out/share/applications/gentle-shell-gpui.desktop
    install -Dm644 packaging/icons/icon-512.png \
      $out/share/icons/hicolor/512x512/apps/gentle-shell-gpui.png
  '';

  meta = {
    description = "Gentle Shell Desktop, built from its default branch";
    homepage = "https://github.com/Gentleman-Programming/gentle-shell-gpui";
    license = lib.licenses.asl20;
    mainProgram = "gentle-shell-gpui";
    platforms = [ "x86_64-linux" ];
  };
})
