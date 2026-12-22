# The Pi runtime the gentle-shell launcher runs, built by
# packages/pi-coding-agent.nix from the published npm tarball.
#
# The launcher would otherwise run the @earendil-works/pi-coding-agent peer
# its pnpm lockfile pins. Up to gentle-shell 4.4.0 that was 1.2.0, which
# delivers `session_start` to extensions loaded after gentle-pi seconds late,
# so the launcher is pointed at this Pi instead, through GENTLE_SHELL_PI.
# gentle-shell's own lockfile still pins 1.8.0 while this flake builds 1.11.0, so
# the launcher runs the newer runtime this flake ships rather than its peer --
# the runtime is resolved by the launcher rather than by the package's peer, and
# the launcher check proves it resolves and reports this exact version.
#
# The tarball ships no lockfile, so one is generated and committed beside the
# derivation (packages/pi-coding-agent/package-lock.json). Refresh with:
#   curl -sSfLO https://registry.npmjs.org/@earendil-works/pi-coding-agent/-/pi-coding-agent-<version>.tgz
#   nix hash file --sri pi-coding-agent-<version>.tgz                       # hash
#   tar -xzf pi-coding-agent-<version>.tgz && cd package
#   npm install --package-lock-only --ignore-scripts                        # with Node >= 22.19
#   cp package-lock.json <repo>/packages/pi-coding-agent/package-lock.json
# then build `.#pi-coding-agent` with `npmDepsHash = lib.fakeHash` and take
# the hash the mismatch reports.
{
  version = "1.11.0";
  url = "https://registry.npmjs.org/@earendil-works/pi-coding-agent/-/pi-coding-agent-1.11.0.tgz";
  hash = "sha256-qNamhK9MZ0Ta/BKnKljoWqGIU09U3uTbA6J346niY44=";
  npmDepsHash = "sha256-Wb0jWCkl+zmxUgVQykCq9wUUeiZamLCHnyaNsKpBQvw=";
}
