# The Engram releases this flake can build, one entry per channel.
#
# Same shape as versions.nix, for the same reason: adding a release is one entry
# rather than another copy of the package expression.
#
# Refresh a hash with:
#   nix-prefetch-url --unpack https://github.com/Gentleman-Programming/engram/archive/<ref>.tar.gz
#   nix hash convert --hash-algo sha256 --to sri <hash>
{
  # The newest tagged release. Its Pi plugin is `gentle-engram@0.8.0`,
  # the exact npm version the module pins for this channel. The pair is read
  # from the release's own `plugin/pi/package.json`, not from npm's `latest`:
  # the plugin's own tags can run ahead of the core release.
  stable = {
    version = "3.7.2";
    rev = "v3.7.2";
    hash = "sha256-8vychLARVy7Ry+7hXx+NxnUR0KIUC5nJA+1XFduDB/M=";
    vendorHash = "sha256-uNoFAUJfu3SFU9OqT1AJvHKKN6t6oPo6nC6GEbYhYJs=";
  };

  # Tracks the tip of Engram's default branch the way versions.nix's beta tracks
  # Gentle AI's own: a pin is how a flake expresses a branch, and refreshing it
  # is what pulling main again would have done.
  #
  # Engram's Go binary and Pi plugin are paired at this revision: off stable
  # the plugin is built from the same source and linked into the rendered tree.
  #
  # The version carries the `-main.` prerelease tag so a build from here is
  # never mistaken for a release. This revision sits past the `v3.7.2` tag and
  # carries the same `gentle-engram@0.8.0` plugin the release ships, so the two
  # channels differ in provenance, not in the plugin they install.
  main = {
    version = "3.7.2-main.41210394";
    rev = "41210394cc4edef9e92569554d94fc424addb025";
    hash = "sha256-Oc9AQ6OZ8lLy8bYqckwcCos8OfrYezY7NrqOfjOMfqA=";
    vendorHash = "sha256-m1KLwsk1Ox+6cbvTxL1eqDaJe3obV/tWT7pEYv62B/4=";
  };
}
