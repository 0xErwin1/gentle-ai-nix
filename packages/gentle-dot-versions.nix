# The Gentle Dot revisions this flake can build, one entry per channel.
#
# Gentle Dot publishes no releases yet -- no tags, and its own README's install
# path is building the installer from source -- so the single channel pins
# upstream's main the way pi-versions.nix's `main` channel pins gentle-shell's:
# a pin is how a flake expresses a branch. The `-main.<short rev>` prerelease
# label keeps a build from here from being mistaken for a published release.
#
# Each entry carries every field the two derivations this flake builds from the
# pinned tree need:
#
# - `rev` with `archiveHash` fetch the repository archive both derivations
#   unpack: the daemon package installs the workspace tree (packages/daemon is
#   the `gentle-shell --mode rpc` supervisor, and it serves a Vite build of
#   packages/ui), and the desktop package compiles apps/desktop, embedding the
#   UI the daemon package already built through tauri.conf.json's
#   `frontendDist` (the desktop build is Rust only).
# - `pnpmDepsHash` vendors the pnpm store for the workspace's pnpm-lock.yaml,
#   which is the daemon package's JavaScript build (the only one).
# - `sherpaOnnxStatic` fetches, per Nix system, the prebuilt static libraries
#   the desktop app's sherpa-onnx-sys (the version apps/desktop/src-tauri/
#   Cargo.lock pins) would otherwise download from the sherpa-onnx GitHub
#   release at build time. The archive name is upstream's own table in the
#   crate's build.rs (`archive_name`), and the daemon package never needs it:
#   only the desktop links the voice-model runtime.
# - `gentleAi` is the Gentle AI runtime the engine revision the daemon's
#   lockfile pins (`gentle-pi`) installs into its own package root. Its values
#   are that gentle-pi revision's `INSTALLER_VERSION` and
#   `GENTLE_AI_RELEASE_ASSETS` in scripts/gentle-ai-installer.mjs, copied
#   verbatim because gentle-pi's resolver checks the binary against them. The
#   daemon places the runtime itself: pnpm installs with --ignore-scripts, so
#   the package's own postinstall never downloads it.
#
# Refresh main with:
#   git ls-remote git@github.com:Gentleman-Programming/gentle-dot main
#
# Then re-harvest the three hashes with the placeholder
# `sha256-AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=` and the `got:` value
# `nix build` prints for it (archiveHash from `nix build .#gentle-dot-daemon`,
# pnpmDepsHash likewise, sherpaOnnxStatic."x86_64-linux".hash from
# `nix build .#gentle-dot-desktop`). When the lockfile's `gentle-pi` moves,
# refresh `gentleAi` from the new revision before harvesting:
#   curl -sL https://registry.npmjs.org/gentle-pi/<version> \
#     | grep -o 'https://[^"]*gentle-pi-<version>.tgz'
# (unpack that tarball; read INSTALLER_VERSION and GENTLE_AI_RELEASE_ASSETS in
# scripts/gentle-ai-installer.mjs). When Cargo.lock's `sherpa-onnx-sys` moves,
# rebuild the asset name from its build.rs `archive_name` table (static,
# linux/x86_64) and re-harvest its hash.
let
  # gentle-pi 5.2.1 -- the version the pinned pnpm-lock.yaml resolves for the
  # daemon's `gentle-pi` dependency -- installs Gentle AI 5.2.0 through
  # INSTALLER_VERSION. Only the systems the daemon package builds for are
  # listed; a new system is a new `assets` entry copied from the same installer
  # script.
  gentleAi_5_2_0 = {
    version = "5.2.0";
    assets = {
      x86_64-linux = {
        asset = "gentle-ai_5.2.0_linux_amd64.tar.gz";
        assetSha256 = "da6615388351f0ace4086dd02b330eada49e1e8bbc544ffcab8243ecff51d7c0";
        binarySha256 = "df026d27dd354d8622a6ce247775bd779610390d13f3efabf7d2549920c96e00";
      };
    };
  };
in
{
  main = {
    version = "0.1.0-main.30689088";
    rev = "30689088c1594a19f07facdd1902ffd210ef8b0c";

    archiveHash = "sha256-wkwfZl3ugC4QC8V803rou8HLPS15eyDNB64exuETE2g=";
    pnpmDepsHash = "sha256-LQ4WZ11i1E34Pei8Og0S9BdwL6oGU0RjHBowWA4DsU0=";

    # The prebuilt static sherpa-onnx libraries the desktop app links; the
    # daemon package has no voice runtime and carries none of this.
    sherpaOnnxStatic = {
      "x86_64-linux" = {
        version = "2.0.4";
        asset = "sherpa-onnx-v2.0.4-linux-x64-static-lib.tar.bz2";
        hash = "sha256-JrLcx9B4hb89BmLGVr1vi90k+D2tAk/q1osVcaugUu0=";
      };
    };

    gentleAi = gentleAi_5_2_0;
  };
}
