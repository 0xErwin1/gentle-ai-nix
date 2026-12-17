# Gentle Dot's daemon: the Node process that supervises the assistant's engine
# (Gentle Shell, `gentle-shell --mode rpc`), translates its events into the
# WebSocket protocol the desktop app and the browser speak, and serves the web
# UI (a Vite build of packages/ui).
#
# Packaged the way the repository itself runs from source (`pnpm start`,
# packages/daemon/src/cli.ts under Node 24, the engines floor in package.json;
# Node runs the daemon's TypeScript natively), following packages/gentle-shell.nix:
# pnpm installs the workspace offline with --ignore-scripts, the tree is the
# artifact, and what the daemon's `gentle-pi` dependency would download through
# its postinstall is placed by hand instead -- the pinned Gentle AI release in
# gentle-pi's package root, where its resolver verifies the binary against the
# same digests. A store path is read-only, so carrying the runtime is what makes
# the engine boot at all.
#
# The engine is the lockfile's own gentle-pi 5.2.1 (upstream's isolated engine),
# resolved from the tree's node_modules, not from PATH; GENTLE_DOT_AGENT_SCRIPT
# and GENTLE_DOT_AGENT_BIN still select another one at runtime, which is how a
# caller can point this flake's `gentle-shell` package at the daemon instead.
#
# `--self-check` is upstream's own headless contract (it resolves every file the
# daemon runs on, without starting anything or using the network, and exits 1
# when one is missing), so it is the installCheck. The wrapper's bin is named
# `gentle-dot-daemon` because the `gentle-dot` command belongs to the desktop app
# (packages/gentle-dot-desktop.nix); upstream's package.json bin entry is a
# workspace-internal name.
{
  lib,
  stdenv,
  fetchFromGitHub,
  fetchurl,
  fetchPnpmDeps,
  pnpm,
  pnpmConfigHook,
  nodejs,
  makeWrapper,

  # Which channel to build from. The channels live in gentle-dot-versions.nix
  # so that adding one is a data entry rather than another copy of this
  # expression.
  release ? (import ./gentle-dot-versions.nix).main,
}:

let
  # The runtime this revision's lockfile pins (gentle-pi 5.2.1) installs, for
  # the system being built. The versions file records it because the installer
  # version is a property of the gentle-pi revision, not of this flake.
  gentleAi = release.gentleAi;
  gentleAiAsset =
    gentleAi.assets.${stdenv.hostPlatform.system}
      or (throw "gentle-dot-daemon: no pinned Gentle AI ${gentleAi.version} asset for ${stdenv.hostPlatform.system}");
  gentleAiArchive = fetchurl {
    url = "https://github.com/Gentleman-Programming/gentle-ai/releases/download/v${gentleAi.version}/${gentleAiAsset.asset}";
    sha256 = gentleAiAsset.assetSha256;
  };
in
stdenv.mkDerivation (finalAttrs: {
  pname = "gentle-dot-daemon";
  inherit (release) version;

  src = fetchFromGitHub {
    owner = "Gentleman-Programming";
    repo = "gentle-dot";
    inherit (release) rev;
    hash = release.archiveHash;
  };

  nativeBuildInputs = [
    nodejs
    pnpmConfigHook
    pnpm
    makeWrapper
  ];

  pnpmDeps = fetchPnpmDeps {
    inherit (finalAttrs) pname version src;
    fetcherVersion = 4;
    hash = release.pnpmDepsHash;
  };

  # The web UI the daemon serves from packages/ui/dist/app (`uiDir` in
  # packages/daemon/src/config.ts): upstream's own build command for it.
  buildPhase = ''
    runHook preBuild

    pnpm --filter @gentle-dot/ui build

    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall

    # The whole tree, node_modules included: the daemon resolves the engine,
    # the UI and its own files relative to this tree, so the layout inside the
    # store must stay the one the repository describes. pnpm's isolated linker
    # keeps node_modules as relative symlinks into node_modules/.pnpm, which
    # travel with the copy.
    mkdir -p $out/lib
    cp -r . $out/lib/gentle-dot

    mkdir -p $out/bin
    makeWrapper ${lib.getExe nodejs} $out/bin/gentle-dot-daemon \
      --add-flags "$out/lib/gentle-dot/packages/daemon/src/cli.ts"

    runHook postInstall
  '';

  # The runtime goes in after fixup, not during install: strip and patchelf
  # would rewrite the binary, and gentle-pi's resolver refuses any binary whose
  # digest differs from `binarySha256`. The release binary is static, so it
  # needs neither. Written through the node_modules symlink to the real package
  # directory pnpm installed, because Node resolves symlinks before gentle-pi
  # computes its package root.
  postFixup = ''
    gentlePi="$(realpath "$out/lib/gentle-dot/packages/daemon/node_modules/gentle-pi")"
    runtime="$gentlePi/.gentle-ai/v${gentleAi.version}"
    mkdir -p "$runtime" unpacked-gentle-ai
    tar -xzf ${gentleAiArchive} -C unpacked-gentle-ai gentle-ai
    install -m 0755 unpacked-gentle-ai/gentle-ai "$runtime/gentle-ai"

    actual="$(sha256sum "$runtime/gentle-ai" | cut -d' ' -f1)"
    if [ "$actual" != ${lib.escapeShellArg gentleAiAsset.binarySha256} ]; then
      echo "gentle-ai binary digest $actual does not match the pinned binarySha256" >&2
      exit 1
    fi

    # Written by JSON.stringify over the fields in the order gentle-pi's
    # signedReleaseManifest builds them, the same call it makes, so the bytes
    # cannot drift from the canonical form the resolver compares against.
    GENTLE_AI_VERSION=${lib.escapeShellArg gentleAi.version} \
    GENTLE_AI_ASSET=${lib.escapeShellArg gentleAiAsset.asset} \
    GENTLE_AI_ASSET_SHA256=${lib.escapeShellArg gentleAiAsset.assetSha256} \
    GENTLE_AI_BINARY_SHA256=${lib.escapeShellArg gentleAiAsset.binarySha256} \
      node -e 'process.stdout.write(JSON.stringify({
        version: process.env.GENTLE_AI_VERSION,
        asset: process.env.GENTLE_AI_ASSET,
        assetSha256: process.env.GENTLE_AI_ASSET_SHA256,
        binarySha256: process.env.GENTLE_AI_BINARY_SHA256,
      }) + "\n")' > "$runtime/integrity.json"
  '';

  # Proves the daemon finds everything it runs on: upstream's --self-check for
  # the engine, the guard, the identity and the UI the build produced, and the
  # same runtime resolution gentle-shell.nix proves, run against the tree this
  # package installed. HOME points at an empty directory so no developer binary
  # override from the builder's environment can stand in for the pinned one.
  doInstallCheck = true;
  installCheckPhase = ''
    runHook preInstallCheck

    HOME="$(mktemp -d)" "$out/bin/gentle-dot-daemon" --self-check
    test -f "$out/lib/gentle-dot/packages/ui/dist/app/index.html"

    gentlePi="$(realpath "$out/lib/gentle-dot/packages/daemon/node_modules/gentle-pi")"
    HOME="$(mktemp -d)" node --input-type=module -e '
      const { resolveGentleAiBinary } = await import(process.argv[1]);
      const path = resolveGentleAiBinary();
      if (path !== process.argv[2]) throw new Error(`resolved ''${path}, expected ''${process.argv[2]}`);
    ' "$out/lib/gentle-dot/packages/daemon/node_modules/gentle-pi/runtime/gentle-ai-binary.mjs" \
      "$gentlePi/.gentle-ai/v${gentleAi.version}/gentle-ai"

    runHook postInstallCheck
  '';

  meta = {
    description = "Gentle Dot's daemon: supervises the Gentle Shell engine and serves the assistant's web UI";
    homepage = "https://github.com/Gentleman-Programming/gentle-dot";
    license = lib.licenses.mit;
    mainProgram = "gentle-dot-daemon";
    platforms = [ "x86_64-linux" ];
  };
})
