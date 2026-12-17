{
  description = "Declarative Gentle AI integration for OpenCode and Home Manager";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    inputs@{
      self,
      nixpkgs,
      home-manager,
    }:
    let
      systems = [
        "aarch64-darwin"
        "aarch64-linux"
        "x86_64-darwin"
        "x86_64-linux"
      ];
      forAllSystems = nixpkgs.lib.genAttrs systems;
    in
    {
      packages = forAllSystems (
        system:
        let
          pkgs = import nixpkgs { inherit system; };
          releases = import ./packages/versions.nix;
          engramReleases = import ./packages/engram-versions.nix;
          codegraphReleases = import ./packages/codegraph-versions.nix;
          gentleDotReleases = import ./packages/gentle-dot-versions.nix;
          gentleAiFor = release: pkgs.callPackage ./packages/gentle-ai.nix { inherit release; };
          engramFor = release: pkgs.callPackage ./packages/engram.nix { inherit release; };

          gentle-ai = gentleAiFor releases.contract;
          engram = engramFor engramReleases.stable;
          codegraph = pkgs.callPackage ./packages/codegraph.nix { release = codegraphReleases.stable; };
          gentle-nix = pkgs.callPackage ./packages/gentle-nix.nix { };
          gentlePiReleases = import ./packages/pi-versions.nix;
          pi-coding-agent = pkgs.callPackage ./packages/pi-coding-agent.nix { };
          gentleShellFor =
            release:
            pkgs.callPackage ./packages/gentle-shell.nix {
              inherit release;
              pi = pi-coding-agent;
            };
          gentleDotDaemon = pkgs.callPackage ./packages/gentle-dot-daemon.nix {
            release = gentleDotReleases.main;
          };
        in
        {
          inherit
            gentle-ai
            engram
            codegraph
            gentle-nix
            pi-coding-agent
            ;
          default = gentle-ai;

          # One package per release channel, so `programs.gentle-ai.package` can
          # take any of them and `nix run` can reach them by name.
          gentle-ai-stable = gentleAiFor releases.stable;
          gentle-ai-beta = gentleAiFor releases.beta;

          # Engram's branch channel, selectable and never the default: a
          # tagged release is what an installation should target, and main is
          # where the plugin line moves ahead of the last tag.
          engram-main = engramFor engramReleases.main;

          # Engram's Pi plugin, built from the same main revision as
          # engram-main, for Pi to install by local path when `engramRelease`
          # moves off stable.
          gentle-engram-pi = pkgs.callPackage ./packages/gentle-engram-pi.nix {
            release = engramReleases.main;
          };

          # The standalone gentle-shell launcher, built from the stable
          # channel's revision. `providers.pi.launcher.package` defaults to a
          # build of whichever channel that option selects; this attribute is
          # the name `nix build` can reach it by. Both run the packaged Pi
          # (pi-coding-agent) rather than the peer their lockfile pins.
          gentle-shell = gentleShellFor gentlePiReleases.stable;
          gentle-shell-main = gentleShellFor gentlePiReleases.main;

          # Gentle Shell Desktop: the published GPUI/WebKitGTK window, packaged
          # from upstream's release archive because it is a prebuilt binary
          # rather than a tree this flake could compile. x86_64-linux only.
          gentle-shell-gpui = pkgs.callPackage ./packages/gentle-shell-gpui.nix { };

          # The Mermaid renderer the desktop's SET UP panel would download, so a
          # declarative install can provide it instead. x86_64-linux only.
          gentle-shell-merman = pkgs.callPackage ./packages/gentle-shell-merman.nix { };

          # Gentle Shell Desktop compiled from its default branch, for anyone who
          # wants the tip before a release carries it. x86_64-linux only.
          gentle-shell-gpui-main = pkgs.callPackage ./packages/gentle-shell-gpui-main.nix { };

          # Gentle Dot's daemon: the Node process that supervises a Gentle Shell
          # engine (`--mode rpc`) and serves the assistant's web UI, packaged from
          # the pinned main revision (packages/gentle-dot-versions.nix).
          # x86_64-linux only: the gentle-ai runtime asset the pin carries is
          # x86_64-linux.
          gentle-dot-daemon = gentleDotDaemon;

          # Gentle Dot's Tauri desktop app: the rose, the panel, the shortcut and
          # the tray, started on the daemon package above through upstream's
          # external-daemon variables. x86_64-linux only (its sherpa-onnx voice
          # libraries are pinned for x86_64-linux).
          gentle-dot-desktop = pkgs.callPackage ./packages/gentle-dot-desktop.nix {
            release = gentleDotReleases.main;
            daemon = gentleDotDaemon;
          };

          # Reference documentation for every option this module declares.
          # Regenerate the committed copy with:
          #   nix build .#options-doc && cp result docs/options.md
          options-doc = import ./docs/options.nix {
            inherit pkgs;
            module = self.homeManagerModules.default;
          };
        }
      );

      # The constructors a consumer's model assignments are written with.
      # Pure and provider-agnostic: the ids are whichever ones a machine
      # actually has installed, so only the constructors are shared.
      lib = {
        models = import ./lib/models.nix { inherit (nixpkgs) lib; };
      };

      homeManagerModules.default = import ./modules/home-manager.nix;

      checks = forAllSystems (
        system:
        let
          pkgs = import nixpkgs { inherit system; };
        in
        import ./checks {
          inherit
            home-manager
            pkgs
            self
            system
            ;
        }
      );

      # Generated documentation is excluded: it is rendered by nixosOptionsDoc,
      # so reformatting it only makes the committed copy differ from a fresh
      # render, which is exactly what the options-doc check exists to catch.
      formatter = forAllSystems (
        system:
        let
          pkgs = nixpkgs.legacyPackages.${system};
        in
        pkgs.writeShellApplication {
          name = "gentle-ai-nix-fmt";
          text = ''exec ${nixpkgs.lib.getExe pkgs.nixfmt-tree} --excludes docs/options.md "$@"'';
        }
      );
    };
}
