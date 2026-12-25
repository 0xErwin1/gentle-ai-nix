# The Engram releases this flake can build, one entry per channel.
#
# Same shape as versions.nix, for the same reason: adding a release is one entry
# rather than another copy of the package expression.
#
# Refresh a hash with:
#   nix-prefetch-url --unpack https://github.com/Gentleman-Programming/engram/archive/<ref>.tar.gz
#   nix hash convert --hash-algo sha256 --to sri <hash>
{
  # The newest tagged release. Its Pi plugin is `gentle-engram@0.10.0`,
  # read from the release's own `plugin/pi/package.json`, not from npm's
  # `latest`: the plugin's own tags can run ahead of the core release.
  stable = {
    version = "3.9.0";
    rev = "v3.9.0";
    hash = "sha256-f08asWbGdlOtO9VxxOd/b+MqBnGjv44zGLxG1HbqdxQ=";
    vendorHash = "sha256-nWYwLLVns/KDBxvklj7YCHOBKLNAc7LvDHq4blkKA7g=";
  };

  # Tracks the tip of Engram's default branch the way versions.nix's beta tracks
  # Gentle AI's own: a pin is how a flake expresses a branch, and refreshing it
  # is what pulling main again would have done.
  #
  # Engram's Go binary and Pi plugin are paired at this revision: off stable
  # the plugin is built from the same source and linked into the rendered tree.
  #
  # The version carries the `-main.` prerelease tag so a build from here is
  # never mistaken for a release. This revision is 2 commits past the commit
  # the `v3.9.0` tag points at, and the plugin at this pin still reads that
  # release's `gentle-engram@0.10.0`.
  main = {
    version = "3.9.0-main.1d0a41d6";
    rev = "1d0a41d66a0c74658fb677c8064f1891cb1d7e12";
    hash = "sha256-Xx3/BZoglsD1njM0aPH68slRtAd85dZ9Uu9u1S136Ug=";
    vendorHash = "sha256-nWYwLLVns/KDBxvklj7YCHOBKLNAc7LvDHq4blkKA7g=";
  };
}
