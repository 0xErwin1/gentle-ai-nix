# Pi itself (@earendil-works/pi-coding-agent), built from the upstream source
# revision pinned in packages/pi-runtime-versions.nix, through upstream's own
# packaging (nix/package.nix, imported from the fetched tree).
#
# nix/package.nix builds the whole workspace from source -- importNpmLock
# over the lockfiles committed in the tree, then `npm run build:offline` --
# hydrates the runtime's provider data from the model catalog pin, packs each
# workspace package, and installs the coding agent from its install-lock with
# those tarballs substituted for the registry's internal packages.
#
# Three adaptations of upstream's expression:
# - the nixpkgs tools it names (nodejs_22, importNpmLock, the clipboard and
#   TUI runtime libraries) come from this flake's locked nixpkgs, passed
#   explicitly below, so an argument upstream adds or renames fails this
#   import loudly rather than silently building something stale;
# - the source it is given is the fetched tree with nix/model-catalog.json
#   replaced by the table's `modelCatalogRevision`: the runtime's model list
#   is hydrated from that pin rather than read from the catalog declarations
#   in the tree, and the pin at this source commit predates claude-opus-5-6
#   and claude-sonnet-5-6 -- which is what pi-claude-bridge builds its
#   claude-bridge provider from. The revision is the sha256 of the catalog
#   the build fetches, so it verifies itself and no other hash is needed;
# - the derivation is relabelled with the table's `-main.<short rev>` version
#   so a build from here is never mistaken for the published release, while
#   `pi --version` keeps printing the package.json version (1.10.0) that
#   upstream's own install check asserts.
#
# Importing the packaging from the built source is an
# import-from-derivation: evaluating anything that needs this package first
# builds the pinned source fetch and the catalog-pinned copy, whose paths
# are the same everywhere.
#
# `bin/pi` runs `dist/bundle/cli.js` with nodejs_22, which is what
# gentle-shell needs: extensions spawn helpers through process.execPath, and
# under Node that is Node rather than a standalone Pi binary.
{
  lib,
  fetchFromGitHub,
  runCommand,
  autoPatchelfHook,
  fd,
  fetchurl,
  importNpmLock,
  libxcb,
  makeWrapper,
  nodejs_22,
  ripgrep,
  stdenv,
  wl-clipboard,
  xclip,
  release ? import ./pi-runtime-versions.nix,
}:

let
  fetched = fetchFromGitHub {
    owner = "earendil-works";
    repo = "pi";
    inherit (release) rev;
    hash = release.archiveHash;
  };

  source = runCommand "pi-source-with-model-catalog-pin" { } ''
    cp -r --no-preserve=mode,ownership ${fetched} "$out"
    printf '%s\n' ${
      lib.escapeShellArg (builtins.toJSON { revision = release.modelCatalogRevision; })
    } > "$out/nix/model-catalog.json"
  '';

  upstreamPackage = import "${source}/nix/package.nix";
in
(upstreamPackage {
  inherit
    autoPatchelfHook
    fd
    fetchurl
    importNpmLock
    lib
    libxcb
    makeWrapper
    nodejs_22
    ripgrep
    source
    stdenv
    wl-clipboard
    xclip
    ;
}).overrideAttrs
  (_: {
    pname = "pi-coding-agent";
    version = release.version;
    name = "pi-coding-agent-${release.version}";
    __intentionallyOverridingVersion = true;
  })
