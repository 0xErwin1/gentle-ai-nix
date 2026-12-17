# The Engram releases this flake can build, one entry per channel.
#
# Same shape as versions.nix, for the same reason: adding a release is one entry
# rather than another copy of the package expression.
#
# Refresh a hash with:
#   nix-prefetch-url --unpack https://github.com/Gentleman-Programming/engram/archive/<ref>.tar.gz
#   nix hash convert --hash-algo sha256 --to sri <hash>
{
  # The newest tagged release. Its Pi plugin is `gentle-engram@0.9.0`,
  # read from the release's own `plugin/pi/package.json`, not from npm's
  # `latest`: the plugin's own tags can run ahead of the core release.
  stable = {
    version = "3.8.0";
    rev = "v3.8.0";
    hash = "sha256-Zr/5NEMMXgpwVTosjTBnyyEoa61tn8JAj4BJc5x9dHY=";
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
  # never mistaken for a release. This revision is the commit the `v3.8.0`
  # tag points at, so both channels build the same tree this round and carry
  # the release's `gentle-engram@0.9.0` plugin; main moves on from here once
  # the next release is cut.
  main = {
    version = "3.8.0-main.f575a0bb";
    rev = "f575a0bbf96fb61a01fa94e8f59642d67cdc544c";
    hash = "sha256-Zr/5NEMMXgpwVTosjTBnyyEoa61tn8JAj4BJc5x9dHY=";
    vendorHash = "sha256-nWYwLLVns/KDBxvklj7YCHOBKLNAc7LvDHq4blkKA7g=";
  };
}
