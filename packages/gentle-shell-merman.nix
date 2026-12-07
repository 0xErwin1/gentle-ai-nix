# The diagram renderer Gentle Shell Desktop uses for Mermaid in Markdown
# previews: merman's CLI, from its pinned release.
#
# The app pins this version itself (`MERMAN_VERSION` in
# `crates/app/src/features/setup/fetch.rs`) and installs it on demand into
# `<data>/gentle-shell-gpui/toolchain/bin`. Packaging the same version here lets
# the module place it where the app looks, so the app reports it installed
# instead of downloading it.
#
# Refresh with:
#   curl -sSfLO https://github.com/Latias94/merman/releases/download/v<version>/merman-cli-x86_64-unknown-linux-gnu.tar.xz
#   nix hash file --sri merman-cli-x86_64-unknown-linux-gnu.tar.xz
{
  lib,
  stdenv,
  fetchurl,
  autoPatchelfHook,
}:

stdenv.mkDerivation (finalAttrs: {
  pname = "gentle-shell-merman";
  version = "0.10.0";

  src = fetchurl {
    url = "https://github.com/Latias94/merman/releases/download/v${finalAttrs.version}/merman-cli-x86_64-unknown-linux-gnu.tar.xz";
    hash = "sha256-8CcwkPbAlzeTE5Nlu+SWA10eic1b1RRmPOr/s9TwCSY=";
  };

  # A prebuilt binary from upstream's own build machine, so its interpreter and
  # library paths have to be rewritten for the store.
  nativeBuildInputs = [ autoPatchelfHook ];
  buildInputs = [ stdenv.cc.cc.lib ];

  unpackPhase = ''
    runHook preUnpack
    tar -xJf "$src" --strip-components=1
    runHook postUnpack
  '';

  installPhase = ''
    runHook preInstall
    install -Dm755 merman-cli "$out/bin/merman-cli"
    runHook postInstall
  '';

  meta = {
    description = "Mermaid diagram renderer for Gentle Shell Desktop";
    homepage = "https://github.com/Latias94/merman";
    license = lib.licenses.asl20;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    platforms = [ "x86_64-linux" ];
    mainProgram = "merman-cli";
  };
})
