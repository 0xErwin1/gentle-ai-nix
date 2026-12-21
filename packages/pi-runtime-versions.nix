# The Pi runtime the gentle-shell launcher runs, built by
# packages/pi-coding-agent.nix from the upstream source revision this table
# pins.
#
# The launcher would otherwise run the @earendil-works/pi-coding-agent peer
# its pnpm lockfile pins, so it is pointed at this Pi instead, through
# GENTLE_SHELL_PI; the launcher check proves it resolves and reports this
# exact version.
#
# The runtime is pinned to a revision of upstream `main` rather than npm's
# latest tarball because the catalog is the point: npm's 1.10.0 ships a
# @earendil-works/pi-ai whose anthropic model catalog stops at
# claude-opus-5-5, so pi-claude-bridge -- which builds its claude-bridge
# provider from pi-ai's anthropic catalog, and with it feeds
# gentle-shell-gpui's model picker -- cannot offer the newer Anthropic
# models. A pin is how a flake expresses a branch.
#
# `version` is the package.json version at that revision (`pi --version`
# keeps printing it) plus a `-main.<first 8 of rev>` prerelease label, so a
# build from here is never mistaken for the published release. There is no
# npmDepsHash anymore: the build reads the lockfiles committed in the tree
# through importNpmLock.
#
# `modelCatalogRevision` is the pi.dev catalog revision the build hydrates
# the runtime's provider data from, replacing the pin the tree itself ships
# in nix/model-catalog.json (packages/pi-coding-agent.nix patches the source
# with it). The runtime's model list comes from that hydration, not from
# the catalog declarations in the tree, and the pin at this source commit
# predates claude-opus-5-6 and claude-sonnet-5-6; the newest published
# revision carries them. The revision is content-addressed -- it is the
# sha256 of the catalog the build fetches -- so the pin verifies itself and
# no separate hash exists to harvest.
#
# Refresh the source pin with:
#   git ls-remote https://github.com/earendil-works/pi main
# then re-harvest the source hash with the placeholder
# `sha256-AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=` and the `got:` value
# `nix build .#pi-coding-agent` reports, and update `version` from
# packages/coding-agent/package.json at the new revision.
#
# Refresh the model catalog pin with:
#   curl -sSf 'https://pi.dev/api/models?types=chat,image,classifier' -D - -o catalog.json
# and set `modelCatalogRevision` to the `x-pi-model-catalog-revision`
# header's value, which `sha256sum catalog.json` must equal.
{
  version = "1.10.0-main.0f4cef67";
  rev = "0f4cef67ba340911232e75aa98f378e8e7238126";
  archiveHash = "sha256-HX03ocuccYY9TTltIXRxYTB8pP21kn7Biny49Fk3uwg=";
  modelCatalogRevision = "sha256-109c544c66d7ceeec93957d423b614d61b72d4973edd8f45ca67ebeb7c090fb3";
}
