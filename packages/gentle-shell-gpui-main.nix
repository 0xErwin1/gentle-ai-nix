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
  rustPlatform,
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
  openssl,
  zlib,
}:

rustPlatform.buildRustPackage (finalAttrs: {
  pname = "gentle-shell-gpui";
  version = "0.1.33-main.a681bdeb";

  src = fetchgit {
    url = "https://github.com/Gentleman-Programming/gentle-shell-gpui";
    rev = "a681bdebf0c87d57d001a2d7955094c3d2c45ddd";
    hash = "sha256-IJndknlt8bdrqNQH3/yB62IPmyd3v6/YMvB2REy61BI=";
  };

  # Upstream's own lockfile, used as committed: `--locked` is what its release
  # script builds with, so the dependency set is the one it shipped from.
  cargoLock.lockFile = "${finalAttrs.src}/Cargo.lock";
  cargoBuildFlags = [
    "-p"
    "gentle-shell-gpui"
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
