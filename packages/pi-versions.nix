# The gentle-pi releases Pi can install for this flake's configuration, one
# entry per channel.
#
# Unlike versions.nix and engram-versions.nix this table names no derivation
# this flake builds for Pi's own install: gentle-pi is a harness plugin Pi
# installs itself, by running `pi install <source>` with a `source` this table
# supplies. `stable` names the exact npm release this flake supports, so it is
# installed through the same managed override as `main`. `main` names a
# revision on the canonical gentle-shell repository's main branch; its npm
# package identity remains gentle-pi. Pi's own git installer fetches it
# directly at activation -- no Nix hash is needed for that because Nix never
# touches the bytes, the same way `beta` in versions.nix needs no vendorHash of
# its own beyond what building requires.
#
# Each entry also carries the fields the one derivation this flake does build
# from this table needs: the standalone `gentle-shell` launcher
# (packages/gentle-shell.nix, selected by `providers.pi.launcher`), which is
# fetched from the repository archive (`rev` with `archiveHash`) and built with
# pnpm (`pnpmDepsHash` over the lockfile the repository ships). Those fields
# never reach Pi's installer; `source` is what it reads.
#
# Refresh main with:
#   git ls-remote https://github.com/Gentleman-Programming/gentle-shell main
#
# `stable` is npm's `gentle-pi@5.8.0`, which needs Node >= 22.19 and Pi >= 1.2.0.
# Pinning the npm source makes a switch
# converge on the release this flake tested, rather than whatever `latest`
# resolves to when Pi runs its installer. `rev` is the commit the `v5.8.0`
# tag peels to, which is where the launcher build comes from.
#
# `gentleAi` is the Gentle AI runtime the launcher build carries in its package
# root, the one the package's `postinstall` would download into
# `.gentle-ai/v<version>/` (pnpm runs with --ignore-scripts, so it never does).
# Its values are that revision's `INSTALLER_VERSION` and `GENTLE_AI_RELEASE_ASSETS`
# in `scripts/gentle-ai-installer.mjs`, keyed by Nix system: `asset` is the
# release archive name, `assetSha256` its hex digest (what fetchurl checks), and
# `binarySha256` the hex digest of the `gentle-ai` binary inside it. The
# launcher's resolver checks the binary against those three fields, so they must
# be copied verbatim. Refresh them together with `rev`:
#   curl -sL https://raw.githubusercontent.com/Gentleman-Programming/gentle-shell/<rev>/scripts/gentle-ai-installer.mjs \
#     | grep -E 'INSTALLER_VERSION =|asset\("'
let
  # Both channels pin the same installer version, so they share one table; a
  # channel whose revision moves `INSTALLER_VERSION` gets its own.

  gentleAi_5_6_0 = {
    version = "5.6.0";
    assets = {
      x86_64-linux = {
        asset = "gentle-ai_5.6.0_linux_amd64.tar.gz";
        assetSha256 = "58b072d10cb6f06309c65d653bd7d434adcc7ee30dd4f706d6e4ebb9c20a6376";
        binarySha256 = "ba1ed85f316980b3811eb0671c38236dfa8eaafe850d8a302320d09614ce2f10";
      };
      aarch64-linux = {
        asset = "gentle-ai_5.6.0_linux_arm64.tar.gz";
        assetSha256 = "e88cf1a120d4a41ff8c99796eeb4d2e8564e58969a358dd32d6c5fc3e03adbc3";
        binarySha256 = "c7dea8abc9ac13ec9216bd0e0a69759bd109d2b948dc382a26be581dd015b7c4";
      };
      x86_64-darwin = {
        asset = "gentle-ai_5.6.0_darwin_amd64.tar.gz";
        assetSha256 = "810efb9b37fa728bad9b4c7fccd9291595fc492d416e2b51e890b9fe10e62d41";
        binarySha256 = "75037e8b6640ec0487f76465e9d7e27d0e6ffd9712332b3b52019095d179fd14";
      };
      aarch64-darwin = {
        asset = "gentle-ai_5.6.0_darwin_arm64.tar.gz";
        assetSha256 = "0e69c833440e9a705014e8147464df6d6cbde38aaf9dc0ed879c6b32f64b971a";
        binarySha256 = "083690a367caa939dfd147afa3e1adbf503cb927111d77e9942e6fae9094708b";
      };
    };
  };

  gentleAi_5_5_1 = {
    version = "5.5.1";
    assets = {
      x86_64-linux = {
        asset = "gentle-ai_5.5.1_linux_amd64.tar.gz";
        assetSha256 = "b4197b0719cbfe5932defeee247be100c2d81794e52cc3a69a6fdbdb95737d6a";
        binarySha256 = "e24d533234569913500908a60c6523b6ce74eafeadb9ddd7eb771689d061a45c";
      };
      aarch64-linux = {
        asset = "gentle-ai_5.5.1_linux_arm64.tar.gz";
        assetSha256 = "20cb8578b3e88c418355530f1dc68028c422700d8e067f569e15e90a375a8fc7";
        binarySha256 = "9559ecae352f2d53c057a272ae50b58c4efefe355b03bc8579aa6c253a86278a";
      };
      x86_64-darwin = {
        asset = "gentle-ai_5.5.1_darwin_amd64.tar.gz";
        assetSha256 = "6fd4a83e4fd089c964aa3d9fe26a39dd51fd15ae756b06ef6016536d76756fc7";
        binarySha256 = "8befa19f20e5bfaf44a6d34e022bccddd45640d31e94962a28ff5fc83820d02c";
      };
      aarch64-darwin = {
        asset = "gentle-ai_5.5.1_darwin_arm64.tar.gz";
        assetSha256 = "7f4c8655693fa665d1f8a18b15a3d39a80f35731c33d22085ab13679847d9d01";
        binarySha256 = "c500b84485447cb5beed52a1419772b4e5de618bb89dd36e3940cefb9352abe2";
      };
    };
  };

  gentleAi_5_4_0 = {
    version = "5.4.0";
    assets = {
      x86_64-linux = {
        asset = "gentle-ai_5.4.0_linux_amd64.tar.gz";
        assetSha256 = "9130fcb2cc74e7b1e837edcbfe5f02783b2a3491641953765cb2e3a3e6f827b9";
        binarySha256 = "166c889eae25ebd198ea536813498f1b9c12844a8aa1a316db493f19cd02da6f";
      };
      aarch64-linux = {
        asset = "gentle-ai_5.4.0_linux_arm64.tar.gz";
        assetSha256 = "6adfd3f4e85d880389df70f5ec230519d222f5bde8d94947890f523264f81a58";
        binarySha256 = "473ea5e70af43e1c7f2b1d0aef7679a8fb1fe28c67a81fa0c1b70b8bb8f5836e";
      };
      x86_64-darwin = {
        asset = "gentle-ai_5.4.0_darwin_amd64.tar.gz";
        assetSha256 = "c2f0fdacfd59d7f862c99cb259aa2279fc10ff6f3115fd1b1dcc40548b89725a";
        binarySha256 = "d3454e50f10bd36ba762a604b5bf9b7cbe228a55b6238810592eff6784aa532e";
      };
      aarch64-darwin = {
        asset = "gentle-ai_5.4.0_darwin_arm64.tar.gz";
        assetSha256 = "81b135ca7d3e7b996f952e661e2135ada4ce4c281809c16ee9bab02d5ef46ef1";
        binarySha256 = "2e1ebf87fd2f2301858bd37320decb69a3e49381e913cd6b5588d133664ace90";
      };
    };
  };

  gentleAi_5_3_1 = {
    version = "5.3.1";
    assets = {
      x86_64-linux = {
        asset = "gentle-ai_5.3.1_linux_amd64.tar.gz";
        assetSha256 = "b4d412669a9f25526ee0233970b1a3633c0d22591ab6652612e29fa50a3c7aba";
        binarySha256 = "9e0116468273c5ca958b8b54b2194dd0e9ceaf0953c8db772242c53b93ff6a22";
      };
      aarch64-linux = {
        asset = "gentle-ai_5.3.1_linux_arm64.tar.gz";
        assetSha256 = "3199f51c58396e1b8ecb2886730d6747abaa9346b56bc7021331bafc6018c2d2";
        binarySha256 = "999eb941f08b2ee5e5de1fa7be4981bc3e12699914cae47e3756dfb77e2bbcda";
      };
      x86_64-darwin = {
        asset = "gentle-ai_5.3.1_darwin_amd64.tar.gz";
        assetSha256 = "5999a90382a088177bec0add4141db71f324ad49fe477357728a949def041571";
        binarySha256 = "93e3cd83ad04f9b9dce780fad40a51c190c06ed0c38d8a96dd4a8b7de8cdaa6f";
      };
      aarch64-darwin = {
        asset = "gentle-ai_5.3.1_darwin_arm64.tar.gz";
        assetSha256 = "6adf1b7fe8c077cd080581b42272e987effe63644e258c1057482c8912b7f49c";
        binarySha256 = "b82e0cf446d36df49494c9b850dfc6bff0be8a2ddd093d49b597a6badd445beb";
      };
    };
  };

  gentleAi_5_3_0 = {
    version = "5.3.0";
    assets = {
      x86_64-linux = {
        asset = "gentle-ai_5.3.0_linux_amd64.tar.gz";
        assetSha256 = "d17f34087857b7108f5aec027a25f6e663956a111f22a0cdf243d8d4b68a2c5b";
        binarySha256 = "4ad357fea8283b7c1d367e9244df77e0d8bcbd0918fce76a65456db69654feb0";
      };
      aarch64-linux = {
        asset = "gentle-ai_5.3.0_linux_arm64.tar.gz";
        assetSha256 = "e0f0de9048233432bde415d22b4401d358559d88ee6f39892b7450813d0c078f";
        binarySha256 = "dd0ac324cb21d9c18d223e54af5657569138b420fb8bdc5abbd61a238e885d6d";
      };
      x86_64-darwin = {
        asset = "gentle-ai_5.3.0_darwin_amd64.tar.gz";
        assetSha256 = "09127db4a4bdf2612b63f2b68989c8e3eaacd81e74c787a72f245cbb2cd384ab";
        binarySha256 = "ae7614f15a862bf748d910ae5cfcf83014907245a112d0c224fc27491afa4a70";
      };
      aarch64-darwin = {
        asset = "gentle-ai_5.3.0_darwin_arm64.tar.gz";
        assetSha256 = "168cfb5bc825bf8e39a32f8fb8f85dfdb405fa2b853f9e8fb0ebc4eed4d67fbb";
        binarySha256 = "ba53ac5f712ec9729c47ce0b788575d8209e54d8fa06fcfc8579366b3d6798ef";
      };
    };
  };

  gentleAi_4_6_0 = {
    version = "4.6.0";
    assets = {
      x86_64-linux = {
        asset = "gentle-ai_4.6.0_linux_amd64.tar.gz";
        assetSha256 = "c645e8551f6e3f79831b142a6b087795dc3217e02e9dafb5b701dc4373b33e7d";
        binarySha256 = "dc649e16c395390d42735fb0230b1a5df4269298fe8f3f14cdb3166ba1af1308";
      };
      aarch64-linux = {
        asset = "gentle-ai_4.6.0_linux_arm64.tar.gz";
        assetSha256 = "ab5a2f55ff41281bc41baea2ec730dcb05e8f55f3a9eea201c001693be490d32";
        binarySha256 = "d02602ce98759cc3a0f7896557a729b3bf1a60c458e757ff09d8de34d4b93589";
      };
      x86_64-darwin = {
        asset = "gentle-ai_4.6.0_darwin_amd64.tar.gz";
        assetSha256 = "57cbb8e91fe80268b64eeeba9d1f3b8645d3a36db262cbf3220143a594bf214b";
        binarySha256 = "be1cb74d7e0b647d2e175c1aca71d5feb792130e4dabca465f37dabb13c3324e";
      };
      aarch64-darwin = {
        asset = "gentle-ai_4.6.0_darwin_arm64.tar.gz";
        assetSha256 = "7e939ef7593b84e52ea8c563064c0ed0fdb228fc1b6378fa0c09676695c72aac";
        binarySha256 = "3c60ec6acd063245b85a9778ad670782c0dc65eae374f671bf160092cbb78e64";
      };
    };
  };

  gentleAi_5_2_0 = {
    version = "5.2.0";
    assets = {
      x86_64-linux = {
        asset = "gentle-ai_5.2.0_linux_amd64.tar.gz";
        assetSha256 = "da6615388351f0ace4086dd02b330eada49e1e8bbc544ffcab8243ecff51d7c0";
        binarySha256 = "df026d27dd354d8622a6ce247775bd779610390d13f3efabf7d2549920c96e00";
      };
      aarch64-linux = {
        asset = "gentle-ai_5.2.0_linux_arm64.tar.gz";
        assetSha256 = "e2f23c7e2321cc4f137b3d26991ee22d7c9a0856911ab0195eb737e038c87005";
        binarySha256 = "c9b345c04971f78b98991829e5237f528cea84dafbb916e6a64860616b425bbe";
      };
      x86_64-darwin = {
        asset = "gentle-ai_5.2.0_darwin_amd64.tar.gz";
        assetSha256 = "28874026c9248c0e0568ec9e1bb80f00e11cf1cec84d196173ef9807f54d4038";
        binarySha256 = "e6304d53a7ef45829bf7688a819747d36d116057e267abe167081146b440d6a9";
      };
      aarch64-darwin = {
        asset = "gentle-ai_5.2.0_darwin_arm64.tar.gz";
        assetSha256 = "76ba7a3b1a06a772d25248951ff614e2eeffac4fe4d063a2e449d98161462b07";
        binarySha256 = "500760af4dbcb3a11656c2e50596722195599b6c16f7526519f94c31240278bd";
      };
    };
  };

  gentleAi_5_1_0 = {
    version = "5.1.0";
    assets = {
      x86_64-linux = {
        asset = "gentle-ai_5.1.0_linux_amd64.tar.gz";
        assetSha256 = "a34b845ac4df7f3a120b53d7f3f8a783af3108036232c93ef80708cdd4be73f5";
        binarySha256 = "66fa5e3c586619abf0a41c04727c4675ab99068f355d4f5d5eec75e1c34a0b17";
      };
      aarch64-linux = {
        asset = "gentle-ai_5.1.0_linux_arm64.tar.gz";
        assetSha256 = "596fc5bb0846c75fd94eb8e9a10cab5a297dfb3f46ee1c643ed455e09143e122";
        binarySha256 = "8ffa92180c14d62818de1ae3cdbf0a219b2a7bae52d2c144468f7187ced50e2f";
      };
      x86_64-darwin = {
        asset = "gentle-ai_5.1.0_darwin_amd64.tar.gz";
        assetSha256 = "7c673126a79b98475c96358da5a77664dc6d690bfc5766420d45ffe1c5ad5486";
        binarySha256 = "aa2eed8b872df54c64db3a32e8ea0412c9d5a6268ea5609c2a9c9f1a023e1b88";
      };
      aarch64-darwin = {
        asset = "gentle-ai_5.1.0_darwin_arm64.tar.gz";
        assetSha256 = "f9435841b47dd265904377c64832d5a26646b93a0f703e438a43aa14a8f2b6a1";
        binarySha256 = "878e66eb4d0c625025e78681fe6c3a043a59064bf5d2e988dbb1372fb7fd08be";
      };
    };
  };
in
{
  stable = {
    source = "npm:gentle-pi@5.8.0";

    version = "5.8.0";
    rev = "718cf68a7897b70eeccbc01a5b3db4e12db2e5ae";
    archiveHash = "sha256-xWJE/lsKQv/SCn8F5z9tLN8v6P2rB6AJYQHZct3ueco=";
    pnpmDepsHash = "sha256-JQ54t4DfAsJCHubhchhceVZQlCHmcfUrI/BfIsIRBmI=";
    gentleAi = gentleAi_5_6_0;
  };

  # Tracks gentle-shell's main the same way versions.nix's beta channel tracks
  # Gentle AI's own: a pin is how a flake expresses a branch, and refreshing
  # it is what letting Pi install the tip of main again would have done.
  #
  # This revision is the tip of gentle-shell's `main`, 6 commits past the
  # commit the `v5.8.0` tag peels to; `package.json` there reads `5.8.0`,
  # the release `stable` above names on npm. The `-main.` prerelease label keeps a build
  # from here from being mistaken for that published release.
  #
  # The plugin installs Gentle AI v5.6.0 through `INSTALLER_VERSION` in
  # `scripts/gentle-ai-installer.mjs`. That matches this flake's stable channel;
  # selecting the separately pinned beta channel does not change the plugin's
  # installer target.
  main = {
    version = "5.8.0-main.d2c64e09";
    rev = "d2c64e09ed7120fdfaff21657db84946b9015c3c";
    archiveHash = "sha256-PqYMZINnqT2kS4hEvzIHbaOurX+IXqtKro8ViJySs/0=";
    pnpmDepsHash = "sha256-JQ54t4DfAsJCHubhchhceVZQlCHmcfUrI/BfIsIRBmI=";
    gentleAi = gentleAi_5_6_0;
  };
}
