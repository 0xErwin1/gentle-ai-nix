{
  home-manager,
  pkgs,
  self,
  system,
}:

let
  lib = pkgs.lib;
  module = self.homeManagerModules.default;
  gentleShellMainSource = "git:github.com/Gentleman-Programming/gentle-shell@af5ed50cd503e45fa698c6a75277db7125907415";

  evaluate =
    extraModules:
    home-manager.lib.homeManagerConfiguration {
      inherit pkgs;
      modules = [
        module
        {
          home.username = "test-user";
          home.homeDirectory = "/home/test-user";
          home.stateVersion = "26.05";
        }
      ]
      ++ extraModules;
    };

  accepted = modules: (builtins.tryEval (evaluate modules).activationPackage.drvPath).success;
  rejected = modules: !(accepted modules);

  minimal = {
    programs.gentle-ai = {
      enable = true;
      providers.opencode.enable = true;
    };
  };

  configured = evaluate [
    {
      programs.gentle-ai = {
        enable = true;

        providers = {
          opencode.enable = true;
          claude-code.enable = true;
        };

        components = {
          skills.enable = true;
          persona.enable = true;
        };

        persona = "neutral";
        sdd.mode = "single";

        roles = {
          orchestrator = {
            renderedName = "check-orchestrator";
            mode = "primary";
            references = [ "apply" ];
            description = "Coordinates";
            prompt = "You coordinate.";
          };
          apply = {
            renderedName = "check-apply";
            mode = "subagent";
          };
        };

        extraFiles = {
          ".config/opencode/skills/check-own/SKILL.md".text = "OWN-SKILL";
          ".claude/agents/check-apply.md".text = "OVERRIDDEN";

          check-registered-hook = {
            target = ".claude/settings.json";
            mode = "merge";
            unionLists = [ "hooks.SessionStart" ];
            text = builtins.toJSON {
              hooks.SessionStart = [ { command = "check-registered-hook"; } ];
              checkOwnKey = "OWN-SETTING";
            };
          };
        };
      };
    }
  ];

  rendered = configured.config.programs.gentle-ai.rendered;

  # Reading the rendered tree is what proves the flake asks Gentle AI for the
  # answer instead of reconstructing it. These assertions name only what the
  # document declared, never a path this flake decided on its own.
  treeCheck =
    name: script:
    pkgs.runCommandLocal "gentle-ai-check-${name}" { inherit rendered; } ''
      set -euo pipefail
      ${script}
      touch "$out"
    '';
in
{
  # Home Manager must accept the module and project the rendered tree without
  # colliding with anything else it links.
  moduleEvaluates = treeCheck "module-evaluates" ''
    test -n "${(evaluate [ minimal ]).activationPackage}"
  '';

  # A document naming no client configures nothing, which is a mistake worth a
  # message rather than an empty successful activation. The accepted case is
  # asserted alongside it, because a check that only ever sees rejection would
  # also pass if nothing evaluated at all.
  noAgentsRejected = treeCheck "no-agents-rejected" ''
    ${lib.optionalString (!(rejected [ { programs.gentle-ai.enable = true; } ])) ''
      echo "a document naming no client was accepted" >&2
      exit 1
    ''}
    ${lib.optionalString (!(accepted [ minimal ])) ''
      echo "a document naming a client was rejected" >&2
      exit 1
    ''}
  '';

  # A provider outside opencode/pi declaring profiles used to be a Nix-level
  # mistake this module named itself. That knowledge now lives in the
  # renderer, which reports it as a diagnostic instead, so the same document
  # must evaluate here: whether it is accepted is the renderer's call, made
  # against the immutable trees at render time, not this module's at eval
  # time.
  misplacedProfilesNoLongerRejectedAtEval =
    pkgs.runCommandLocal "gentle-ai-check-misplaced-profiles-not-rejected-at-eval" { }
      ''
        set -euo pipefail
        ${lib.optionalString
          (
            !(accepted [
              {
                programs.gentle-ai = {
                  enable = true;
                  providers.claude-code = {
                    enable = true;
                    profiles.cheap.orchestrator = {
                      provider = "anthropic";
                      model = "claude-haiku";
                    };
                  };
                };
              }
            ])
          )
          ''
            echo "a provider declaring profiles outside opencode/pi was rejected at Nix eval" >&2
            exit 1
          ''
        }
        touch "$out"
      '';

  # The nested providers.<id> block is the wire shape the renderer now decodes,
  # and the fields it replaced must not still reach the document: a stale
  # flat field surviving here would mean two documents disagree about what the
  # contract accepts.
  providersDocumentShape =
    let
      # A shared fixture applied to every client, so a stale top-level key any
      # old emission path used to fire through is asserted absent regardless of
      # which client used to carry it, not just the one this check happens to
      # enable.
      commonFields = {
        models.orchestrator.model = "anthropic/claude-haiku";
        modelPreset = "economy";
        skills = [ "go-testing" ];
        mcpServers.atlas.command = "atlas";
      };
      shapeConfiguration = evaluate [
        {
          programs.gentle-ai = {
            enable = true;
            providers = lib.genAttrs [ "opencode" "claude-code" "kiro-ide" "codex" "pi" ] (
              name:
              {
                enable = true;
              }
              // commonFields
              // lib.optionalAttrs (name == "opencode") {
                profiles.cheap.orchestrator = {
                  provider = "anthropic";
                  model = "claude-haiku";
                };
                profileStrategy = "generated-multi";
                activeProfile = "cheap";
              }
              // lib.optionalAttrs (name == "pi") {
                modelFamily = "codex";
                profiles.cheap.orchestrator = {
                  provider = "anthropic";
                  model = "claude-haiku";
                };
                activeProfile = "cheap";
              }
            );
            backgroundSubagents = {
              opencode = "on";
              pi = "on";
            };
          };
        }
      ];
      document = shapeConfiguration.config.programs.gentle-ai.document;
      pi = document.selection.providers.pi;
      opencode = document.selection.providers.opencode;
      removedTopLevelKeys = [
        "piModelAssignments"
        "claudeModelAssignments"
        "kiroModelAssignments"
        "codexModelAssignments"
        "modelAssignments"
        "piModelFamily"
        "modelPresets"
        "skillAssignments"
        "mcpServerAssignments"
        "sddProfileStrategy"
        "backgroundIntent"
        "piBackgroundIntent"
        "profiles"
        "permissions"
        "skillExclusions"
      ];
      # `models`, `profiles`, `activeProfile`, `modelFamily` and
      # `modelPreset` are gentle-pi's own routing and profile store, not a
      # Gentle AI feature, so `gentle-nix pi routing` writes them straight
      # into the rendered tree instead of the document -- see
      # piRoutingSpecBody in modules/home-manager.nix. A stale one of these
      # still reaching selection.providers.pi would mean the document is
      # carrying a field only gentle-nix reads now.
      # `mcpServers` is added to every removed set below: wiring a
      # user-declared MCP server is not something Gentle AI does
      # imperatively either, so `gentle-nix mcp` writes it straight into
      # the rendered tree instead of the document -- see mcpSpecBody in
      # modules/home-manager.nix. A stale `mcpServers` still reaching the
      # document, at the top level or under any provider, would mean the
      # document is carrying a field only gentle-nix reads now.
      # `skills` is added to every removed set below alongside `mcpServers`,
      # for the same reason: `providers.<id>.skills` is not something the
      # document itself can express per client (its own `skills` field is
      # one flat list shared by every client) -- `gentle-nix skills` prunes
      # each client's own directory to the resolved set instead of the
      # document carrying it -- see skillsSpecBody in
      # modules/home-manager.nix. A stale `skills` still reaching the
      # document under any provider would mean the document is carrying a
      # field only gentle-nix reads now.
      removedPiKeys = [
        "models"
        "profiles"
        "activeProfile"
        "modelFamily"
        "modelPreset"
        "mcpServers"
        "skills"
      ];
    in
    assert pi.backgroundIntent == "on";
    assert lib.all (key: !(pi ? ${key})) removedPiKeys;
    assert opencode.profileStrategy == "generated-multi";
    assert opencode.backgroundIntent == "on";
    assert !(opencode ? mcpServers);
    assert !(opencode ? skills);
    assert lib.all (key: !(document.selection ? ${key})) removedTopLevelKeys;
    assert !(document.selection ? mcpServers);
    # commonFields sets only a per-provider `skills` override, never the
    # flat option, so `skills` must stay out of the document entirely.
    assert !(document.selection ? skills);
    pkgs.runCommandLocal "gentle-ai-check-providers-document-shape" { } ''touch "$out"'';

  # The two channel options choose Pi install-source overrides, never
  # document entries. Stable and main both override gentle-pi, and both
  # channels override the Engram plugin -- on stable with the npm version the
  # release ships, off stable with the plugin built from the same revision as
  # the binary. The paired configurations below assert the document remains
  # free of `packages` in either case.
  # `providers.pi.packages` and the plugin channels no longer travel through
  # the document at all -- they are gentle-nix's own `--override`/`--extra`
  # arguments to `gentle-nix provision` (see piCombinedPackages,
  # piProvisionOverrides, piProvisionExtra in modules/home-manager.nix) -- so
  # this asserts the document never carries `packages` under any provider,
  # and that the module still computes the right overrides for
  # `gentle-nix provision` to rewrite Pi's fixed sequence with.
  piPackagesDocumentShape =
    let
      configurationFor =
        overrides:
        evaluate [
          {
            programs.gentle-ai = lib.recursiveUpdate {
              enable = true;
              providers.pi.enable = true;
            } overrides;
          }
        ];

      defaultConfiguration = configurationFor { };
      overriddenConfiguration = configurationFor {
        providers.pi.release = "main";
        components.engram.release = "main";
      };
      # Pi's Engram channel defaults to main, so the stable 0.10.0 npm pin
      # is only observable from a configuration that does not enable Pi.
      nonPiConfiguration = evaluate [
        {
          programs.gentle-ai = {
            enable = true;
            providers.opencode.enable = true;
          };
        }
      ];

      defaultDocument = defaultConfiguration.config.programs.gentle-ai.document;
      overriddenDocument = overriddenConfiguration.config.programs.gentle-ai.document;
      defaultOverrides = defaultConfiguration.config.programs.gentle-ai.piProvisionOverrides;
      overriddenOverrides = overriddenConfiguration.config.programs.gentle-ai.piProvisionOverrides;
      nonPiOverrides = nonPiConfiguration.config.programs.gentle-ai.piProvisionOverrides;
    in
    assert !(lib.hasAttrByPath [ "providers" "pi" "packages" ] defaultDocument.selection);
    assert !(lib.hasAttrByPath [ "providers" "pi" "packages" ] overriddenDocument.selection);
    assert defaultOverrides.gentle-pi == "npm:gentle-pi@5.8.0";
    # Pi enabled defaults the Engram channel to main, so the override is
    # the stable home path the native plugin is linked into, never a store
    # path or npm's moving `latest`.
    assert defaultOverrides.gentle-engram == "/home/test-user/.pi/gentle-ai/plugins/gentle-engram";
    # Without Pi the channel keeps its stable default, and with it the
    # exact npm pin the stable release ships -- never `latest`.
    assert nonPiOverrides.gentle-engram == "npm:gentle-engram@0.10.0";
    assert overriddenOverrides.gentle-pi == gentleShellMainSource;
    # A store path here would change identity on every rebuild and leave Pi
    # holding two entries for the same plugin, so the source Pi is given is
    # the stable path the plugin is linked into the home directory at, never
    # the store path underneath it.
    assert overriddenOverrides.gentle-engram == "/home/test-user/.pi/gentle-ai/plugins/gentle-engram";
    pkgs.runCommandLocal "gentle-ai-check-pi-packages-document-shape" { } ''touch "$out"'';

  # Pi 0.99 serves MCP from its native mcp.json, and since
  # gentle-engram@0.2.0 even the stable npm plugin serves that transport:
  # enabling Pi must default the Engram channel to main without touching
  # non-Pi installations, and naming `stable` explicitly stays an accepted
  # choice alongside an explicit `main` on a non-Pi installation.
  piEngramChannelDefaultsFollowPi =
    let
      # The component is enabled explicitly here: the channel default has to
      # survive an operator turning Engram on, not only an untouched component.
      piConfiguration = evaluate [
        {
          programs.gentle-ai = {
            enable = true;
            providers.pi.enable = true;
            components.engram.enable = true;
          };
        }
      ];
      nonPiConfiguration = evaluate [
        {
          programs.gentle-ai = {
            enable = true;
            providers.opencode.enable = true;
          };
        }
      ];
    in
    assert piConfiguration.config.programs.gentle-ai.components.engram.release == "main";
    assert nonPiConfiguration.config.programs.gentle-ai.components.engram.release == "stable";
    # gentle-engram@0.10.0, the plugin the stable release ships, serves Pi's
    # native `.pi/agent/mcp.json` itself, so naming `stable` while Pi is
    # enabled is an operator choice the module accepts rather than refuses.
    assert accepted [
      {
        programs.gentle-ai = {
          enable = true;
          providers.pi.enable = true;
          components.engram.release = "stable";
        };
      }
    ];
    # An explicit `main` on a non-Pi installation is still a choice the
    # operator can make.
    assert accepted [
      {
        programs.gentle-ai = {
          enable = true;
          providers.opencode.enable = true;
          components.engram.release = "main";
        };
      }
    ];
    pkgs.runCommandLocal "gentle-ai-check-pi-engram-channel-defaults-follow-pi" { } ''touch "$out"'';

  # A repository rename changes the source-derived package name, so the
  # generic `package` rule cannot retire a former gentle-pi Git source once
  # main moves to gentle-shell. The migration must be rendered as a guarded
  # Git rule, and the stable transition must separately retire canonical
  # gentle-shell only after its pinned npm replacement is present.
  piLegacyGitMigrationRulesAreRendered =
    let
      configurationFor =
        release:
        evaluate [
          {
            programs.gentle-ai = {
              enable = true;
              providers.pi = {
                enable = true;
                provisionPackages = true;
                release = release;
              };
            };
          }
        ];
      mainActivation = (configurationFor "main").config.home.activationPackage;
      stableActivation = (configurationFor "stable").config.home.activationPackage;
    in
    pkgs.runCommandLocal "gentle-ai-check-pi-legacy-git-migration-rules"
      { inherit mainActivation stableActivation; }
      ''
        set -euo pipefail

        grep -qF '"name":"gentle-pi","type":"git","wanted":"${gentleShellMainSource}"' "$mainActivation/activate" || {
          echo "main did not render the guarded legacy gentle-pi Git migration rule" >&2
          exit 1
        }
        grep -qF '"name":"gentle-shell","type":"git","wanted":"npm:gentle-pi@5.8.0"' "$stableActivation/activate" || {
          echo "stable did not render the guarded canonical gentle-shell Git retirement rule" >&2
          exit 1
        }

        touch "$out"
      '';

  # piPackagesDocumentShape only proves the document carries the right
  # sources; this proves the renderer actually substitutes them into what Pi
  # is told to run, against the real `gentle-ai config render`, the same way
  # rendererSurfacesUnsupportedProviderMistakes exercises the renderer rather
  # than reconstructing its behaviour here.
  # Renders the document (now without `packages`) through the real
  # `gentle-ai config render`, then runs the module-computed
  # `--override`/`--extra` arguments through the real `gentle-nix provision
  # --print` against that manifest, and checks the exact same final command
  # lines piPackagesRenderThrough always has -- proving the split between
  # "in the document" and "in gentle-nix" produces an identical result.
  piPackagesRenderThrough =
    let
      gentleAi = (evaluate [ minimal ]).config.programs.gentle-ai.package;
      gentleNixPackage = self.packages.${system}.gentle-nix;

      configurationFor =
        overrides:
        evaluate [
          {
            programs.gentle-ai = lib.recursiveUpdate {
              enable = true;
              providers.pi.enable = true;
            } overrides;
          }
        ];

      defaultConfiguration = configurationFor { };
      overriddenConfiguration = configurationFor {
        providers.pi.release = "main";
        components.engram.release = "main";
      };

      defaultDocument = defaultConfiguration.config.programs.gentle-ai.document;
      overriddenDocument = overriddenConfiguration.config.programs.gentle-ai.document;
      defaultOverrides = defaultConfiguration.config.programs.gentle-ai.piProvisionOverrides;
      overriddenOverrides = overriddenConfiguration.config.programs.gentle-ai.piProvisionOverrides;

      gentleEngramPiPath = overriddenOverrides.gentle-engram;
      defaultEngramPiPath = defaultOverrides.gentle-engram;

      defaultOverrideArguments = lib.concatMapStringsSep " " (
        name: "--override ${lib.escapeShellArg "${name}=${defaultOverrides.${name}}"}"
      ) (lib.attrNames defaultOverrides);

      overrideArguments = lib.concatMapStringsSep " " (
        name: "--override ${lib.escapeShellArg "${name}=${overriddenOverrides.${name}}"}"
      ) (lib.attrNames overriddenOverrides);
    in
    pkgs.runCommandLocal "gentle-ai-check-pi-packages-render-through"
      {
        nativeBuildInputs = [
          gentleAi
          gentleNixPackage
          pkgs.jq
          # These checks render the document themselves rather than through the
          # module's render derivation, so the client the renderer interrogates
          # has to be on this builder's PATH too.
          pkgs.opencode
        ];
        defaultDocumentFile = pkgs.writeText "gentle-ai-document-pi-default.json" (
          builtins.toJSON defaultDocument
        );
        overriddenDocumentFile = pkgs.writeText "gentle-ai-document-pi-overridden.json" (
          builtins.toJSON overriddenDocument
        );
      }
      ''
        set -euo pipefail
        # The renderer runs the client to decide which managed assets to
        # stage, and OpenCode is a Bun binary that wants a writable home.
        export HOME="$PWD/process-home"
        mkdir -p "$HOME"

        render() {
          local name="$1" doc="$2"
          mkdir -p "$PWD/home-$name" "$PWD/stage-$name"
          gentle-ai config render \
            --config "$doc" \
            --home "$PWD/home-$name" \
            --destination "$PWD/home-$name" \
            --stage "$PWD/stage-$name" \
            > "$PWD/$name.manifest.json"
        }

        render default "$defaultDocumentFile"
        render overridden "$overriddenDocumentFile"

        gentle-nix provision --manifest "$PWD/default.manifest.json" --agent pi \
          --stamp-dir "$PWD/stamps" --print ${defaultOverrideArguments} > default.commands

        gentle-nix provision --manifest "$PWD/overridden.manifest.json" --agent pi \
          --stamp-dir "$PWD/stamps" --print ${overrideArguments} > overridden.commands

        # The default configuration's Engram channel follows Pi to main, so
        # the install source is the stable home path the native plugin is
        # linked into, not npm's 0.10.0 pin. Activation belongs to the package.
        for want in \
          "pi install npm:gentle-pi@5.8.0" \
          "pi install ${defaultEngramPiPath}"
        do
          grep -qxF "$want" default.commands || {
            echo "the default configuration no longer runs: $want" >&2
            cat default.commands >&2
            exit 1
          }
        done

        for want in \
          "pi install git:github.com/Gentleman-Programming/gentle-shell@af5ed50cd503e45fa698c6a75277db7125907415" \
          "pi install ${gentleEngramPiPath}"
        do
          grep -qxF "$want" overridden.commands || {
            echo "the overridden configuration does not run: $want" >&2
            cat overridden.commands >&2
            exit 1
          }
        done

        # The adapter is retired, not provisioned: no rewritten command may
        # reinstall it over Pi's native mcp.json.
        for commands in default.commands overridden.commands; do
          if grep -qF "pi-engram init" "$commands"; then
            echo "$commands still runs the retired Engram initializer" >&2
            exit 1
          fi
          grep -qxF "pi install npm:pi-mcp-adapter" "$commands" && {
            echo "$commands still installs the retired pi-mcp-adapter:" >&2
            cat "$commands" >&2
            exit 1
          }
        done

        touch "$out"
      '';

  # The stable path piPackagesDocumentShape asserts Pi is given only means
  # something if a plugin actually lives there once the tree is projected
  # onto the home directory -- this builds the real rendered tree, the same
  # way ownContentLayersOverTheRender does for extraFiles, and checks the
  # plugin's own entry point landed at that exact path.
  # The tree is checked where the home actually takes it from -- the delivered
  # `home.file` source -- with a merged secret in play and an `overrideRendered`
  # that copies the way most do, dropping modes. Both once cost the entry point
  # its execute bit and the activation died with `permission denied`; the
  # projection has to put it back whatever happened upstream.
  piPluginEmbeddedInRenderedTree =
    let
      delivered =
        (evaluate [
          {
            programs.gentle-ai = {
              enable = true;
              providers.pi.enable = true;
              components.engram.release = "main";
              secrets.merge = [ ".pi/agent/settings.json" ];
              overrideRendered =
                tree:
                pkgs.runCommandLocal "gentle-ai-config-mode-dropping-override" { } ''
                  cp -r --no-preserve=mode,ownership ${tree} "$out"
                '';
            };
          }
        ]).config.home.file.gentle-ai.source;
    in
    pkgs.runCommandLocal "gentle-ai-check-pi-plugin-embedded" { inherit delivered; } ''
      test -x "$delivered/.pi/gentle-ai/plugins/gentle-engram/bin/pi-engram" || {
        echo "the gentle-engram Pi plugin is not executable at its stable path in the delivered tree" >&2
        exit 1
      }
      touch "$out"
    '';

  # A Pi extension is itself an npm (or git) package, so `providers.pi.packages`
  # is where one is declared. Now that neither the channel-managed sources
  # nor a user-declared extension travel through the document, this proves a
  # user-declared entry reaches gentle-nix's own `piProvisionOverrides`/
  # `piProvisionExtra` split instead: `my-plugin` names none of Pi's fixed
  # packages, so it is an extra; `gentle-pi` is still one of them, so
  # `providers.pi.release` still surfaces as an override.
  piExtraPackageDocumentShape =
    let
      configuration = evaluate [
        {
          programs.gentle-ai = {
            enable = true;
            providers.pi = {
              enable = true;
              release = "main";
              packages.my-plugin = "git:github.com/x/y@rev";
            };
          };
        }
      ];
      document = configuration.config.programs.gentle-ai.document;
      overrides = configuration.config.programs.gentle-ai.piProvisionOverrides;
      extra = configuration.config.programs.gentle-ai.piProvisionExtra;
    in
    assert !(lib.hasAttrByPath [ "providers" "pi" "packages" ] document.selection);
    assert extra == [ "git:github.com/x/y@rev" ];
    assert overrides.gentle-pi == gentleShellMainSource;
    pkgs.runCommandLocal "gentle-ai-check-pi-extra-package-document-shape" { } ''touch "$out"'';

  # piExtraPackageDocumentShape only proves the module computes the right
  # split; this proves `gentle-nix provision --print` installs the extra
  # after Pi's own fixed sequence and without disturbing their order or
  # count -- against the real `gentle-ai config render` and the real
  # `gentle-nix provision`, the same way piPackagesRenderThrough does for the
  # channel-managed entries.
  piExtraPackageRendersAfterFixedSequence =
    let
      gentleAi = (evaluate [ minimal ]).config.programs.gentle-ai.package;
      gentleNixPackage = self.packages.${system}.gentle-nix;

      configuration = evaluate [
        {
          programs.gentle-ai = {
            enable = true;
            providers.pi = {
              enable = true;
              packages.my-plugin = "git:github.com/x/y@rev";
            };
          };
        }
      ];
      document = configuration.config.programs.gentle-ai.document;
      overrides = configuration.config.programs.gentle-ai.piProvisionOverrides;
      extra = configuration.config.programs.gentle-ai.piProvisionExtra;
      # Pi enabled defaults the Engram channel to main, so the fixed
      # sequence's gentle-engram entry and its init step are rewritten to
      # the stable home path the native plugin is linked into. But the
      # renderer only rewrites it when the configuration's overrides
      # travel with the command -- the same way piPackagesRenderThrough
      # passes them -- so the expected source below is only asserted
      # against the invocation that carries it.
      engramPiPath = overrides.gentle-engram;
      # The stable channel pins gentle-pi to a versioned npm source, so the
      # fixed sequence's first install asserts the module's computed override
      # rather than a hard-coded spelling that the renderer may resolve.
      piPiPath = overrides.gentle-pi;

      overrideArguments = lib.concatMapStringsSep " " (
        name: "--override ${lib.escapeShellArg "${name}=${overrides.${name}}"}"
      ) (lib.attrNames overrides);

      extraArguments = lib.concatMapStringsSep " " (source: "--extra ${lib.escapeShellArg source}") extra;
    in
    pkgs.runCommandLocal "gentle-ai-check-pi-extra-package-render-through"
      {
        nativeBuildInputs = [
          gentleAi
          gentleNixPackage
          pkgs.jq
          # These checks render the document themselves rather than through the
          # module's render derivation, so the client the renderer interrogates
          # has to be on this builder's PATH too.
          pkgs.opencode
        ];
        documentFile = pkgs.writeText "gentle-ai-document-pi-extra-package.json" (builtins.toJSON document);
      }
      ''
        set -euo pipefail
        # The renderer runs the client to decide which managed assets to
        # stage, and OpenCode is a Bun binary that wants a writable home.
        export HOME="$PWD/process-home"
        mkdir -p "$HOME"

        mkdir -p home stage
        gentle-ai config render \
          --config "$documentFile" \
          --home "$PWD/home" \
          --destination "$PWD/home" \
          --stage "$PWD/stage" \
          > manifest.json

        gentle-nix provision --manifest manifest.json --agent pi \
          --stamp-dir "$PWD/stamps" --print ${overrideArguments} ${extraArguments} > commands

        count=$(wc -l < commands)
        [ "$count" -eq 5 ] || {
          echo "expected the fixed 4-command sequence plus 1 extra, got $count:" >&2
          cat commands >&2
          exit 1
        }

        tail -n1 commands | grep -qxF "pi install git:github.com/x/y@rev" || {
          echo "the extra package did not render as the last command:" >&2
          cat commands >&2
          exit 1
        }

        for want in \
          "pi install ${piPiPath}" \
          "pi install ${engramPiPath}" \
          "pi install npm:pi-web-access" \
          "pi install npm:pi-btw"
        do
          grep -qxF "$want" commands || {
            echo "the fixed sequence did not run: $want" >&2
            cat commands >&2
            exit 1
          }
        done

        # The override's Engram source renders once; package activation must
        # not resurrect the retired initializer or float this configured pin.
        if grep -qF "pi-engram init" commands; then
          echo "the fixed sequence still runs the retired Engram initializer" >&2
          exit 1
        fi
        for want in "pi install ${engramPiPath}"; do
          count=$(grep -cxF "$want" commands)
          [ "$count" -eq 1 ] || {
            echo "expected exactly one '$want', got $count:" >&2
            cat commands >&2
            exit 1
          }
        done

        # The adapter is retired, not part of the fixed sequence: the
        # contract no longer installs it, and nothing may ride back in.
        grep -qxF "pi install npm:pi-mcp-adapter" commands && {
          echo "the fixed sequence still installs the retired pi-mcp-adapter:" >&2
          cat commands >&2
          exit 1
        }

        touch "$out"
      '';

  # The native MCP file a rendered Pi server set produces is written where
  # Pi and the migration both need to write it -- never projected as a
  # read-only store symlink. It is withheld from the tree and merged into
  # the live file at activation like any other merge target, auto-added
  # when nothing declares it and never duplicated when an operator already
  # did.
  piNativeMCPRenderedBecomesMergedSecretTarget =
    let
      configurationFor =
        overrides:
        evaluate [
          {
            programs.gentle-ai = lib.recursiveUpdate {
              enable = true;
              providers.pi.enable = true;
              mcpServers.atlas.command = "atlas";
            } overrides;
          }
        ];

      plain = configurationFor { };
      operatorDeclared = configurationFor {
        providers.pi.secrets.merge = [ "agent/mcp.json" ];
      };

      # The tree the home directory is projected from: the withheld path
      # must not be in it.
      plainDelivered = plain.config.home.file.gentle-ai.source;

      bare = evaluate [
        {
          programs.gentle-ai = {
            enable = true;
            providers.pi.enable = true;
          };
        }
      ];
    in
    pkgs.runCommandLocal "gentle-ai-check-pi-native-mcp-merge-target"
      {
        inherit plainDelivered;
        plainActivation = plain.config.home.activationPackage;
        operatorDeclaredActivation = operatorDeclared.config.home.activationPackage;
        bareActivation = bare.config.home.activationPackage;
      }
      ''
        set -euo pipefail

        # The rendered file is withheld: nothing at that path in the
        # delivered tree, so the live file is never a store symlink.
        [ ! -e "$plainDelivered/.pi/agent/mcp.json" ] || {
          echo "the native mcp.json was not withheld from the delivered tree" >&2
          exit 1
        }

        # Exactly one merge step targets the live file -- the auto-added one
        # when nothing declares it, the operator's own when they already
        # did -- and it merges the rendered copy into the live file.
        # `''${!name}` is bash's indirection: the loop variable names the
        # derivation attr, and the attr holds the store path, so the
        # activation script is read through the attr's own value.
        for name in plainActivation operatorDeclaredActivation; do
          count=$(grep -cF -- '--target /home/test-user/.pi/agent/mcp.json' "''${!name}/activate" || true)
          [ "$count" -eq 1 ] || {
            echo "$name: expected exactly one merge step for .pi/agent/mcp.json, got $count" >&2
            exit 1
          }
        done

        # No declared servers, no merge target: the live file stays what
        # `gentle-nix mcp migrate-pi` and Pi itself make of it.
        count=$(grep -cF -- '--target /home/test-user/.pi/agent/mcp.json' "$bareActivation/activate" || true)
        [ "$count" -eq 0 ] || {
          echo "a configuration with no declared Pi servers still merges .pi/agent/mcp.json" >&2
          exit 1
        }

        touch "$out"
      '';

  # Declaring the native mcp.json under secrets.paths while the render also
  # produces it would make two activation steps write the same file: the
  # secret step replaces it -- destroying the rendered server set -- and
  # the merge step merges the rendered fragment into whatever the replace
  # left. Only the order between the steps would decide the content, and
  # neither order is what either declaration means, so the combination is
  # refused at evaluation instead of silently performing replace+merge.
  # Declaring the same path with the render silent stays legal: there is
  # then nothing to merge, and the replace is the one writer. The normal
  # merge cases -- auto-added and operator-declared -- are proven by
  # piNativeMCPRenderedBecomesMergedSecretTarget above.
  piNativeMCPRenderedRejectsSecretsPathReplace =
    pkgs.runCommandLocal "gentle-ai-check-pi-native-mcp-rejects-secrets-path-replace" { }
      ''
        ${lib.optionalString
          (
            !(rejected [
              {
                programs.gentle-ai = {
                  enable = true;
                  providers.pi.enable = true;
                  mcpServers.atlas.command = "atlas";
                  secrets.paths = [ ".pi/agent/mcp.json" ];
                };
              }
            ])
          )
          ''
            echo "a rendered native mcp.json also declared under secrets.paths was accepted" >&2
            exit 1
          ''
        }
        ${lib.optionalString
          (
            !(rejected [
              {
                programs.gentle-ai = {
                  enable = true;
                  providers.pi = {
                    enable = true;
                    secrets.paths = [ "agent/mcp.json" ];
                  };
                  mcpServers.atlas.command = "atlas";
                };
              }
            ])
          )
          ''
            echo "a rendered native mcp.json also declared under providers.pi.secrets.paths was accepted" >&2
            exit 1
          ''
        }
        ${lib.optionalString
          (
            !(accepted [
              {
                programs.gentle-ai = {
                  enable = true;
                  providers.pi.enable = true;
                  secrets.paths = [ ".pi/agent/mcp.json" ];
                };
              }
            ])
          )
          ''
            echo "a secrets.paths replace of the native mcp.json with nothing rendered was rejected" >&2
            exit 1
          ''
        }
        touch "$out"
      '';

  # The legacy adapter's servers must be carried into the native mcp.json
  # after the secret merge and after provisioning, and before retirement:
  # a migration that fails aborts the switch (the activation script runs
  # under set -eu), so the retirer never runs behind a failed migration and
  # the working adapter stays installed. The retirement itself only fires
  # once the native Engram plugin is present, via the rule's `wanted`
  # guard.
  piMCPMigrationRunsBetweenProvisioningAndRetirement =
    let
      activation =
        (evaluate [
          {
            programs.gentle-ai = {
              enable = true;
              providers.pi = {
                enable = true;
                provisionPackages = true;
              };
            };
          }
        ]).config.home.activationPackage;
    in
    pkgs.runCommandLocal "gentle-ai-check-pi-mcp-migration-ordering" { inherit activation; } ''
      set -euo pipefail

      script="$activation/activate"

      grep -qF -- 'mcp migrate-pi --agent-dir /home/test-user/.pi/agent' "$script" || {
        echo "no migrate-pi step in the activation script" >&2
        exit 1
      }

      provision_line=$(grep -n 'gentle-ai-provision' "$script" | head -1 | cut -d: -f1)
      migrate_line=$(grep -n 'mcp migrate-pi' "$script" | head -1 | cut -d: -f1)
      retire_line=$(grep -n 'gentle-ai-retire' "$script" | head -1 | cut -d: -f1)

      test -n "$provision_line" && test -n "$migrate_line" && test -n "$retire_line" || {
        echo "a Pi provisioning/migration/retirement step is missing" >&2
        exit 1
      }

      [ "$provision_line" -lt "$migrate_line" ] || {
        echo "migrate-pi does not run after provisioning" >&2
        exit 1
      }
      [ "$migrate_line" -lt "$retire_line" ] || {
        echo "migrate-pi does not run before retirement" >&2
        exit 1
      }

      # The adapter is retired by an npm rule guarded on the native Engram
      # plugin's stable home path being present first.
      grep -qF '"name":"pi-mcp-adapter","type":"npm","wanted":"/home/test-user/.pi/gentle-ai/plugins/gentle-engram"' "$script" || {
        echo "no wanted-guarded pi-mcp-adapter retirement rule in the activation script" >&2
        exit 1
      }

      touch "$out"
    '';

  # An `--extra` source missing its scheme is exactly the mistake
  # piPackagesRejectUnsupportedSourceAtEval catches for the module's own
  # `providers.pi.packages`; this proves `gentle-nix provision` itself
  # refuses the same shape when it is handed one directly, before it could
  # ever be appended after Pi's fixed sequence.
  gentleNixProvisionRejectsUnsupportedExtraSource =
    let
      gentleAi = (evaluate [ minimal ]).config.programs.gentle-ai.package;
      gentleNixPackage = self.packages.${system}.gentle-nix;

      configuration = evaluate [
        {
          programs.gentle-ai = {
            enable = true;
            providers.pi.enable = true;
          };
        }
      ];
      document = configuration.config.programs.gentle-ai.document;
    in
    pkgs.runCommandLocal "gentle-ai-check-gentle-nix-provision-rejects-unsupported-extra-source"
      {
        nativeBuildInputs = [
          gentleAi
          gentleNixPackage
          pkgs.jq
          # These checks render the document themselves rather than through the
          # module's render derivation, so the client the renderer interrogates
          # has to be on this builder's PATH too.
          pkgs.opencode
        ];
        documentFile = pkgs.writeText "gentle-ai-document-pi-invalid-extra.json" (builtins.toJSON document);
      }
      ''
        set -euo pipefail
        # The renderer runs the client to decide which managed assets to
        # stage, and OpenCode is a Bun binary that wants a writable home.
        export HOME="$PWD/process-home"
        mkdir -p "$HOME"

        mkdir -p home stage
        gentle-ai config render \
          --config "$documentFile" \
          --home "$PWD/home" \
          --destination "$PWD/home" \
          --stage "$PWD/stage" \
          > manifest.json

        set +e
        gentle-nix provision --manifest manifest.json --agent pi \
          --stamp-dir "$PWD/stamps" --print --extra '@scope/name' > output 2> error
        status=$?
        set -e

        [ "$status" -eq 2 ] || {
          echo "expected exit 2 for an unsupported --extra source, got $status:" >&2
          cat output error >&2
          exit 1
        }

        grep -q 'unsupported Pi package source "@scope/name"' error || {
          echo "the error did not name the offending value and accepted shapes:" >&2
          cat error >&2
          exit 1
        }

        touch "$out"
      '';

  # A key naming one of Pi's other fixed packages overrides that package's
  # own command in place: the fixed sequence never installs the bare spec
  # alongside the pinned one, so the "package" retirement rule that retires
  # a bare leftover for the same name is correct rather than fighting the
  # fixed sequence's own reinstall on every switch.
  piPinnedFixedPackageOverridesInPlace =
    let
      gentleAi = (evaluate [ minimal ]).config.programs.gentle-ai.package;
      gentleNixPackage = self.packages.${system}.gentle-nix;

      configuration = evaluate [
        {
          programs.gentle-ai = {
            enable = true;
            providers.pi = {
              enable = true;
              packages.pi-btw = "npm:pi-btw@1.2.3";
            };
          };
        }
      ];
      document = configuration.config.programs.gentle-ai.document;
      overrides = configuration.config.programs.gentle-ai.piProvisionOverrides;

      overrideArguments = lib.concatMapStringsSep " " (
        name: "--override ${lib.escapeShellArg "${name}=${overrides.${name}}"}"
      ) (lib.attrNames overrides);
    in
    pkgs.runCommandLocal "gentle-ai-check-pi-pinned-fixed-package"
      {
        nativeBuildInputs = [
          gentleAi
          gentleNixPackage
          pkgs.jq
          # These checks render the document themselves rather than through the
          # module's render derivation, so the client the renderer interrogates
          # has to be on this builder's PATH too.
          pkgs.opencode
        ];
        documentFile = pkgs.writeText "gentle-ai-document-pi-pinned-fixed.json" (builtins.toJSON document);
      }
      ''
        set -euo pipefail
        # The renderer runs the client to decide which managed assets to
        # stage, and OpenCode is a Bun binary that wants a writable home.
        export HOME="$PWD/process-home"
        mkdir -p "$HOME"

        mkdir -p home stage
        gentle-ai config render \
          --config "$documentFile" \
          --home "$PWD/home" \
          --destination "$PWD/home" \
          --stage "$PWD/stage" \
          > manifest.json

        gentle-nix provision --manifest manifest.json --agent pi \
          --stamp-dir "$PWD/stamps" --print ${overrideArguments} > commands

        count=$(wc -l < commands)
        [ "$count" -eq 4 ] || {
          echo "pinning a fixed package changed the native Pi command count to $count:" >&2
          cat commands >&2
          exit 1
        }
        grep -qF 'pi install npm:pi-mcp-adapter' commands && {
          echo "the retired MCP adapter returned to the fixed sequence:" >&2
          cat commands >&2
          exit 1
        }

        grep -qxF "pi install npm:pi-btw@1.2.3" commands || {
          echo "the pinned source did not replace the fixed command:" >&2
          cat commands >&2
          exit 1
        }
        grep -qxF "pi install npm:pi-btw" commands && {
          echo "the bare fixed command still ran alongside the pinned one:" >&2
          cat commands >&2
          exit 1
        }

        touch "$out"
      '';

  # gentle-pi and gentle-engram are the channel options' own
  # entries; accepting them here too would let a channel choice and a
  # hand-written source silently disagree about which one Pi actually
  # installs, so both are refused at eval rather than left to collide later.
  # pi-mcp-adapter is the retired legacy MCP transport: accepting it would
  # reinstall the adapter over Pi's native mcp.json, so it is refused too.
  piPackagesRejectManagedKeysAtEval =
    pkgs.runCommandLocal "gentle-ai-check-pi-packages-reject-managed-keys" { }
      ''
        ${lib.optionalString
          (
            !(rejected [
              {
                programs.gentle-ai = {
                  enable = true;
                  providers.pi = {
                    enable = true;
                    packages.gentle-pi = "npm:gentle-pi@9.9.9";
                  };
                };
              }
            ])
          )
          ''
            echo "a providers.pi.packages.gentle-pi entry was accepted" >&2
            exit 1
          ''
        }
        ${lib.optionalString
          (
            !(rejected [
              {
                programs.gentle-ai = {
                  enable = true;
                  providers.pi = {
                    enable = true;
                    packages.gentle-engram = "npm:gentle-engram@9.9.9";
                  };
                };
              }
            ])
          )
          ''
            echo "a providers.pi.packages.gentle-engram entry was accepted" >&2
            exit 1
          ''
        }
        ${lib.optionalString
          (
            !(rejected [
              {
                programs.gentle-ai = {
                  enable = true;
                  providers.pi = {
                    enable = true;
                    packages.pi-mcp-adapter = "npm:pi-mcp-adapter@9.9.9";
                  };
                };
              }
            ])
          )
          ''
            echo "a providers.pi.packages.pi-mcp-adapter entry was accepted" >&2
            exit 1
          ''
        }
        ${lib.optionalString
          (
            !(rejected [
              {
                programs.gentle-ai = {
                  enable = true;
                  providers.claude-code = {
                    enable = true;
                    packages.my-plugin = "npm:my-plugin";
                  };
                };
              }
            ])
          )
          ''
            echo "a non-pi provider's packages entry was accepted" >&2
            exit 1
          ''
        }
        touch "$out"
      '';

  # A bare package name (missing its `npm:` prefix, say) would otherwise
  # reach `pi install` unchanged and only fail once Pi tries to run it at
  # activation; this proves the mistake surfaces at eval instead, mirroring
  # gentle-nix provision's own ValidSource (internal/provision/source.go).
  piPackagesRejectUnsupportedSourceAtEval =
    pkgs.runCommandLocal "gentle-ai-check-pi-packages-reject-unsupported-source" { }
      ''
        ${lib.optionalString
          (
            !(rejected [
              {
                programs.gentle-ai = {
                  enable = true;
                  providers.pi = {
                    enable = true;
                    packages."@gtrabanco/pi-nan-provider" = "@gtrabanco/pi-nan-provider";
                  };
                };
              }
            ])
          )
          ''
            echo "a providers.pi.packages entry missing its npm:/git:/https://ssh:// scheme was accepted" >&2
            exit 1
          ''
        }
        touch "$out"
      '';

  # An unknown channel is a typo the operator should see immediately, at Nix
  # eval, rather than as a build failure once Pi tries to install a release
  # that was never in the table.
  piPackageChannelsRejectUnknownValues =
    pkgs.runCommandLocal "gentle-ai-check-pi-package-channels-reject-unknown-values" { }
      ''
        ${lib.optionalString
          (
            !(rejected [
              {
                programs.gentle-ai = {
                  enable = true;
                  providers.pi = {
                    enable = true;
                    release = "nightly";
                  };
                };
              }
            ])
          )
          ''
            echo "an unknown providers.pi.release was accepted" >&2
            exit 1
          ''
        }
        ${lib.optionalString
          (
            !(rejected [
              {
                programs.gentle-ai = {
                  enable = true;
                  providers.pi.enable = true;
                  components.engram.release = "nightly";
                };
              }
            ])
          )
          ''
            echo "an unknown components.engram.release was accepted" >&2
            exit 1
          ''
        }
        touch "$out"
      '';

  # A provider-scoped option living on a key that may not read it is the cost of
  # declaring it for every key: the reference generator cannot enumerate a
  # submodule's options by name, so an option set selected by `name` fails there
  # before it can work in a configuration. Each one is therefore refused where it
  # is not read, rather than sitting there looking like it did something.
  providerScopedOptionsRejectNonOwningKeys =
    pkgs.runCommandLocal "gentle-ai-check-provider-scoped-options-reject-non-owning-keys" { }
      ''
        ${lib.optionalString
          (
            !(rejected [
              {
                programs.gentle-ai = {
                  enable = true;
                  providers = {
                    pi.enable = true;
                    opencode = {
                      enable = true;
                      release = "main";
                    };
                  };
                };
              }
            ])
          )
          ''
            echo "a non-pi provider was allowed to choose a gentle-pi channel" >&2
            exit 1
          ''
        }
        ${lib.optionalString
          (
            !(rejected [
              {
                programs.gentle-ai = {
                  enable = true;
                  providers.pi.enable = true;
                  components = {
                    engram.enable = true;
                    skills = {
                      enable = true;
                      release = "main";
                    };
                  };
                };
              }
            ])
          )
          ''
            echo "a non-engram component was allowed to choose an Engram release" >&2
            exit 1
          ''
        }
        ${lib.optionalString
          (
            !(rejected [
              {
                programs.gentle-ai = {
                  enable = true;
                  providers.pi.enable = true;
                  components = {
                    engram.enable = true;
                    skills = {
                      enable = true;
                      package = pkgs.hello;
                    };
                  };
                };
              }
            ])
          )
          ''
            echo "a non-engram component was allowed to set an Engram package" >&2
            exit 1
          ''
        }
        ${lib.optionalString
          (
            !(rejected [
              {
                programs.gentle-ai = {
                  enable = true;
                  providers = {
                    pi.enable = true;
                    opencode = {
                      enable = true;
                      guardrails.autonomousMode = true;
                    };
                  };
                };
              }
            ])
          )
          ''
            echo "a non-pi provider was allowed to declare the runtime guard policy" >&2
            exit 1
          ''
        }
        ${lib.optionalString
          (
            !(rejected [
              {
                programs.gentle-ai = {
                  enable = true;
                  providers = {
                    pi.enable = true;
                    opencode = {
                      enable = true;
                      quietTools = false;
                    };
                  };
                };
              }
            ])
          )
          ''
            echo "a non-pi provider was allowed to switch quiet tools off" >&2
            exit 1
          ''
        }
        ${lib.optionalString
          (
            !(rejected [
              {
                programs.gentle-ai = {
                  enable = true;
                  providers = {
                    pi.enable = true;
                    opencode = {
                      enable = true;
                      launcher.enable = true;
                    };
                  };
                };
              }
            ])
          )
          ''
            echo "a non-pi provider was allowed to enable the standalone launcher" >&2
            exit 1
          ''
        }
        ${lib.optionalString
          (
            !(rejected [
              {
                programs.gentle-ai = {
                  enable = true;
                  providers = {
                    pi.enable = true;
                    opencode = {
                      enable = true;
                      launcher.package = pkgs.hello;
                    };
                  };
                };
              }
            ])
          )
          ''
            echo "a non-pi provider was allowed to override the launcher package" >&2
            exit 1
          ''
        }
        touch "$out"
      '';

  # A displaced entry left in Pi's settings.json is what let two copies of the
  # gentle-engram plugin load at once until Pi refused to start. This proves
  # the retirement helper removes exactly the entries a channel displaces --
  # never the one still wanted, never an unrelated package -- and that a
  # settings file already converged triggers no `pi remove` at all.
  retireDisplacedPiPackagesRemovesExactlyTheDisplacedEntries =
    let
      retirer = pkgs.writeShellScriptBin "gentle-ai-retire" ''
        exec ${lib.getExe self.packages.${system}.gentle-nix} retire "$@"
      '';

      # One settings.json shape covering every entry kind a channel can
      # displace: a bare npm spec, a versioned one, a pinned git source, a
      # local entry Pi resolves relative to its own settings directory the
      # way the module's own doc comment on `except` describes, and an
      # unrelated package no rule should ever touch.
      displacedFixture = {
        packages = [
          "npm:gentle-pi"
          "npm:gentle-pi@2.4.0"
          "npm:gentle-pi@3.7.0"
          "npm:gentle-pi@5.8.0"
          "git:github.com/Gentleman-Programming/gentle-pi@abc123"
          "git:github.com/Gentleman-Programming/gentle-shell@def456"
          "npm:gentle-engram"
          "npm:gentle-engram@0.1.12"
          "../../../../nix/store/xyz-gentle-engram-pi-2.0.0-rc.9"
          "../gentle-ai/plugins/gentle-engram"
          "npm:pi-mcp-adapter"
          "npm:unrelated"
        ];
      };

      # A failed canonical install leaves the former source present, so its
      # guarded migration rule must not remove that working plugin yet.
      legacyGitMigrationWithoutReplacementFixture = {
        packages = [ "git:github.com/Gentleman-Programming/gentle-pi@abc123" ];
      };

      # The same fixture after a "main" channel's own rules have already
      # converged it once: every entry a rerun of those rules would displace
      # is already gone -- the retired adapter included -- so a rerun must
      # remove nothing.
      convergedFixture = {
        packages = [
          "git:github.com/Gentleman-Programming/gentle-shell@abc123"
          "../gentle-ai/plugins/gentle-engram"
        ];
      };

      # The adapter is installed but the native Engram plugin that replaces
      # it is not: provisioning failed, so the wanted guard must keep the
      # working adapter in place.
      adapterWithoutPluginFixture = {
        packages = [
          "npm:pi-mcp-adapter"
          "npm:unrelated"
        ];
      };

      # An extension declared under a key that names nothing about its
      # source: the source's own repository name ("y") is what a "package"
      # rule must match on, never the attribute key ("my-plugin").
      packageRuleFixture = {
        packages = [
          "git:github.com/x/y@rev1"
          "git:github.com/x/y@rev2"
          "npm:unrelated"
        ];
      };
      packageRuleKeepingRev2 = builtins.toJSON {
        type = "package";
        keep = "git:github.com/x/y@rev2";
      };

      # gentle-pi off stable is a pinned git revision too: a rev bump is a
      # source change for the same package, retired the same way a
      # user-declared package's source change is -- by identity, keeping
      # only the current rev's exact spelling. The explicit Git rule covers
      # the old repository name after its canonical replacement is present.
      packageRuleKeepingCurrentGentlePi = builtins.toJSON {
        type = "package";
        keep = "git:github.com/Gentleman-Programming/gentle-shell@def456";
      };
      legacyGentlePiGitMigration = builtins.toJSON {
        type = "git";
        name = "gentle-pi";
        wanted = "git:github.com/Gentleman-Programming/gentle-shell@def456";
      };
      packageRuleKeepingConvergedGentlePi = builtins.toJSON {
        type = "package";
        keep = "git:github.com/Gentleman-Programming/gentle-shell@abc123";
      };
      canonicalGentleShellGitRetirement = builtins.toJSON {
        type = "git";
        name = "gentle-shell";
        wanted = "npm:gentle-pi@5.8.0";
      };
      packageRuleKeepingStableGentlePi = builtins.toJSON {
        type = "package";
        keep = "npm:gentle-pi@5.8.0";
        wanted = "npm:gentle-pi@5.8.0";
      };

      # Pinning one of Pi's own fixed packages (here pi-btw) retires the bare
      # entry the fixed sequence used to install, keeping only the pinned
      # spelling the same sequence now installs in its place -- proving the
      # "package" rule does not fight the fixed sequence's own reinstall.
      pinnedFixedPackageFixture = {
        packages = [
          "npm:pi-btw"
          "npm:pi-btw@1.2.3"
        ];
      };
      packageRuleKeepingPinnedPiBtw = builtins.toJSON {
        type = "package";
        keep = "npm:pi-btw@1.2.3";
      };

      npmGentlePi = builtins.toJSON {
        type = "npm";
        name = "gentle-pi";
      };
      npmGentleEngram = builtins.toJSON {
        type = "npm";
        name = "gentle-engram";
      };
      localPatterns = [
        "-gentle-engram-pi-[^/]*$"
        "/gentle-engram$"
      ];
      localWithNoException = builtins.toJSON {
        type = "local";
        patterns = localPatterns;
      };

      localPatternsJSON = builtins.toJSON localPatterns;

      # A run against `settingsFile`, with `rules` as repeated `--displaced`
      # arguments, asserting the fake `pi remove` calls it made are exactly
      # `expected` -- no more, no fewer. `keepCurrentPlugin`, when true, adds
      # one more rule excepting this scenario's own plugin path -- built at
      # shell runtime, since only the sandbox knows what `$PWD` resolves to,
      # never baked in as a Nix string the way the other, path-free rules are.
      # `retireAdapter`, when true, adds the module's own wanted-guarded
      # pi-mcp-adapter npm rule, also built at shell runtime: its `wanted` is
      # the native Engram plugin's home path, so the rule only ever fires
      # when that plugin is already installed.
      scenario = name: settingsFile: rules: keepCurrentPlugin: retireAdapter: expected: ''
        mkdir -p ${name}/.pi/agent ${name}/bin
        cp ${settingsFile} ${name}/.pi/agent/settings.json
        cat > ${name}/bin/pi <<'SH'
        #!/bin/sh
        if [ "$1" = "remove" ] && [ -n "$2" ]; then
          echo "$2" >> "$RECORD"
          exit 0
        fi
        exit 1
        SH
        chmod +x ${name}/bin/pi

        RECORD="$PWD/${name}.removed"
        touch "$RECORD"
        export RECORD

        displaced_args=(${
          lib.concatMapStringsSep " " (rule: "--displaced ${lib.escapeShellArg rule}") rules
        })
        ${lib.optionalString keepCurrentPlugin ''
          current_plugin_path="$PWD/${name}/.pi/gentle-ai/plugins/gentle-engram"
          local_rule=$(jq -n --argjson patterns ${lib.escapeShellArg localPatternsJSON} \
            --arg except "$current_plugin_path" \
            '{type: "local", patterns: $patterns, except: $except}')
          displaced_args+=(--displaced "$local_rule")
        ''}
        ${lib.optionalString retireAdapter ''
          adapter_rule=$(jq -n \
            --arg wanted "$PWD/${name}/.pi/gentle-ai/plugins/gentle-engram" \
            '{type: "npm", name: "pi-mcp-adapter", wanted: $wanted}')
          displaced_args+=(--displaced "$adapter_rule")
        ''}

        PATH="$PWD/${name}/bin:$PATH" gentle-ai-retire \
          --settings "$PWD/${name}/.pi/agent/settings.json" \
          "''${displaced_args[@]}"

        sort "$RECORD" > ${name}.actual
        : > ${name}.expected
        ${lib.concatMapStringsSep "\n" (
          entry: "echo ${lib.escapeShellArg entry} >> ${name}.expected"
        ) expected}
        sort -o ${name}.expected ${name}.expected
        diff -u ${name}.expected ${name}.actual || {
          echo "${name}: removed the wrong set of entries" >&2
          exit 1
        }
      '';
    in
    pkgs.runCommandLocal "gentle-ai-check-retire-displaced-pi-packages"
      {
        nativeBuildInputs = [
          retirer
          pkgs.jq
        ];
        displacedFixtureFile = pkgs.writeText "gentle-ai-pi-settings-displaced.json" (
          builtins.toJSON displacedFixture
        );
        legacyGitMigrationWithoutReplacementFixtureFile = pkgs.writeText "gentle-ai-pi-settings-legacy-git-migration-without-replacement.json" (
          builtins.toJSON legacyGitMigrationWithoutReplacementFixture
        );
        convergedFixtureFile = pkgs.writeText "gentle-ai-pi-settings-converged.json" (
          builtins.toJSON convergedFixture
        );
        packageRuleFixtureFile = pkgs.writeText "gentle-ai-pi-settings-package-rule.json" (
          builtins.toJSON packageRuleFixture
        );
        pinnedFixedPackageFixtureFile = pkgs.writeText "gentle-ai-pi-settings-pinned-fixed.json" (
          builtins.toJSON pinnedFixedPackageFixture
        );
        adapterWithoutPluginFixtureFile = pkgs.writeText "gentle-ai-pi-settings-adapter-without-plugin.json" (
          builtins.toJSON adapterWithoutPluginFixture
        );
        partialFailureFixtureFile = pkgs.writeText "gentle-ai-pi-settings-partial-failure.json" (
          builtins.toJSON {
            packages = [
              "npm:gentle-pi@2.4.0"
              "npm:gentle-pi"
            ];
          }
        );
      }
      ''
        set -euo pipefail

        # A channel off stable: gentle-pi installs from git, so every npm
        # gentle-pi entry is displaced; gentle-engram installs from npm, so
        # every local gentle-engram entry is displaced except the plugin path
        # this generation still wants; and the legacy MCP adapter is retired
        # once that native plugin path is present -- the unrelated package is
        # never touched.
        ${scenario "main" "$displacedFixtureFile"
          [
            npmGentlePi
            npmGentleEngram
            packageRuleKeepingCurrentGentlePi
            legacyGentlePiGitMigration
          ]
          true
          true
          [
            "npm:gentle-pi"
            "npm:gentle-pi@2.4.0"
            "npm:gentle-pi@3.7.0"
            "npm:gentle-pi@5.8.0"
            "git:github.com/Gentleman-Programming/gentle-pi@abc123"
            "npm:gentle-engram"
            "npm:gentle-engram@0.1.12"
            "../../../../nix/store/xyz-gentle-engram-pi-2.0.0-rc.9"
            "npm:pi-mcp-adapter"
          ]
        }

        # The stable channel keeps its exact npm pin and displaces every other
        # gentle-pi source, including the bare npm spelling, an older version,
        # and a prior main revision. gentle-engram installs from npm too, so
        # every local entry is displaced, the current plugin path included.
        ${scenario "stable" "$displacedFixtureFile"
          [
            packageRuleKeepingStableGentlePi
            canonicalGentleShellGitRetirement
            localWithNoException
          ]
          false
          false
          [
            "npm:gentle-pi"
            "npm:gentle-pi@2.4.0"
            "npm:gentle-pi@3.7.0"
            "git:github.com/Gentleman-Programming/gentle-pi@abc123"
            "git:github.com/Gentleman-Programming/gentle-shell@def456"
            "../../../../nix/store/xyz-gentle-engram-pi-2.0.0-rc.9"
            "../gentle-ai/plugins/gentle-engram"
          ]
        }

        # A failed canonical install leaves the old Git source alone; the
        # migration rule's wanted guard must protect it until a later switch
        # installs the canonical replacement.
        ${scenario "legacy-git-migration-without-replacement"
          "$legacyGitMigrationWithoutReplacementFixtureFile"
          [
            legacyGentlePiGitMigration
          ]
          false
          false
          [ ]
        }

        # Re-running the "main" channel's own rules against a settings file
        # they already converged must remove nothing.
        ${scenario "converged" "$convergedFixtureFile" [
          npmGentlePi
          npmGentleEngram
          packageRuleKeepingConvergedGentlePi
          legacyGentlePiGitMigration
        ] true true [ ]}

        # A "package" rule matches the source's own package name, not the
        # attribute key the document declared it under: the stale rev1 entry
        # is retired, and the already-current rev2 entry is left alone.
        ${scenario "package-rule" "$packageRuleFixtureFile" [
          packageRuleKeepingRev2
        ] false false [ "git:github.com/x/y@rev1" ]}

        # Pinning pi-btw retires the fixed sequence's own bare entry and
        # keeps the pinned one -- the fixed sequence installs the pinned
        # spelling in its place, so nothing reinstalls the bare entry.
        ${scenario "pinned-fixed-package" "$pinnedFixedPackageFixtureFile" [
          packageRuleKeepingPinnedPiBtw
        ] false false [ "npm:pi-btw" ]}

        # The adapter stays installed while its native replacement is
        # missing: a failed provisioning (or a migration that aborted the
        # switch before retirement) must never remove the working adapter.
        ${scenario "adapter-without-plugin" "$adapterWithoutPluginFixtureFile" [
        ] false true [ ]}

        # A settings.json this step cannot parse degrades to "nothing
        # installed" rather than failing the switch over a file it does not
        # own.
        for shape in '{ invalid json' '[]'; do
          mkdir -p malformed/.pi/agent
          printf '%s' "$shape" > malformed/.pi/agent/settings.json
          set +e
          gentle-ai-retire --settings "$PWD/malformed/.pi/agent/settings.json" \
            --displaced ${lib.escapeShellArg npmGentlePi}
          rc=$?
          set -e
          [ "$rc" -eq 0 ] || { echo "retire exited $rc on unparsable settings: $shape" >&2; exit 1; }
        done

        # A `pi remove` failure retires everything else and still exits 0 --
        # the same policy the provisioner already follows for a step that can
        # fail for reasons outside the switch.
        mkdir -p partial/.pi/agent partial/bin
        cp "$partialFailureFixtureFile" partial/.pi/agent/settings.json
        cat > partial/bin/pi <<'SH'
        #!/bin/sh
        if [ "$1" = "remove" ] && [ "$2" = "npm:gentle-pi@2.4.0" ]; then
          exit 1
        fi
        if [ "$1" = "remove" ] && [ -n "$2" ]; then
          echo "$2" >> "$RECORD"
          exit 0
        fi
        exit 1
        SH
        chmod +x partial/bin/pi
        RECORD="$PWD/partial.removed"
        touch "$RECORD"
        export RECORD
        set +e
        PATH="$PWD/partial/bin:$PATH" gentle-ai-retire \
          --settings "$PWD/partial/.pi/agent/settings.json" \
          --displaced ${lib.escapeShellArg npmGentlePi}
        rc=$?
        set -e
        [ "$rc" -eq 0 ] || { echo "retire exited $rc after one failed pi remove" >&2; exit 1; }
        grep -qxF "npm:gentle-pi" "$RECORD" || {
          echo "the entry after the failed one was never attempted" >&2
          exit 1
        }

        # A rule only retires when its own `wanted` replacement is already
        # installed: absent, nothing is touched and a "kept" line explains
        # why; present, the displaced entry is retired exactly as before.
        for case in absent present; do
          mkdir -p "wanted-$case/.pi/agent" "wanted-$case/bin"
          if [ "$case" = absent ]; then
            packages='["npm:gentle-pi"]'
          else
            packages='["npm:gentle-pi","git:github.com/Gentleman-Programming/gentle-shell@newrev"]'
          fi
          printf '{"packages": %s}' "$packages" > "wanted-$case/.pi/agent/settings.json"
          cat > "wanted-$case/bin/pi" <<'SH'
        #!/bin/sh
        if [ "$1" = "remove" ] && [ -n "$2" ]; then
          echo "$2" >> "$RECORD"
          exit 0
        fi
        exit 1
        SH
          chmod +x "wanted-$case/bin/pi"
          RECORD="$PWD/wanted-$case.removed"
          touch "$RECORD"
          export RECORD
          rule=$(jq -n '{type: "npm", name: "gentle-pi", wanted: "git:github.com/Gentleman-Programming/gentle-shell@newrev"}')
          PATH="$PWD/wanted-$case/bin:$PATH" gentle-ai-retire \
            --settings "$PWD/wanted-$case/.pi/agent/settings.json" \
            --displaced "$rule" 2> "wanted-$case.log"

          if [ "$case" = absent ]; then
            [ -s "$RECORD" ] && {
              echo "retired an entry without its replacement present:" >&2
              cat "$RECORD" >&2
              exit 1
            }
            grep -qF "kept npm:gentle-pi: replacement git:github.com/Gentleman-Programming/gentle-shell@newrev is not installed" "wanted-$case.log" || {
              echo "no 'kept' line was logged:" >&2
              cat "wanted-$case.log" >&2
              exit 1
            }
          else
            grep -qxF "npm:gentle-pi" "$RECORD" || {
              echo "the displaced entry was not retired once its replacement was present" >&2
              exit 1
            }
          fi
        done

        touch "$out"
      '';

  # A package dropped from `providers.pi.packages` entirely -- no source
  # change, no channel switch, just the key gone -- has no displaced-package
  # Rule to name it: every Rule above names what a still-declared package
  # used to look like. This proves the declared-set diff `--declared` /
  # `--declared-record` drive instead: a first run has nothing to compare
  # against and only records; a second run against a smaller declared set
  # retires exactly the entry that dropped out and leaves everything still
  # declared alone, using the same fake `pi` the check above does.
  retireDisplacedPiPackagesRetiresADroppedDeclaration =
    let
      retirer = pkgs.writeShellScriptBin "gentle-ai-retire" ''
        exec ${lib.getExe self.packages.${system}.gentle-nix} retire "$@"
      '';
    in
    pkgs.runCommandLocal "gentle-ai-check-retire-dropped-declared-package"
      {
        nativeBuildInputs = [
          retirer
          pkgs.jq
        ];
      }
      ''
        set -euo pipefail

        mkdir -p work/.pi/agent work/bin work/state
        cat > work/bin/pi <<'SH'
        #!/bin/sh
        if [ "$1" = "remove" ] && [ -n "$2" ]; then
          echo "$2" >> "$RECORD"
          exit 0
        fi
        exit 1
        SH
        chmod +x work/bin/pi

        cat > work/.pi/agent/settings.json <<'JSON'
        { "packages": ["npm:pi-foo", "npm:pi-bar@1.0.0"] }
        JSON

        RECORD="$PWD/work.removed"
        touch "$RECORD"
        export RECORD

        record="$PWD/work/state/pi-declared-packages.json"

        # First run: both packages are declared, and there is no previous
        # record to diff against yet, so nothing is retired -- only the
        # declared set itself is recorded, for the next run to diff
        # against.
        cat > declared-first.json <<'JSON'
        { "pi-foo": "npm:pi-foo", "pi-bar": "npm:pi-bar@1.0.0" }
        JSON
        PATH="$PWD/work/bin:$PATH" gentle-ai-retire \
          --settings "$PWD/work/.pi/agent/settings.json" \
          --declared "$PWD/declared-first.json" \
          --declared-record "$record"

        [ -s "$RECORD" ] && {
          echo "the first run retired something despite having no prior record" >&2
          cat "$RECORD" >&2
          exit 1
        }
        [ -f "$record" ] || {
          echo "the first run never wrote a declared-package record" >&2
          exit 1
        }
        diff -u <(jq -S . declared-first.json) <(jq -S . "$record") || {
          echo "the record after the first run does not match what was declared" >&2
          exit 1
        }

        # Second run: pi-bar drops out of the declared set. Pi still lists
        # it, so it is retired; pi-foo, still declared, is left alone.
        cat > declared-second.json <<'JSON'
        { "pi-foo": "npm:pi-foo" }
        JSON
        PATH="$PWD/work/bin:$PATH" gentle-ai-retire \
          --settings "$PWD/work/.pi/agent/settings.json" \
          --declared "$PWD/declared-second.json" \
          --declared-record "$record"

        sort "$RECORD" > work.actual
        printf '%s\n' "npm:pi-bar@1.0.0" > work.expected
        diff -u work.expected work.actual || {
          echo "the second run did not retire exactly the dropped declaration" >&2
          exit 1
        }
        diff -u <(jq -S . declared-second.json) <(jq -S . "$record") || {
          echo "the record after the second run does not match what was declared" >&2
          exit 1
        }

        touch "$out"
      '';

  # The Pi plugin package itself: a directory Pi can register in place,
  # carrying the plugin's own files plus its one dependency vendored under
  # node_modules rather than left for `npm install` to resolve.
  gentleEngramPiPackageBuilds =
    let
      package = pkgs.callPackage ../packages/gentle-engram-pi.nix { };
    in
    pkgs.runCommandLocal "gentle-ai-check-gentle-engram-pi-package" { inherit package; } ''
      test -f "$package/package.json" || { echo "package.json missing from gentle-engram-pi" >&2; exit 1; }
      test -f "$package/index.ts" || { echo "index.ts missing from gentle-engram-pi" >&2; exit 1; }
      test -f "$package/cli.js" || { echo "cli.js missing from gentle-engram-pi" >&2; exit 1; }
      test -f "$package/node_modules/typebox/package.json" || {
        echo "typebox not vendored under node_modules in gentle-engram-pi" >&2
        exit 1
      }
      "$package/bin/pi-engram" --help >/dev/null || {
        echo "bin/pi-engram does not start the CLI in gentle-engram-pi" >&2
        exit 1
      }
      touch "$out"
    '';

  # The standalone launcher package itself: the binary `providers.pi.launcher`
  # puts on PATH. `--help` short-circuits before any Pi resolution, so this
  # can answer in a sandbox that deliberately carries no `pi` on PATH -- the
  # launcher resolves `pi` itself at boot and reports a missing one.
  gentleShellLauncherAnswersHelpWithoutPi =
    let
      launcher = self.packages.${system}.gentle-shell;
    in
    pkgs.runCommandLocal "gentle-ai-check-gentle-shell-launcher-help"
      { nativeBuildInputs = [ launcher ]; }
      ''
        set -euo pipefail

        if command -v pi >/dev/null 2>&1; then
          echo "the check sandbox unexpectedly has a pi on PATH" >&2
          exit 1
        fi

        # Since 4.3.0 the help opens with notes ahead of the usage line, so
        # only the usage line's presence is asserted, not its position.
        output="$(gentle-shell --help 2>&1)"
        printf '%s\n' "$output" | grep -q '^Usage: gentle-shell' || {
          echo "gentle-shell --help did not print its usage line:" >&2
          printf '%s\n' "$output" >&2
          exit 1
        }

        touch "$out"
      '';

  # Both channel builds run the packaged Pi 1.12.0 (packages/pi-coding-agent.nix)
  # through GENTLE_SHELL_PI rather than whatever peer their own lockfile pins:
  # the channel this flake ships still pins 1.5.2 while gentle-shell v5.0.0 asks
  # for 1.6.0, so the newer runtime is carried until that package lands. `--version`
  # reports the Pi it resolved without booting a session, so a scratch HOME and
  # no network are enough.
  gentleShellLauncherRunsPackagedPi =
    pkgs.runCommandLocal "gentle-ai-check-gentle-shell-launcher-pi-version"
      {
        launchers = [
          self.packages.${system}.gentle-shell
          self.packages.${system}.gentle-shell-main
        ];
        pi = self.packages.${system}.pi-coding-agent;
      }
      ''
        set -euo pipefail
        export HOME="$PWD/home"
        mkdir -p "$HOME"

        for launcher in $launchers; do
          output="$("$launcher/bin/gentle-shell" --link --version 2>&1)"
          printf '%s\n' "$output" | grep -qx 'pi 1.12.0' || {
            echo "$launcher does not run Pi 1.6.0:" >&2
            printf '%s\n' "$output" >&2
            exit 1
          }
        done

        version="$("$pi/bin/pi" --version 2>&1)"
        [ "$version" = 1.12.0 ] || {
          echo "pi-coding-agent --version printed: $version" >&2
          exit 1
        }

        touch "$out"
      '';

  # Both channel builds carry the Gentle AI runtime their package resolves
  # without a download: `resolveGentleAiBinary()`, imported from the store
  # exactly as the launcher imports it, returns the package-local binary
  # rather than throwing package-local-binary-missing. The packages' own
  # install checks prove the same at build time; this keeps it asserted
  # against what the flake exports, and runs the binary it resolved.
  gentleShellLauncherCarriesGentleAiRuntime =
    pkgs.runCommandLocal "gentle-ai-check-gentle-shell-launcher-runtime"
      {
        nativeBuildInputs = [ pkgs.nodejs ];
        launchers = [
          self.packages.${system}.gentle-shell
          self.packages.${system}.gentle-shell-main
        ];
      }
      ''
        set -euo pipefail
        export HOME="$PWD/home"
        mkdir -p "$HOME"

        for launcher in $launchers; do
          binary="$(node --input-type=module -e '
            const { resolveGentleAiBinary } = await import(process.argv[1]);
            process.stdout.write(resolveGentleAiBinary());
          ' "$launcher/lib/gentle-shell/runtime/gentle-ai-binary.mjs")"
          case "$binary" in
            "$launcher"/lib/gentle-shell/.gentle-ai/v*/gentle-ai) ;;
            *)
              echo "$launcher resolved Gentle AI outside its package root: $binary" >&2
              exit 1
              ;;
          esac
          "$binary" version >/dev/null 2>&1 || "$binary" --version >/dev/null 2>&1 || {
            echo "the resolved Gentle AI binary in $launcher does not run" >&2
            exit 1
          }
        done

        touch "$out"
      '';

  # gentle-shell-gpui finds the gentle-pi package (and Pi's own) by reading its
  # launcher: the shell wrapper's quoted Node script, then the package.json above
  # it. An unquoted flag leaves that resolver with nothing and the window reports
  # "Couldn't find the gentle-pi package".
  gentleShellLauncherPackageResolvable =
    pkgs.runCommandLocal "gentle-ai-check-gentle-shell-launcher-package" { }
      ''
        set -euo pipefail

        package_of() {
          local bin="$1" want="$2" script dir name
          script="$(grep -oE '"[^"]*\.(m|c)?js"' "$bin" | head -1 | tr -d '"')"
          [ -n "$script" ] || {
            echo "$bin names no quoted Node script, so its package root cannot be found" >&2
            return 1
          }
          dir="$(dirname "$script")"
          while [ "$dir" != "/" ] && [ ! -f "$dir/package.json" ]; do
            dir="$(dirname "$dir")"
          done
          [ -f "$dir/package.json" ] || {
            echo "no package.json above $script" >&2
            return 1
          }
          name="$(grep -m1 -oE '"name"[[:space:]]*:[[:space:]]*"[^"]*"' "$dir/package.json" | sed -E 's/.*"([^"]*)"$/\1/')"
          [ "$name" = "$want" ] || {
            echo "$bin runs $script in package $name, wanted $want" >&2
            return 1
          }
        }

        package_of ${self.packages.${system}.gentle-shell}/bin/gentle-shell gentle-pi
        package_of ${self.packages.${system}.gentle-shell-main}/bin/gentle-shell gentle-pi
        package_of ${self.packages.${system}.pi-coding-agent}/bin/pi @earendil-works/pi-coding-agent

        touch "$out"
      '';

  # Engram's cloud sync is environment only: `engram mcp` and `engram serve`
  # start autosync from ENGRAM_CLOUD_AUTOSYNC, ENGRAM_CLOUD_SERVER and
  # ENGRAM_CLOUD_TOKEN, and every client runs the `engram` on PATH. Declaring a
  # server therefore wraps the installed binary, which reads the token from a
  # runtime file so it never enters the store, and leaves any value the caller
  # already exported in place. A fake engram that prints what it received
  # stands in for the real one, so the check proves the environment and the
  # forwarded arguments and exit code rather than a network round trip.
  engramCloudSyncWrapsTheInstalledBinary =
    let
      fakeEngram = pkgs.writeShellScriptBin "engram" ''
        printf 'server=%s\nautosync=%s\ntoken=%s\nargs=%s\n' \
          "''${ENGRAM_CLOUD_SERVER-<unset>}" "''${ENGRAM_CLOUD_AUTOSYNC-<unset>}" \
          "''${ENGRAM_CLOUD_TOKEN-<unset>}" "$*"
        exit 3
      '';

      engramFor =
        cloud:
        let
          configuration = evaluate [
            {
              programs.gentle-ai = {
                enable = true;
                providers.opencode.enable = true;
                components.engram = {
                  enable = true;
                  package = fakeEngram;
                  inherit cloud;
                };
              };
            }
          ];
        in
        lib.findSingle (
          package: lib.hasPrefix "engram" (package.name or "")
        ) null null configuration.config.home.packages;

      # Home Manager throws on a failed assertion before `config` is readable,
      # so the messages come from the same modules evaluated without that
      # check, which is what modules/default.nix does internally.
      failedAssertions =
        modules:
        let
          hmLib = import "${home-manager}/modules/lib/stdlib-extended.nix" lib;
          raw = hmLib.evalModules {
            modules = [
              module
              {
                home.username = "test-user";
                home.homeDirectory = "/home/test-user";
                home.stateVersion = "26.05";
              }
            ]
            ++ modules
            ++ import "${home-manager}/modules/modules.nix" {
              inherit pkgs;
              lib = hmLib;
            };
            class = "homeManager";
            specialArgs.modulesPath = "${home-manager}/modules";
          };
        in
        map (assertion: assertion.message) (
          lib.filter (assertion: !assertion.assertion) raw.config.assertions
        );

      withCloud = cloud: [
        {
          programs.gentle-ai = {
            enable = true;
            providers.opencode.enable = true;
            components.engram = {
              enable = true;
              inherit cloud;
            };
          };
        }
      ];

      # The builder creates this absolute runtime file after evaluation. It is
      # outside the store, like a sops-nix or agenix secret path.
      fromRuntimeFile = engramFor {
        server = "https://engram.example.test";
        tokenFile = "/tmp/gentle-ai-check-engram-cloud-token";
      };
      missingFile = engramFor {
        server = "https://engram.example.test";
        tokenFile = "/nonexistent/engram-token";
      };
      directoryFile = engramFor {
        server = "https://engram.example.test";
        tokenFile = "/dev";
      };
      manualSync = engramFor {
        server = "https://engram.example.test";
        autosync = false;
      };
      noServer = engramFor { };
    in
    assert noServer.outPath == fakeEngram.outPath;
    assert fromRuntimeFile.outPath != fakeEngram.outPath;
    assert lib.getExe fromRuntimeFile == "${fromRuntimeFile}/bin/engram";
    assert
      failedAssertions (withCloud {
        tokenFile = "/run/user/1000/secrets/engram";
      }) == [
        "programs.gentle-ai.components.engram.cloud.tokenFile is set without cloud.server: the token has no server to authenticate against"
      ];
    assert
      failedAssertions (withCloud {
        server = "https://engram.example.test";
        tokenFile = "secrets/engram";
      }) == [
        "programs.gentle-ai.components.engram.cloud.tokenFile = \"secrets/engram\" must be an absolute path read at run time"
      ];
    assert
      failedAssertions (withCloud {
        server = "https://engram.example.test";
        tokenFile = "/nix/store/0000-engram-token";
      }) == [
        "programs.gentle-ai.components.engram.cloud.tokenFile = \"/nix/store/0000-engram-token\" is inside the Nix store, which every user can read; point it at a runtime secret such as a sops-nix or agenix path"
      ];
    assert
      failedAssertions (withCloud {
        server = "engram.example.test";
      }) == [
        "programs.gentle-ai.components.engram.cloud.server = \"engram.example.test\" must be an http:// or https:// URL"
      ];
    assert
      failedAssertions [
        {
          programs.gentle-ai = {
            enable = true;
            providers.opencode.enable = true;
            components.skills = {
              enable = true;
              cloud.server = "https://engram.example.test";
            };
          };
        }
      ] == [
        "programs.gentle-ai.components.skills.release, .package or .cloud is refused: only components.engram reads them"
      ];
    pkgs.runCommandLocal "gentle-ai-check-engram-cloud-sync"
      {
        inherit
          directoryFile
          fromRuntimeFile
          missingFile
          manualSync
          ;
      }
      ''
        set +e -uo pipefail

        expect() {
          local name="$1" wantStatus="$2" wantOut="$3" wantErr="$4"
          if [ "$status" != "$wantStatus" ]; then
            echo "$name: exit $status, want $wantStatus" >&2; exit 1
          fi
          if [ "$(cat out)" != "$wantOut" ]; then
            echo "$name: stdout differs:" >&2; cat out >&2; exit 1
          fi
          if [ "$(cat err)" != "$wantErr" ]; then
            echo "$name: stderr differs:" >&2; cat err >&2; exit 1
          fi
        }

        printf 'tok-123\n' > /tmp/gentle-ai-check-engram-cloud-token
        "$fromRuntimeFile/bin/engram" mcp --tools=agent >out 2>err
        status=$?
        expect "token from file" 3 "$(printf 'server=https://engram.example.test\nautosync=1\ntoken=tok-123\nargs=mcp --tools=agent')" ""

        ENGRAM_CLOUD_SERVER=https://other.test ENGRAM_CLOUD_AUTOSYNC=0 \
          ENGRAM_CLOUD_TOKEN=env-tok "$fromRuntimeFile/bin/engram" sync --cloud >out 2>err
        status=$?
        expect "explicit environment wins" 3 "$(printf 'server=https://other.test\nautosync=0\ntoken=env-tok\nargs=sync --cloud')" ""

        ENGRAM_CLOUD_SERVER= ENGRAM_CLOUD_AUTOSYNC= ENGRAM_CLOUD_TOKEN= \
          "$fromRuntimeFile/bin/engram" mcp >out 2>err
        status=$?
        expect "explicit empty environment wins" 3 "$(printf 'server=\nautosync=\ntoken=\nargs=mcp')" ""

        "$missingFile/bin/engram" mcp </dev/null >out 2>err
        status=$?
        expect "unreadable token file" 3 \
          "$(printf 'server=https://engram.example.test\nautosync=1\ntoken=<unset>\nargs=mcp')" \
          "engram: cloud token file /nonexistent/engram-token is not readable; cloud sync will not authenticate"

        "$directoryFile/bin/engram" mcp </dev/null >out 2>err
        status=$?
        expect "directory token path" 3 \
          "$(printf 'server=https://engram.example.test\nautosync=1\ntoken=<unset>\nargs=mcp')" \
          "engram: cloud token file /dev is not readable; cloud sync will not authenticate"

        "$manualSync/bin/engram" sync --cloud </dev/null >out 2>err
        status=$?
        expect "autosync off" 3 "$(printf 'server=https://engram.example.test\nautosync=<unset>\ntoken=<unset>\nargs=sync --cloud')" ""

        touch "$out"
      '';

  # The launcher option is opt-in in both directions: enabling it puts the
  # launcher in home.packages (through the module's existing assembly), and
  # leaving it at its default puts nothing there. Both halves are asserted at
  # eval time, where the packages are derivations to compare rather than
  # paths to guess; the runCommand then proves the selected entry is really
  # the executable the launcher ships.
  gentleShellLauncherOptionControlsHomePackages =
    let
      configurationFor =
        extra:
        evaluate [
          {
            programs.gentle-ai = lib.recursiveUpdate {
              enable = true;
            } extra;
          }
        ];

      launcherOf =
        configuration:
        lib.findSingle (
          package: (package.pname or "") == "gentle-shell"
        ) null null configuration.config.home.packages;

      enabled = configurationFor {
        providers.pi.enable = true;
        providers.pi.launcher.enable = true;
      };
      disabled = configurationFor { providers.pi.enable = true; };

      selected = launcherOf enabled;
    in
    assert launcherOf disabled == null;
    assert selected != null;
    pkgs.runCommandLocal "gentle-ai-check-gentle-shell-launcher-option" { inherit selected; } ''
      test -x "$selected/bin/gentle-shell" || {
        echo "the launcher entry in home.packages has no executable bin/gentle-shell" >&2
        exit 1
      }
      touch "$out"
    '';

  # With the launcher enabled, Pi provisions gentle-pi from the launcher's own
  # package root, so plain `pi` and `gentle-shell --link` load one copy and the
  # launcher sees a path declaration resolving to itself instead of injecting
  # a second one. Disabled, the channel source is untouched. Both channels are
  # covered, since only the disabled case differs between them. The rendered
  # retirement rules must follow: the launcher path is what has to be present
  # before npm or git spellings go, and a launcher path left behind by an
  # earlier generation is displaced once the launcher is off again.
  gentleShellLauncherProvisionsGentlePiFromItself =
    let
      configurationFor =
        release: launcher:
        evaluate [
          {
            programs.gentle-ai = {
              enable = true;
              providers.pi = {
                enable = true;
                provisionPackages = true;
                inherit release;
                launcher.enable = launcher;
              };
            };
          }
        ];
      overridesOf =
        release: launcher:
        (configurationFor release launcher).config.programs.gentle-ai.piProvisionOverrides.gentle-pi;
      launcherPathOf =
        release:
        "${
          self.packages.${system}.${if release == "stable" then "gentle-shell" else "gentle-shell-main"}
        }/lib/gentle-shell";

      stableEnabled = configurationFor "stable" true;
      stableDisabled = configurationFor "stable" false;
    in
    assert overridesOf "stable" true == launcherPathOf "stable";
    assert overridesOf "main" true == launcherPathOf "main";
    assert overridesOf "stable" false == "npm:gentle-pi@5.8.0";
    assert overridesOf "main" false == gentleShellMainSource;
    pkgs.runCommandLocal "gentle-ai-check-gentle-shell-launcher-provisions-gentle-pi"
      {
        enabledActivation = stableEnabled.config.home.activationPackage;
        disabledActivation = stableDisabled.config.home.activationPackage;
        launcherPath = launcherPathOf "stable";
      }
      ''
        set -euo pipefail

        test -f "$launcherPath/package.json" || {
          echo "the launcher path gentle-pi is provisioned from is not a package root" >&2
          exit 1
        }
        grep -qF "\"keep\":\"$launcherPath\",\"type\":\"package\",\"wanted\":\"$launcherPath\"" "$enabledActivation/activate" || {
          echo "the launcher did not render a package rule keeping its own path" >&2
          exit 1
        }
        grep -qF "\"name\":\"gentle-pi\",\"type\":\"npm\",\"wanted\":\"$launcherPath\"" "$enabledActivation/activate" || {
          echo "the launcher did not render the guarded npm gentle-pi retirement rule" >&2
          exit 1
        }
        grep -qF '"patterns":["-gentle-shell-[^/]*/lib/gentle-shell$"],"type":"local","wanted":"npm:gentle-pi@5.8.0"' "$disabledActivation/activate" || {
          echo "the disabled launcher did not render the rule retiring a leftover launcher path" >&2
          exit 1
        }

        touch "$out"
      '';

  # The eval-level assertions this check replaced used to reject a misplaced
  # field before it ever reached Gentle AI. `misplacedProfilesNoLongerRejectedAtEval`
  # proves half of what they proved -- that Nix now accepts the document -- and
  # this proves the other half: the renderer itself still catches the mistake,
  # at build time, against the immutable document, and names it in a
  # diagnostic rather than staying silent.
  rendererSurfacesUnsupportedProviderMistakes =
    let
      gentleAi = (evaluate [ minimal ]).config.programs.gentle-ai.package;
      documentFor =
        providers:
        (evaluate [
          {
            programs.gentle-ai = {
              enable = true;
              inherit providers;
            };
          }
        ]).config.programs.gentle-ai.document;
      cases = {
        profiles = {
          code = "config.provider.profiles.retired";
          document = documentFor {
            claude-code.enable = true;
            claude-code.profiles.cheap.orchestrator = {
              provider = "anthropic";
              model = "claude-haiku";
            };
          };
        };
        models = {
          code = "config.provider.models.unsupported-provider";
          document = documentFor {
            gemini-cli = {
              enable = true;
              models.orchestrator.model = "gemini-pro";
            };
          };
        };
        # modelFamily left the contract altogether when Pi's routing moved
        # into gentle-nix, so a document that still carries it is an unknown
        # field rather than an unsupported provider.
        modelFamily = {
          code = "config.document.unknown-field";
          document = documentFor {
            claude-code = {
              enable = true;
              modelFamily = "codex";
            };
          };
        };
      };
    in
    pkgs.runCommandLocal "gentle-ai-check-renderer-surfaces-mistakes"
      { nativeBuildInputs = [ gentleAi ]; }
      ''
        set -euo pipefail
        ${lib.concatStringsSep "\n" (
          lib.mapAttrsToList (name: case: ''
            mkdir -p "$PWD/home-${name}"
            if gentle-ai config render --config ${pkgs.writeText "gentle-ai-bad-document-${name}.json" (builtins.toJSON case.document)} --home "$PWD/home-${name}" --destination "$PWD/home-${name}" --stage "$PWD/stage-${name}" > ${name}.out 2>&1
            then
              echo "the renderer accepted a document naming ${name}, expected a ${case.code} diagnostic:" >&2
              cat ${name}.out >&2
              exit 1
            fi
            grep -q ${lib.escapeShellArg case.code} ${name}.out || {
              echo "the renderer's diagnostic did not name ${case.code}:" >&2
              cat ${name}.out >&2
              exit 1
            }
          '') cases
        )}
        touch "$out"
      '';

  # Layering is what makes the harness editable: an entry must be able to add a
  # file Gentle AI does not ship and to replace one it does.
  ownContentLayersOverTheRender = treeCheck "extra-files" ''
    grep -q "OWN-SKILL" "$rendered/tree/.config/opencode/skills/check-own/SKILL.md"
    grep -q "OVERRIDDEN" "$rendered/tree/.claude/agents/check-apply.md"
  '';

  # A tool that registers itself inside a file Gentle AI also writes must arrive
  # without either one overwriting the other, and the merged result has to be
  # readable: the merger keeps its output private everywhere else, because
  # everywhere else it is writing a credential.
  registeredContentMergesIntoTheRender = treeCheck "extra-files-merge" ''
    settings="$rendered/tree/.claude/settings.json"

    grep -q "OWN-SETTING" "$settings" || { echo "the merged content did not arrive" >&2; exit 1; }
    grep -q "outputStyle\|permissions\|hooks" "$settings" || { echo "the rendered settings were replaced" >&2; exit 1; }
    test -r "$settings" || { echo "the merged file is unreadable" >&2; exit 1; }
  '';

  # A role the document declared must reach every client that expresses roles,
  # under the name the document rendered it as.
  declaredRoleReachesEveryAdapter = treeCheck "declared-role" ''
    test -f "$rendered/tree/.claude/agents/check-orchestrator.md"
    grep -q "check-apply" "$rendered/tree/.claude/agents/check-orchestrator.md"
    grep -q "check-orchestrator" "$rendered/tree/.config/opencode/opencode.json"
    grep -q "check-apply" "$rendered/tree/.config/opencode/opencode.json"
  '';

  # `programs.gentle-ai.permissions` is not something the document itself
  # carries any more: `gentle-nix permissions` unions it into
  # `.claude/settings.json` as post-processing of the tree instead (see
  # internal/permissions and the `gentle-nix permissions` invocation in
  # modules/home-manager.nix's `overlaid`). This proves both the union (a
  # declared entry the shipped overlay already denies is not duplicated,
  # one it does not mention is appended) and that the shipped overlay's own
  # entries survive.
  declaredPermissionRulesUnionOntoClaudeSettings =
    let
      withPermissions = evaluate [
        {
          programs.gentle-ai = {
            enable = true;
            providers.claude-code.enable = true;
            permissions = {
              allow = [ "Bash(git *)" ];
              deny = [
                "Read(.env)" # already in the shipped overlay -- must not duplicate
                "Read(.ssh/*)" # new -- must be appended
              ];
              ask = [ "Bash(rm *)" ];
            };
          };
        }
      ];
      tree = withPermissions.config.programs.gentle-ai.rendered;
    in
    pkgs.runCommandLocal "gentle-ai-check-declared-permissions" { inherit tree; } ''
      set -euo pipefail
      settings="$tree/tree/.claude/settings.json"
      test -f "$settings" || { echo "settings.json was not written" >&2; exit 1; }

      grep -qF '"bypassPermissions"' "$settings" || {
        echo "the shipped permissions overlay is missing:" >&2
        cat "$settings" >&2
        exit 1
      }
      grep -qF '"Read(.env)"' "$settings" || {
        echo "a shipped deny entry did not survive:" >&2
        cat "$settings" >&2
        exit 1
      }
      test "$(grep -oF '"Read(.env)"' "$settings" | wc -l)" -eq 1 || {
        echo "a rule already in the shipped overlay was duplicated instead of unioned:" >&2
        cat "$settings" >&2
        exit 1
      }
      grep -qF '"Read(.ssh/*)"' "$settings" || {
        echo "the declared deny entry was not appended:" >&2
        cat "$settings" >&2
        exit 1
      }
      grep -qF '"Bash(git *)"' "$settings" || {
        echo "the declared allow entry did not reach settings.json:" >&2
        cat "$settings" >&2
        exit 1
      }
      grep -qF '"Bash(rm *)"' "$settings" || {
        echo "the declared ask entry did not reach settings.json:" >&2
        cat "$settings" >&2
        exit 1
      }
      touch "$out"
    '';

  # `providers.<id>.skills` is not something the document itself can carry
  # per client either -- its own `skills` field is one flat list shared by
  # every client. Gentle AI stages the union of every client's resolved set
  # into every client's directory, and `gentle-nix skills` then prunes each
  # one back to what it actually resolves to (see internal/skills and the
  # `gentle-nix skills` invocation in modules/home-manager.nix's
  # `overlaid`). This proves a client with its own assignment keeps only
  # that assignment, while a client with none keeps the flat set.
  declaredSkillScopingPrunesPerClient =
    let
      scoped = evaluate [
        {
          programs.gentle-ai = {
            enable = true;
            providers = {
              claude-code.enable = true;
              opencode = {
                enable = true;
                skills = [ "go-testing" ];
              };
            };
            skills = {
              go-testing.enable = true;
              cognitive-doc-design.enable = true;
            };
          };
        }
      ];
      tree = scoped.config.programs.gentle-ai.rendered;
    in
    pkgs.runCommandLocal "gentle-ai-check-declared-skill-scoping" { inherit tree; } ''
      set -euo pipefail
      test -d "$tree/tree/.claude/skills/go-testing" || {
        echo "claude-code (flat set) is missing go-testing" >&2
        exit 1
      }
      test -d "$tree/tree/.claude/skills/cognitive-doc-design" || {
        echo "claude-code (flat set) is missing cognitive-doc-design" >&2
        exit 1
      }
      test -d "$tree/tree/.config/opencode/skills/go-testing" || {
        echo "opencode is missing the skill named in its own assignment" >&2
        exit 1
      }
      test -d "$tree/tree/.config/opencode/skills/cognitive-doc-design" && {
        echo "opencode kept a skill outside its own assignment; pruning did not run" >&2
        exit 1
      }
      touch "$out"
    '';

  # An exclusion or assignment alone must not prune an unassigned client to
  # nothing; compared against a baseline render, not a hardcoded id list.
  declaredSkillScopingKeepsDefaultSetWhenFlatIsUndeclared =
    let
      baseCfg = {
        programs.gentle-ai.enable = true;
        programs.gentle-ai.providers.claude-code.enable = true;
      };
      renderOf =
        extra: (evaluate [ (lib.recursiveUpdate baseCfg extra) ]).config.programs.gentle-ai.rendered;
      baselineTree = renderOf { };
      exclusionTree = renderOf { programs.gentle-ai.skills.go-testing.enable = false; };
      assignmentTree = renderOf {
        programs.gentle-ai.providers.opencode = {
          enable = true;
          skills = [ "go-testing" ];
        };
      };
    in
    pkgs.runCommandLocal "gentle-ai-check-declared-skill-scoping-defaults"
      { inherit baselineTree exclusionTree assignmentTree; }
      ''
        set -euo pipefail
        list() { find "$1" -mindepth 1 -maxdepth 1 -type d -printf '%f\n' | sort; }
        fail() { echo "$1" >&2; exit 1; }

        baseline="$(list "$baselineTree/tree/.claude/skills")"
        want_excl="$(printf '%s\n' "$baseline" | grep -vFx "go-testing" || true)"
        [ "$(list "$exclusionTree/tree/.claude/skills")" = "$want_excl" ] || fail "exclusions-only did not keep the default set minus the excluded skill"
        [ "$(list "$assignmentTree/tree/.claude/skills")" = "$baseline" ] || fail "assignment-only pruned claude-code's own default set"
        test -d "$assignmentTree/tree/.config/opencode/skills/go-testing" || fail "opencode is missing the skill named in its own assignment"

        touch "$out"
      '';

  # Renaming or defining roles is not something Gentle AI does imperatively,
  # so a declared role must never reach the document at all: `gentle-nix
  # roles` renders it as post-processing of the tree `gentle-ai config
  # render` already produced instead (see internal/roles and the
  # `gentle-nix roles` invocation in modules/home-manager.nix's `overlaid`).
  # `declaredRoleReachesEveryAdapter` above proves the rendered bytes did
  # not change; this proves the path they take there did.
  rolesNeverReachTheDocument =
    pkgs.runCommandLocal "gentle-ai-check-roles-not-in-document"
      { document = builtins.toJSON configured.config.programs.gentle-ai.document; }
      ''
        if grep -q '"roles"' <<<"$document"; then
          echo "the document still carries a \"roles\" field:" >&2
          echo "$document" >&2
          exit 1
        fi
        touch "$out"
      '';

  # Mirrors the pinned fork's own `config.role.unsupported-adapter` refusal:
  # a role gentle-nix cannot express for every enabled client is a mistake
  # worth naming at eval time, the same way `programs.gentle-ai.roles`'s own
  # assertion in modules/home-manager.nix does.
  rolesWithAnUnsupportedAdapterAreRejected =
    let
      withRolesAndGeminiCli = {
        programs.gentle-ai = {
          enable = true;
          providers = {
            opencode.enable = true;
            gemini-cli.enable = true;
          };
          roles.orchestrator = { };
        };
      };
    in
    pkgs.runCommandLocal "gentle-ai-check-roles-unsupported-adapter-rejected" { } ''
      set -euo pipefail
      ${lib.optionalString (accepted [ withRolesAndGeminiCli ]) ''
        echo "a role declared alongside gemini-cli was accepted, expected an eval refusal naming it" >&2
        exit 1
      ''}
      touch "$out"
    '';

  # Wiring a user-declared MCP server is not something Gentle AI does
  # imperatively either, so it must never reach the document at all:
  # `gentle-nix mcp` (and, for codex, the module's own TOML merger) render it
  # as post-processing of the tree `gentle-ai config render` already
  # produced instead -- see internal/mcp, mcpSpecBody, codexMcpServers and
  # the `gentle-nix mcp` / codex TOML invocations in
  # modules/home-manager.nix's `overlaid`. This proves every adapter's own
  # shape lands with the right bytes, that a provider's own `mcpServers`
  # block fully replaces the flat set for that provider only, and that
  # codex -- the one adapter excluded from `gentle-nix mcp` -- still gets
  # its servers through the TOML merger.
  mcpRendersIntoTree =
    let
      mcpConfiguration = evaluate [
        {
          programs.gentle-ai = {
            enable = true;
            mcpServers.atlas = {
              command = "atlas-mcp";
              args = [ "--flag" ];
            };
            providers = {
              claude-code.enable = true;
              opencode.enable = true;
              pi.enable = true;
              codex.enable = true;
              cursor = {
                enable = true;
                mcpServers.only-cursor.command = "cursor-tool";
              };
            };
          };
        }
      ];
      mcpDocument = mcpConfiguration.config.programs.gentle-ai.document;
      mcpRendered = mcpConfiguration.config.programs.gentle-ai.rendered;
    in
    assert !(mcpDocument.selection ? mcpServers);
    assert lib.all (name: !((mcpDocument.selection.providers or { }).${name} or { } ? mcpServers)) (
      lib.attrNames (mcpDocument.selection.providers or { })
    );
    pkgs.runCommandLocal "gentle-ai-check-mcp-render-through" { inherit mcpRendered; } ''
      set -euo pipefail

      claude="$mcpRendered/tree/.claude/mcp/atlas.json"
      test -f "$claude" || { echo "claude-code's own MCP file was not rendered" >&2; exit 1; }
      grep -q '"command": "atlas-mcp"' "$claude" || { echo "claude-code did not get the flat server" >&2; exit 1; }
      grep -q '"enabled"' "$claude" && { echo "a plain adapter must never carry an enabled field" >&2; exit 1; }

      opencode="$mcpRendered/tree/.config/opencode/opencode.json"
      test -f "$opencode" || { echo "opencode's settings file was not rendered" >&2; exit 1; }
      grep -q '"atlas"' "$opencode" || { echo "opencode did not get the flat server" >&2; exit 1; }
      grep -q '"type": "local"' "$opencode" || { echo "opencode's entry is not OpenCode-shaped" >&2; exit 1; }
      grep -q '"enabled": true' "$opencode" || { echo "opencode's entry must always carry enabled" >&2; exit 1; }

      pi="$mcpRendered/tree/.pi/agent/mcp.json"
      test -f "$pi" || { echo "Pi's native MCP file was not rendered" >&2; exit 1; }
      grep -q '"atlas"' "$pi" || { echo "Pi did not get the flat server" >&2; exit 1; }
      test ! -e "$mcpRendered/tree/.pi/agent/mcp-adapter.json" || {
        echo "Pi rendered the retired MCP adapter config" >&2
        exit 1
      }

      codex="$mcpRendered/tree/.codex/config.toml"
      test -f "$codex" || { echo "Codex's config.toml was not rendered" >&2; exit 1; }
      grep -q 'mcp_servers.atlas' "$codex" || { echo "Codex did not get the flat server" >&2; exit 1; }
      grep -q 'atlas-mcp' "$codex" || { echo "Codex's server command was not written" >&2; exit 1; }

      cursor="$mcpRendered/tree/.cursor/mcp.json"
      test -f "$cursor" || { echo "cursor's own MCP file was not rendered" >&2; exit 1; }
      grep -q '"only-cursor"' "$cursor" || { echo "cursor's own server is missing" >&2; exit 1; }
      grep -q '"atlas"' "$cursor" && {
        echo "cursor's own mcpServers block should fully replace the flat set" >&2
        exit 1
      }

      touch "$out"
    '';

  # Mirrors the pinned fork's own set of MCP-capable adapters: a server
  # gentle-nix cannot express for every enabled client is a mistake worth
  # naming at eval time, the same way `programs.gentle-ai.roles`'s own
  # assertion does.
  mcpWithAnUnsupportedAdapterIsRejected =
    let
      # "some-unmodeled-client" is not a real Gentle AI client -- providers
      # is a free-form attrsOf, so this stands in for any client
      # mcpCapableProviders does not name. hermes and the OS-variant IDE
      # clients (windsurf, trae-ide, vscode-copilot, antigravity) are all
      # MCP-capable now (see internal/mcp's own package doc); rejecting an
      # OS-variant client with no clientLocations path is covered by
      # mcpVSCodeCopilotAndTraeIDENeedAPathOverride below instead.
      withMcpAndUnmodeledClient = {
        programs.gentle-ai = {
          enable = true;
          mcpServers.atlas.command = "atlas-mcp";
          providers = {
            opencode.enable = true;
            some-unmodeled-client.enable = true;
          };
        };
      };
    in
    pkgs.runCommandLocal "gentle-ai-check-mcp-unsupported-adapter-rejected" { } ''
      set -euo pipefail
      ${lib.optionalString (accepted [ withMcpAndUnmodeledClient ]) ''
        echo "an MCP server declared alongside an unmodeled client was accepted, expected an eval refusal naming it" >&2
        exit 1
      ''}
      touch "$out"
    '';

  # Proves the OS-variant clientLocations wiring actually reaches the
  # rendered tree, not just that gentle-nix's own internal/mcp,
  # internal/settings and internal/skills unit tests accept an override:
  # vscode-copilot's settings, windsurf's MCP server and antigravity's skill
  # pruning all have to land at exactly the Linux path
  # modules/home-manager.nix's clientLocations names (this check runs on
  # x86_64-linux/aarch64-linux, so pkgs.stdenv.hostPlatform.isDarwin is
  # false and clientLocationsForOS resolves to clientLocations.linux).
  osVariantClientLocationsRenderThrough =
    let
      osVariantConfiguration = evaluate [
        {
          programs.gentle-ai = {
            enable = true;
            providers = {
              claude-code.enable = true;
              vscode-copilot = {
                enable = true;
                settings.checkOwnSetting = "vscode-value";
              };
              windsurf = {
                enable = true;
                mcpServers.atlas.command = "atlas-mcp";
              };
              antigravity = {
                enable = true;
                skills = [ "go-testing" ];
              };
            };
            skills = {
              go-testing.enable = true;
              cognitive-doc-design.enable = true;
            };
          };
        }
      ];
      osVariantTree = osVariantConfiguration.config.programs.gentle-ai.rendered;
    in
    pkgs.runCommandLocal "gentle-ai-check-os-variant-client-locations" { inherit osVariantTree; } ''
      set -euo pipefail

      vscodeSettings="$osVariantTree/tree/.config/Code/User/settings.json"
      test -f "$vscodeSettings" || {
        echo "vscode-copilot's settings were not rendered at its Linux path" >&2
        exit 1
      }
      grep -q 'vscode-value' "$vscodeSettings" || {
        echo "vscode-copilot's declared setting is missing" >&2
        exit 1
      }

      windsurfMcp="$osVariantTree/tree/.codeium/windsurf/mcp_config.json"
      test -f "$windsurfMcp" || {
        echo "windsurf's MCP server was not rendered at its Linux path" >&2
        exit 1
      }
      grep -q 'atlas-mcp' "$windsurfMcp" || {
        echo "windsurf's declared MCP server is missing" >&2
        exit 1
      }

      test -d "$osVariantTree/tree/.gemini/config/skills/go-testing" || {
        echo "antigravity is missing the skill named in its own assignment" >&2
        exit 1
      }
      test -d "$osVariantTree/tree/.gemini/config/skills/cognitive-doc-design" && {
        echo "antigravity kept a skill outside its own assignment; pruning did not run in its Linux skills dir" >&2
        exit 1
      }

      touch "$out"
    '';

  # clientLocations (lib/client-locations.nix) is plain data with no pkgs
  # dependency, so this asserts both OS tables directly at eval time rather
  # than cross-evaluating the whole module for a second platform. Every
  # client's settings/MCP path (and skills dir, where one is declared) must
  # be present under both "linux" and "darwin", so a client added for one
  # OS is never silently missing the other.
  clientLocationsTableIsWellFormed =
    let
      clientLocations = import ../lib/client-locations.nix;
      osKeys = [
        "linux"
        "darwin"
      ];
      requiredFields = {
        vscode-copilot = [
          "settings"
          "mcp"
        ];
        windsurf = [
          "settings"
          "mcp"
          "skills"
        ];
        trae-ide = [
          "settings"
          "mcp"
          "skills"
        ];
        antigravity = [
          "settings"
          "mcp"
          "skills"
        ];
        hermes = [ "mcp" ];
      };
      missing = lib.concatMap (
        os:
        lib.concatMap (
          client:
          let
            entry = clientLocations.${os}.${client} or { };
            absentFields = lib.filter (field: !(entry ? ${field})) requiredFields.${client};
          in
          lib.optional (
            absentFields != [ ]
          ) "${os}.${client} is missing ${lib.concatStringsSep ", " absentFields}"
        ) (lib.attrNames requiredFields)
      ) osKeys;
    in
    assert lib.all (os: clientLocations ? ${os}) osKeys;
    assert missing == [ ];
    pkgs.runCommandLocal "gentle-ai-check-client-locations-well-formed" { } ''
      touch "$out"
    '';

  # Rendered content records absolute paths to its own files. They have to name
  # the home directory the configuration is built for, never the build sandbox.
  contentNamesTheHomeDirectory = treeCheck "no-sandbox-paths" ''
    if grep -rl "$rendered" "$rendered/tree" >/dev/null 2>&1; then
      echo "rendered content names its own store path" >&2
      exit 1
    fi
  '';

  # The report Gentle AI produced is kept beside the tree so a consumer can see
  # what was rendered without re-running the renderer.
  manifestAccompaniesTheTree = treeCheck "manifest" ''
    test -s "$rendered/manifest.json"
    grep -q '"resources"' "$rendered/manifest.json"
  '';

  # A provider's own `settings` used to reach the document's top-level
  # `extensions` field for the pinned fork to merge; it no longer travels
  # through the document at all -- gentle-nix merges it itself, via
  # `gentle-nix settings`, in the overlay derivation (see providerSettings,
  # jsonProviderSettings and `overlaid` in modules/home-manager.nix). This
  # proves the document carries neither `extensions` nor a `packages`-style
  # leak for it, and that the real rendered tree still ends up with the same
  # nested values and all, a list carried through as a replacement rather
  # than something the merge could concatenate.
  providerSettingsMerge =
    let
      providerSettingsConfiguration = evaluate [
        {
          programs.gentle-ai = {
            enable = true;
            providers = {
              claude-code = {
                enable = true;
                settings = {
                  providerOnly = "provider-only";
                  nested = {
                    providerOnly = "nested-provider-only";
                    shared = "provider";
                    list = [ "provider-list" ];
                  };
                };
              };
              opencode = {
                enable = true;
                settings.providerOnly = "other-provider";
              };
            };
          };
        }
      ];
      document = providerSettingsConfiguration.config.programs.gentle-ai.document;
      providerSettingsRendered = providerSettingsConfiguration.config.programs.gentle-ai.rendered;
    in
    assert !(document ? extensions);
    treeCheck "provider-settings-merge" ''
      settings="${providerSettingsRendered}/tree/.claude/settings.json"
      grep -q 'provider-only' "$settings" || { echo "the provider setting was not rendered" >&2; exit 1; }
      grep -q 'nested-provider-only' "$settings" || { echo "the nested provider setting was not rendered" >&2; exit 1; }
      grep -q '"shared": "provider"' "$settings" || { echo "the nested shared setting was not rendered" >&2; exit 1; }
      grep -q 'provider-list' "$settings" || { echo "the provider list was not rendered" >&2; exit 1; }

      opencodeSettings="${providerSettingsRendered}/tree/.config/opencode/opencode.json"
      grep -q 'other-provider' "$opencodeSettings" || { echo "the other provider's own setting was not rendered" >&2; exit 1; }
    '';

  # `gentle-nix pi routing` now writes gentle-pi's own routing and profile
  # store instead of the pinned fork rendering it from the document (see
  # piRoutingSpecBody in modules/home-manager.nix); this proves the full
  # pipeline -- Home Manager evaluation through the `overlaid` derivation --
  # still produces the same three things an operator's declared
  # `providers.pi.{models,profiles,activeProfile}` used to render: the
  # profile store, the model routing, and the orchestrator defaults merged
  # into Pi's own settings.json.
  # A profile's `tier` and `fallbacks` are gentle-pi's own: another client
  # declaring them is refused rather than silently dropped. The same profile
  # without them stays accepted, so the refusal is about those fields alone.
  piProfileFieldsRefusedElsewhere =
    let
      withProfile = extra: [
        {
          programs.gentle-ai = {
            enable = true;
            providers.opencode = {
              enable = true;
              profiles.cheap = lib.recursiveUpdate {
                orchestrator = {
                  provider = "anthropic";
                  model = "claude-haiku";
                };
              } extra;
            };
          };
        }
      ];
    in
    assert accepted (withProfile { });
    assert accepted (withProfile {
      fallbacks."*" = [ ];
    });
    assert rejected (withProfile {
      fallbacks = {
        "*" = [ ];
        orchestrator = [
          {
            provider = "openai";
            model = "gpt-5.6";
          }
        ];
      };
    });
    assert rejected (withProfile {
      orchestrator.tier = "fast";
    });
    assert rejected (withProfile {
      phases.sdd-apply = {
        provider = "openai";
        model = "gpt-5.6";
        tier = "standard";
      };
    });
    assert rejected (withProfile {
      fallbacks."*" = [
        {
          provider = "openai";
          model = "gpt-5.6";
        }
      ];
    });
    pkgs.runCommandLocal "gentle-ai-check-pi-profile-fields-refused-elsewhere" { } "touch $out";

  piRoutingRendersIntoTree =
    let
      piRoutingConfiguration = evaluate [
        {
          programs.gentle-ai = {
            enable = true;
            providers.pi = {
              enable = true;
              activeProfile = "cheap";
              profiles.cheap = {
                orchestrator = {
                  provider = "anthropic";
                  model = "claude-haiku";
                  effort = "low";
                };
                phases.sdd-apply = {
                  provider = "openai";
                  model = "gpt-5.6";
                  effort = "medium";
                  tier = "fast";
                };
                fallbacks."*" = [
                  {
                    provider = "openai";
                    model = "gpt-5.6-mini";
                    effort = "low";
                  }
                ];
              };
              profiles.careful = {
                orchestrator = {
                  provider = "anthropic";
                  model = "claude-opus";
                };
                controlledEngineering = true;
              };
              models.sdd-verify = {
                thinking = "high";
                tier = "standard";
              };
            };
          };
        }
      ];
      piRoutingDocument = piRoutingConfiguration.config.programs.gentle-ai.document;
      piRoutingRendered = piRoutingConfiguration.config.programs.gentle-ai.rendered;
    in
    # The whole point of this move: none of what was just declared reaches
    # the document any more for pi -- in this configuration pi declares
    # nothing else, so its block is empty enough to drop from `providers`
    # entirely -- only the rendered tree gentle-nix wrote to directly.
    assert !((piRoutingDocument.selection.providers or { }) ? pi);
    pkgs.runCommandLocal "gentle-ai-check-pi-routing-render-through" { inherit piRoutingRendered; } ''
      set -euo pipefail
      profiles="$piRoutingRendered/tree/.pi/gentle-ai/profiles.json"
      models="$piRoutingRendered/tree/.pi/gentle-ai/models.json"
      settings="$piRoutingRendered/tree/.pi/agent/settings.json"

      test -f "$profiles" || { echo "profiles.json was not rendered" >&2; exit 1; }
      grep -q '"kind": "gentle-pi.agent_model_profiles"' "$profiles" || { echo "profiles.json has the wrong kind" >&2; exit 1; }
      grep -q '"active": "cheap"' "$profiles" || { echo "the active profile was not written" >&2; exit 1; }
      grep -q '"anthropic/claude-haiku"' "$profiles" || { echo "the orchestrator model was not written" >&2; exit 1; }
      grep -q '"openai/gpt-5.6"' "$profiles" || { echo "the phase assignment was not written" >&2; exit 1; }
      grep -q '"tier": "fast"' "$profiles" || { echo "the phase tier was not written into profiles.json" >&2; exit 1; }
      if grep -q 'gpt-5.6-mini' "$profiles"; then echo "a fallback chain leaked into profiles.json" >&2; exit 1; fi
      # gentle-pi's ProfileWorkflow is an object per profile name, beside the
      # profiles; a profile that declares nothing has no entry.
      workflow="$(${pkgs.jq}/bin/jq -c '.workflow' "$profiles")"
      test "$workflow" = '{"careful":{"orchestratorMode":"organic","controlledEngineering":true}}' \
        || { echo "Controlled Engineering was not written as gentle-pi reads it: $workflow" >&2; exit 1; }

      fallbacks="$piRoutingRendered/tree/.pi/gentle-ai/profile-fallbacks.json"
      test -f "$fallbacks" || { echo "profile-fallbacks.json was not rendered" >&2; exit 1; }
      grep -q '"kind": "gentle-pi.profile_model_fallbacks"' "$fallbacks" || { echo "profile-fallbacks.json has the wrong kind" >&2; exit 1; }
      grep -q '"model": "openai/gpt-5.6-mini"' "$fallbacks" || { echo "the fallback step was not written" >&2; exit 1; }

      test -f "$models" || { echo "models.json was not rendered" >&2; exit 1; }
      grep -q '"sdd-verify"' "$models" || { echo "the explicit model assignment was not rendered" >&2; exit 1; }
      grep -q '"tier": "standard"' "$models" || { echo "the explicit model tier was not rendered into models.json" >&2; exit 1; }
      grep -q '"orchestrator"' "$models" || { echo "the active profile's orchestrator entry was not rendered into models.json" >&2; exit 1; }

      test -f "$settings" || { echo "Pi settings.json was not rendered" >&2; exit 1; }
      grep -q '"defaultProvider": "anthropic"' "$settings" || { echo "the orchestrator default was not merged into Pi settings" >&2; exit 1; }
      grep -q '"defaultModel": "claude-haiku"' "$settings" || { echo "the orchestrator model default was not merged into Pi settings" >&2; exit 1; }

      touch "$out"
    '';

  # `gentle-nix pi routing` has to run before `gentle-nix settings` so a
  # declared `providers.pi.settings` value -- an operator's own decision --
  # keeps winning over a routing default at the same key, which is only a
  # fallback. This proves the ordering, not just each step in isolation.
  piRoutingOrchestratorDefaultsLoseToDeclaredSettings =
    let
      configuration = evaluate [
        {
          programs.gentle-ai = {
            enable = true;
            providers.pi = {
              enable = true;
              activeProfile = "cheap";
              profiles.cheap.orchestrator = {
                provider = "anthropic";
                model = "claude-haiku";
                effort = "low";
              };
              settings.defaultProvider = "declared-by-provider-settings";
            };
          };
        }
      ];
      rendered = configuration.config.programs.gentle-ai.rendered;
    in
    pkgs.runCommandLocal "gentle-ai-check-pi-routing-settings-precedence" { inherit rendered; } ''
      set -euo pipefail
      settings="$rendered/tree/.pi/agent/settings.json"
      grep -q '"defaultProvider": "declared-by-provider-settings"' "$settings" || {
        echo "an explicit providers.pi.settings value did not win over the routing default" >&2
        exit 1
      }
      grep -q '"defaultModel": "claude-haiku"' "$settings" || {
        echo "the routing default for a key providers.pi.settings never mentioned was dropped" >&2
        exit 1
      }
      touch "$out"
    '';

  # providers.pi.modelFamily/modelPreset fill Pi's routing from the pinned
  # gentle-ai build's own preset table via `gentle-ai config presets --json`
  # (see familyPresetFill in internal/pirouting). The pinned build has the
  # verb, so a pin that loses it fails here rather than at someone's
  # activation; the fill is also checked for the agents it must and must
  # not produce.
  piRoutingPresetFillAgainstPinnedGentleAi =
    let
      gentleAi = (evaluate [ minimal ]).config.programs.gentle-ai.package;
      gentleNixPackage = self.packages.${system}.gentle-nix;
    in
    pkgs.runCommandLocal "gentle-ai-check-pi-routing-preset-fill"
      {
        nativeBuildInputs = [
          gentleAi
          gentleNixPackage
        ];
      }
      ''
        set -euo pipefail
        gentle-ai config presets --provider codex --json > presets.json || {
          echo "the pinned gentle-ai build has no 'config presets' verb; Pi's preset fill needs it" >&2
          exit 1
        }
        cat > spec.json <<JSON
        { "modelFamily": "codex", "modelPreset": "recommended", "presets": "$PWD/presets.json" }
        JSON
        mkdir -p tree
        gentle-nix pi routing --tree "$PWD/tree" --spec spec.json
        test -s tree/.pi/gentle-ai/models.json || {
          echo "models.json was not written from the pinned build's own preset table" >&2
          exit 1
        }
        ${lib.getExe pkgs.jq} -e '
          has("sdd-apply") and has("sdd-proposal")
          and (has("default") | not) and (has("orchestrator") | not)
          and (.["sdd-apply"].model | startswith("openai-codex/"))
        ' tree/.pi/gentle-ai/models.json >/dev/null || {
          echo "the preset fill did not produce the expected Pi agents" >&2
          cat tree/.pi/gentle-ai/models.json >&2
          exit 1
        }
        touch "$out"
      '';

  # `gentle-nix pi models` writes Pi's own custom-provider overlay
  # (~/.pi/agent/models.json) from the declared providers.pi.modelProviders
  # (see piModelProvidersSpecBody in modules/home-manager.nix). This proves
  # the full pipeline -- Home Manager evaluation through the `overlaid`
  # derivation -- renders the file with a declared provider in it, and that
  # the pass-through is faithful: the module renders content, never provider
  # knowledge, so a field it has no notion of -- here a model's
  # `contextWindow` and its `compat` block -- survives verbatim rather than
  # being dropped or defaulted.
  piModelProvidersRenderIntoTree =
    let
      configuration = evaluate [
        {
          programs.gentle-ai = {
            enable = true;
            providers.pi = {
              enable = true;
              modelProviders.nan = {
                baseUrl = "https://api.example.com/v1";
                api = "openai-completions";
                models.deepseek-v4-flash = {
                  name = "DeepSeek V4 Flash";
                  contextWindow = 262144;
                  compat.reasoning = true;
                };
              };
            };
          };
        }
      ];
      rendered = configuration.config.programs.gentle-ai.rendered;
    in
    pkgs.runCommandLocal "gentle-ai-check-pi-model-providers-render-through" { inherit rendered; } ''
      set -euo pipefail
      models="$rendered/tree/.pi/agent/models.json"

      test -f "$models" || { echo "~/.pi/agent/models.json was not rendered" >&2; exit 1; }
      grep -q '"nan"' "$models" || { echo "the declared provider id was not rendered" >&2; exit 1; }
      grep -q '"baseUrl": "https://api.example.com/v1"' "$models" || { echo "the provider's baseUrl was not rendered as written" >&2; exit 1; }
      grep -q '"deepseek-v4-flash"' "$models" || { echo "the declared model id was not rendered" >&2; exit 1; }
      grep -q '"contextWindow": 262144' "$models" || { echo "a model field this module has no notion of was dropped" >&2; exit 1; }
      grep -q '"reasoning": true' "$models" || { echo "the provider's compat block was not rendered as written" >&2; exit 1; }

      touch "$out"
    '';

  # Nothing is written when nothing is declared: an omitted modelProviders
  # runs no subcommand and leaves no file, so it can never clobber a live
  # ~/.pi/agent/models.json this module did not create.
  piWithoutModelProvidersRendersNoModelsJson =
    let
      configuration = evaluate [
        {
          programs.gentle-ai = {
            enable = true;
            providers.pi.enable = true;
          };
        }
      ];
      rendered = configuration.config.programs.gentle-ai.rendered;
    in
    pkgs.runCommandLocal "gentle-ai-check-pi-without-model-providers-no-models-json"
      { inherit rendered; }
      ''
        set -euo pipefail
        test ! -e "$rendered/tree/.pi/agent/models.json" || {
          echo "~/.pi/agent/models.json was rendered without any declared modelProviders" >&2
          exit 1
        }

        touch "$out"
      '';

  # treefmt rewrites in place, so it runs against a writable copy and the check
  # is whether anything changed rather than whether it refused to run.
  # Generated reference documentation is only useful while it matches the
  # module. Committing it without this check is how a reference starts
  # describing options that were renamed a release ago.
  optionsDocumented =
    pkgs.runCommandLocal "gentle-ai-check-options-doc"
      {
        generated = import ../docs/options.nix {
          inherit pkgs;
          module = self.homeManagerModules.default;
        };
      }
      ''
        if ! diff -u ${../docs/options.md} "$generated"; then
          echo "docs/options.md is stale; regenerate it with 'nix build .#options-doc && cp result docs/options.md'" >&2
          exit 1
        fi
        touch "$out"
      '';

  # A merge that took the client's own state with it would be indistinguishable
  # from a working one until someone lost their OAuth session, so the merger is
  # exercised against a file holding exactly the kind of state it must preserve.
  mergePreservesClientState =
    pkgs.runCommandLocal "gentle-ai-check-merge"
      {
        nativeBuildInputs = [
          (pkgs.writers.writePython3Bin "gentle-ai-merge" {
            libraries = [ pkgs.python3Packages.tomlkit ];
            flakeIgnore = [
              "E501"
              "W503"
            ];
          } (builtins.readFile ../lib/merge.py))
        ];
      }
      ''
        set -euo pipefail
        printf 'v4lue' > secret

        cat > target.json <<'JSON'
        {"mcpServers":{"engram":{"command":"engram"}},"oauthAccount":{"id":"me"},"projects":{"/a":{}}}
        JSON
        cat > fragment.json <<'JSON'
        {"mcpServers":{"atlas":{"env":{"TOKEN":"@TOKEN@"}}}}
        JSON

        gentle-ai-merge --fragment fragment.json --target target.json --secret "TOKEN=$PWD/secret"

        grep -q '"oauthAccount"' target.json || { echo "the merge dropped the client's own state" >&2; exit 1; }
        grep -q '"engram"' target.json || { echo "the merge dropped an entry it did not declare" >&2; exit 1; }
        grep -q '"atlas"' target.json || { echo "the merge did not add the declared entry" >&2; exit 1; }
        grep -q 'v4lue' target.json || { echo "the placeholder was not resolved" >&2; exit 1; }
        grep -q '@TOKEN@' target.json && { echo "the placeholder survived" >&2; exit 1; }

        cat > target.toml <<'TOML'
        # a comment worth keeping
        [projects."/w"]
        trust_level = "trusted"
        TOML
        cat > fragment.toml <<'TOML'
        [mcp_servers.atlas]
        command = "atlas"
        TOML

        gentle-ai-merge --fragment fragment.toml --target target.toml --secret "TOKEN=$PWD/secret"
        cp target.toml once.toml
        gentle-ai-merge --fragment fragment.toml --target target.toml --secret "TOKEN=$PWD/secret"

        grep -q 'a comment worth keeping' target.toml || { echo "the TOML merge dropped a comment" >&2; exit 1; }
        grep -q 'trust_level' target.toml || { echo "the TOML merge dropped the client's own state" >&2; exit 1; }
        grep -q 'mcp_servers.atlas' target.toml || { echo "the TOML merge did not add the declared table" >&2; exit 1; }
        diff -u once.toml target.toml || { echo "merging twice changed the file" >&2; exit 1; }

        # An array the client maintains is the one thing a merge must not
        # replace. Pi rebuilds its package list as it installs, so replacing it
        # with the two entries the document names uninstalls the harness from
        # the client's point of view on the next switch. An array the harness
        # owns still has to be replaceable, or a rule removed from the
        # declaration would live on forever.
        cat > client.json <<'JSON'
        {"packages":["npm:gentle-pi","npm:pi-btw"],"permissions":{"deny":["stale"]}}
        JSON
        cat > declared.json <<'JSON'
        {"packages":["npm:pi-mcp-adapter"],"permissions":{"deny":["current"]}}
        JSON

        gentle-ai-merge --fragment declared.json --target client.json --union-list packages

        grep -q 'npm:gentle-pi' client.json || { echo "the merge dropped a package the client installed" >&2; exit 1; }
        grep -q 'npm:pi-mcp-adapter' client.json || { echo "the merge did not add the declared package" >&2; exit 1; }
        grep -q 'stale' client.json && { echo "a harness-owned list accumulated instead of being replaced" >&2; exit 1; }

        cp client.json once.json
        gentle-ai-merge --fragment declared.json --target client.json --union-list packages
        diff -u once.json client.json || { echo "merging twice grew the unioned list" >&2; exit 1; }

        # An unreadable secret must leave the placeholder rather than empty it:
        # an empty credential reads as a configured one and fails at use.
        cat > bare.toml <<'TOML'
        [mcp_servers.atlas]
        token = "@ABSENT@"
        TOML
        gentle-ai-merge --fragment bare.toml --target kept.toml 2>/dev/null
        grep -q '@ABSENT@' kept.toml || { echo "an unresolved placeholder was emptied" >&2; exit 1; }

        touch "$out"
      '';

  # Home Manager activates with a PATH of its own build tools. A provisioning
  # step that inherits only that PATH finds no client, skips, and leaves an
  # installation that looks done and installed nothing — which is exactly what
  # it did the first time. The activation script itself is the only place that
  # is visible, so it is what this reads.
  provisioningSeesTheClient =
    let
      provisioning = evaluate [
        {
          programs.gentle-ai = {
            enable = true;
            providers.pi = {
              enable = true;
              provisionPackages = true;
            };
          };
        }
      ];
    in
    pkgs.runCommandLocal "gentle-ai-check-provision-path"
      { activation = provisioning.config.home.activationPackage; }
      ''
        set -euo pipefail

        line=$(grep -n 'gentle-ai-provision' "$activation/activate" | head -1 | cut -d: -f1)
        test -n "$line" || { echo "no provisioning step in the activation script" >&2; exit 1; }

        context=$(sed -n "$((line > 3 ? line - 3 : 1)),''${line}p" "$activation/activate")
        echo "$context" | grep -qF ${lib.escapeShellArg "${provisioning.config.home.profileDirectory}/bin"} || {
          echo "the provisioning step cannot see the client's own profile:" >&2
          echo "$context" >&2
          exit 1
        }

        touch "$out"
      '';

  # Provisioning is the one activation step that reaches a network and installs
  # something Nix does not track, so what it must never do is as important as
  # what it does: no repeat on an unchanged list, and no failed activation when
  # the client itself is not installed.
  provisioningRunsDeclaredCommandsOnce =
    pkgs.runCommandLocal "gentle-ai-check-provision"
      {
        nativeBuildInputs = [
          (pkgs.writeShellScriptBin "gentle-ai-provision" ''
            exec ${lib.getExe self.packages.${system}.gentle-nix} provision "$@"
          '')
        ];
      }
      ''
        set -euo pipefail

        cat > manifest.json <<'JSON'
        {"manifest":{"resources":[
          {"path":".pi/agent/settings.json","selector":"file","digest":"abc"},
          {"path":"engram","selector":"provision","digest":"present","component":"engram"},
          {"path":"pi","selector":"provision","digest":"present","agent":"pi",
           "commands":[["fake-pi","install","npm:gentle-pi"],["fake-pi","install","npm:gentle-engram"]]}
        ]}}
        JSON

        mkdir -p bin stamps
        cat > bin/fake-pi <<'SH'
        #!/bin/sh
        echo "$@" >> "$RECORD"
        SH
        chmod +x bin/fake-pi
        export RECORD="$PWD/ran"
        touch "$RECORD"

        # Without the client on PATH the step reports and returns, so one
        # uninstalled client cannot take an unrelated switch down with it.
        gentle-ai-provision --manifest manifest.json --agent pi --stamp-dir stamps 2>/dev/null
        test -s "$RECORD" && { echo "commands ran without the client installed" >&2; exit 1; }
        test -e stamps/pi.provisioned && { echo "a skipped run recorded a stamp" >&2; exit 1; }

        export PATH="$PWD/bin:$PATH"
        gentle-ai-provision --manifest manifest.json --agent pi --stamp-dir stamps 2>/dev/null
        grep -q 'npm:gentle-pi' "$RECORD" || { echo "the declared commands did not run" >&2; exit 1; }
        grep -q 'npm:gentle-engram' "$RECORD" || { echo "only part of the stack ran" >&2; exit 1; }

        cp "$RECORD" once
        gentle-ai-provision --manifest manifest.json --agent pi --stamp-dir stamps 2>/dev/null
        diff -u once "$RECORD" || { echo "an unchanged command list ran twice" >&2; exit 1; }

        # A component provision is engram's, not an agent's: reading one as the
        # other would run a package stack for a client no document named.
        gentle-ai-provision --manifest manifest.json --agent engram --stamp-dir stamps 2>/dev/null
        diff -u once "$RECORD" || { echo "a component provision ran agent commands" >&2; exit 1; }

        # A community tool wires itself through the same step, and the two kinds
        # keep separate stamps: an agent and a tool sharing a name must not read
        # as each other's work already done.
        cat > tool.json <<'JSON'
        {"manifest":{"resources":[
          {"path":"codegraph","selector":"provision","digest":"present","tool":"codegraph",
           "commands":[["fake-pi","install","--target","claude"]]}
        ]}}
        JSON

        gentle-ai-provision --manifest tool.json --agent codegraph --stamp-dir stamps 2>/dev/null
        diff -u once "$RECORD" || { echo "a tool provision ran as an agent" >&2; exit 1; }

        gentle-ai-provision --manifest tool.json --tool codegraph --stamp-dir stamps 2>/dev/null
        grep -q 'install --target claude' "$RECORD" || { echo "the tool wiring did not run" >&2; exit 1; }
        test -e stamps/tool-codegraph.provisioned || { echo "the tool run recorded no stamp of its own" >&2; exit 1; }

        touch "$out"
      '';

  # A borrowed harness carries the source client's directory in its own prose,
  # so a client reading the copy is told to open a file under the tree it was
  # copied out of -- which is the tree it refuses to read through, for the very
  # client the copy exists for. Both directions are asserted, because a rewriter
  # that ran unconditionally would be as wrong as one that never ran.
  customProviderReferencesAreRewritten =
    let
      borrowing = evaluate [
        {
          programs.gentle-ai = {
            enable = true;

            providers.claude-code.enable = true;
            components.skills.enable = true;

            extraFiles.".claude/agents/check-reference.md".text = ''
              Read ~/.claude/skills/_shared/check-workflow.md, then .claude/CLAUDE.md.
            '';

            customProviders = {
              agens = {
                root = ".config/agens";
                from = "claude-code";
                rewriteReferences = true;
                assets = {
                  "CLAUDE.md" = "AGENTS.md";
                  agents = "agents";
                  skills = "skills";
                };
              };

              verbatim = {
                root = ".config/verbatim";
                from = "claude-code";
                assets.agents = "agents";
              };
            };
          };
        }
      ];

      sourceFor =
        target:
        (lib.findSingle (entry: entry.target == target) null null (
          lib.attrValues borrowing.config.home.file
        )).source;

      borrowed = borrowing.config.programs.gentle-ai.rendered;
    in
    pkgs.runCommandLocal "gentle-ai-check-custom-provider-references"
      {
        rewritten = sourceFor ".config/agens/agents";
        untouched = sourceFor ".config/verbatim/agents";
        original = "${borrowed}/tree/.claude/agents";
      }
      ''
        set -euo pipefail

        reference="$rewritten/check-reference.md"

        grep -qF '~/.config/agens/skills/_shared/check-workflow.md' "$reference" || {
          echo "a reference into the source client's skills was left pointing there:" >&2
          cat "$reference" >&2
          exit 1
        }
        grep -qF '.config/agens/AGENTS.md' "$reference" || {
          echo "a renamed asset was not referenced under the name it was renamed to:" >&2
          cat "$reference" >&2
          exit 1
        }
        grep -qF '.claude/' "$reference" && {
          echo "a reference to the source client's directory survived:" >&2
          cat "$reference" >&2
          exit 1
        }

        # Without the option the assets are the rendered subtree itself, not a
        # copy of it: the bytes have to be the same ones, and the path too.
        ${lib.optionalString (sourceFor ".config/verbatim/agents" != "${borrowed}/tree/.claude/agents") ''
          echo "a provider that asked for no rewriting was given a rewritten copy" >&2
          exit 1
        ''}
        diff -r "$original" "$untouched" || {
          echo "a provider that asked for no rewriting had its assets changed" >&2
          exit 1
        }

        touch "$out"
      '';

  # A receiving client may require a frontmatter key the source dialect never
  # writes. The default has to appear where it was missing, must not overwrite
  # a stated value, and must leave every provider that declared no defaults
  # with the untouched subtree.
  customProviderFrontmatterDefaultsAreFilled =
    let
      borrowing = evaluate [
        {
          programs.gentle-ai = {
            enable = true;

            providers.claude-code.enable = true;

            extraFiles.".claude/agents/check-missing.md".text = ''
              ---
              name: check-missing
              description: An agent whose source dialect states no mode.
              ---

              Body.
            '';

            extraFiles.".claude/agents/check-stated.md".text = ''
              ---
              name: check-stated
              description: An agent that already states a mode of its own.
              mode: all
              ---

              Body.
            '';

            customProviders = {
              agens = {
                root = ".config/agens";
                from = "claude-code";
                frontmatterDefaults.agents.mode = "subagent";
                assets.agents = "agents";
              };

              verbatim = {
                root = ".config/verbatim";
                from = "claude-code";
                assets.agents = "agents";
              };
            };
          };
        }
      ];

      sourceFor =
        target:
        (lib.findSingle (entry: entry.target == target) null null (
          lib.attrValues borrowing.config.home.file
        )).source;

      borrowed = borrowing.config.programs.gentle-ai.rendered;
    in
    pkgs.runCommandLocal "gentle-ai-check-custom-provider-frontmatter"
      {
        filledTree = sourceFor ".config/agens/agents";
        untouched = sourceFor ".config/verbatim/agents";
        original = "${borrowed}/tree/.claude/agents";
      }
      ''
        set -euo pipefail

        grep -qxF 'mode: subagent' "$filledTree/check-missing.md" || {
          echo "a missing frontmatter key was not filled with its default:" >&2
          cat "$filledTree/check-missing.md" >&2
          exit 1
        }
        grep -qxF 'mode: all' "$filledTree/check-stated.md" || {
          echo "a stated frontmatter value did not survive the default:" >&2
          cat "$filledTree/check-stated.md" >&2
          exit 1
        }
        grep -qxF 'mode: subagent' "$filledTree/check-stated.md" && {
          echo "a default was inserted beside a stated value:" >&2
          cat "$filledTree/check-stated.md" >&2
          exit 1
        }

        diff -r "$original" "$untouched" || {
          echo "a provider that declared no defaults had its assets changed" >&2
          exit 1
        }

        touch "$out"
      '';

  # `providers.<name>.secrets` is meant to be interchangeable with the global,
  # home-relative option: the same file withheld from the projection and the
  # same merge target either spelling names. Building both trees and diffing
  # them proves it directly, rather than trusting the two code paths agree.
  providerSecretsMatchGlobalWithheld =
    let
      claudeCodeMinimal = {
        programs.gentle-ai = {
          enable = true;
          providers.claude-code.enable = true;
        };
      };

      globalSpelling = evaluate [
        (lib.recursiveUpdate claudeCodeMinimal {
          programs.gentle-ai.secrets.merge = [ ".claude/settings.json" ];
        })
      ];

      perProviderSpelling = evaluate [
        (lib.recursiveUpdate claudeCodeMinimal {
          programs.gentle-ai.providers.claude-code.secrets.merge = [ "settings.json" ];
        })
      ];
    in
    pkgs.runCommandLocal "gentle-ai-check-provider-secrets-parity"
      {
        globalDelivered = globalSpelling.config.home.file.gentle-ai.source;
        perProviderDelivered = perProviderSpelling.config.home.file.gentle-ai.source;
      }
      ''
        set -euo pipefail
        diff -r "$globalDelivered" "$perProviderDelivered" || {
          echo "a per-provider merge target produced a different projection than the equivalent global path" >&2
          exit 1
        }
        touch "$out"
      '';

  # Claude Code keeps `.claude.json` beside `.claude/`, not inside it, so a
  # per-provider path needs a `../` to reach it. This proves the resolved
  # path lands exactly where the equivalent global, home-relative path would
  # -- `.claude.json` at the top of the home directory -- rather than at the
  # unnormalised `.claude/../.claude.json` spelling the join alone would give.
  providerSecretDotDotResolvesHomeRelative =
    let
      configuration = evaluate [
        {
          programs.gentle-ai = {
            enable = true;
            providers.claude-code = {
              enable = true;
              secrets.merge = [ "../.claude.json" ];
            };
          };
        }
      ];
      activation = configuration.config.home.activationPackage;
    in
    pkgs.runCommandLocal "gentle-ai-check-provider-secret-dotdot" { inherit activation; } ''
      set -euo pipefail
      grep -qF -- '--target /home/test-user/.claude.json' "$activation/activate" || {
        echo "a provider secrets merge path using .. did not resolve to the home-relative path it names" >&2
        cat "$activation/activate" >&2
        exit 1
      }
      grep -qF -- '.claude/../.claude.json' "$activation/activate" && {
        echo "the .. component was not normalised away before reaching the activation script" >&2
        exit 1
      }
      touch "$out"
    '';

  # Reuses mergePreservesClientState's own assertions -- client state kept,
  # the declared entry added, a client-owned array unioned rather than
  # replaced, the placeholder resolved -- against a fragment reached through
  # a per-provider merge target instead of a global, home-relative one, to
  # prove the two spellings carry the same guarantees at merge time, not just
  # the same withheld path.
  providerSecretsMergeActivationParity =
    let
      configuration = evaluate [
        {
          programs.gentle-ai = {
            enable = true;
            providers.claude-code = {
              enable = true;
              settings.checkToken = "@CHECK_TOKEN@";
              secrets.merge = [
                {
                  path = "settings.json";
                  unionLists = [ "permissions.deny" ];
                }
              ];
            };
            secrets.placeholders.CHECK_TOKEN = "token-secret";
          };
        }
      ];
      fragment = "${configuration.config.programs.gentle-ai.rendered}/tree/.claude/settings.json";
    in
    pkgs.runCommandLocal "gentle-ai-check-provider-secrets-merge-parity"
      {
        inherit fragment;
        nativeBuildInputs = [
          (pkgs.writers.writePython3Bin "gentle-ai-merge" {
            libraries = [ pkgs.python3Packages.tomlkit ];
            flakeIgnore = [
              "E501"
              "W503"
            ];
          } (builtins.readFile ../lib/merge.py))
        ];
      }
      ''
        set -euo pipefail
        printf 'v4lue' > token-secret

        cat > target.json <<'JSON'
        {"oauthAccount":{"id":"me"},"permissions":{"deny":["stale-from-client"]}}
        JSON

        gentle-ai-merge --fragment "$fragment" --target target.json \
          --union-list permissions.deny --secret "CHECK_TOKEN=$PWD/token-secret"

        grep -q '"oauthAccount"' target.json || { echo "the merge dropped the client's own state" >&2; exit 1; }
        grep -q 'stale-from-client' target.json || { echo "a client-owned array was replaced instead of unioned" >&2; exit 1; }
        grep -q 'v4lue' target.json || { echo "the placeholder was not resolved" >&2; exit 1; }
        grep -q '@CHECK_TOKEN@' target.json && { echo "the placeholder survived" >&2; exit 1; }

        touch "$out"
      '';

  # A runtime-writable path is the non-secret sibling of a secret path: the
  # same withholding and the same activation-time replace, minus the secret
  # arguments. The path checked here is `.pi/gentle-ai/profiles.json`, which
  # the render really produces once Pi declares profiles -- `gentle-nix pi
  # routing` writes gentle-pi's profile store there -- and the check asserts
  # the rendered tree carries it rather than assuming, so a renderer that
  # ever stops producing it fails here instead of vacuously passing the
  # withholding assertion below.
  runtimeWritablePathIsWrittenAtActivationAndWithheld =
    let
      configuration = evaluate [
        {
          programs.gentle-ai = {
            enable = true;
            providers.pi = {
              enable = true;
              profiles.cheap.orchestrator = {
                provider = "anthropic";
                model = "claude-haiku";
              };
              activeProfile = "cheap";
            };
            runtimeWritablePaths = [ ".pi/gentle-ai/profiles.json" ];
          };
        }
      ];
      activation = configuration.config.home.activationPackage;
      delivered = configuration.config.home.file.gentle-ai.source;
      rendered = configuration.config.programs.gentle-ai.rendered;
    in
    pkgs.runCommandLocal "gentle-ai-check-runtime-writable-path"
      { inherit activation delivered rendered; }
      ''
        set -euo pipefail

        test -e "$rendered/tree/.pi/gentle-ai/profiles.json" || {
          echo "the render did not produce .pi/gentle-ai/profiles.json" >&2
          exit 1
        }

        test ! -e "$delivered/.pi/gentle-ai/profiles.json" || {
          echo "a runtime-writable path was still projected as a store symlink" >&2
          exit 1
        }

        step=$(grep -B1 -A2 -F -- "--fragment $rendered/tree/.pi/gentle-ai/profiles.json" "$activation/activate" || true)
        [ -n "$step" ] || {
          echo "the runtime-writable path was not written at activation" >&2
          cat "$activation/activate" >&2
          exit 1
        }
        echo "$step" | grep -qF -- '--replace' || {
          echo "the runtime-writable path was not written with a replace" >&2
          echo "$step" >&2
          exit 1
        }
        echo "$step" | grep -qF -- '--target /home/test-user/.pi/gentle-ai/profiles.json' || {
          echo "the runtime-writable path did not resolve to the home-relative path it names" >&2
          echo "$step" >&2
          exit 1
        }
        ! echo "$step" | grep -q -- '--secret\|--env-file' || {
          echo "the runtime-writable step carried secret arguments it must not take" >&2
          echo "$step" >&2
          exit 1
        }

        touch "$out"
      '';

  # The structural check above only proves the activation script names the
  # write. This one runs it: the same `--replace` command the activation entry
  # carries, against a target inside this build's own directory, asserted to
  # leave a regular file -- not a symlink, since a store symlink is what the
  # client could neither rewrite nor keep through its own temp-file-and-rename
  # -- that is writable and byte-identical to the rendered fragment.
  runtimeWritablePathWriteProducesARealWritableFile =
    let
      configuration = evaluate [
        {
          programs.gentle-ai = {
            enable = true;
            providers.pi = {
              enable = true;
              profiles.cheap.orchestrator = {
                provider = "anthropic";
                model = "claude-haiku";
              };
              activeProfile = "cheap";
            };
            runtimeWritablePaths = [ ".pi/gentle-ai/profiles.json" ];
          };
        }
      ];
      activation = configuration.config.home.activationPackage;
      rendered = configuration.config.programs.gentle-ai.rendered;
    in
    pkgs.runCommandLocal "gentle-ai-check-runtime-writable-write-behaviour"
      { inherit activation rendered; }
      ''
        set -euo pipefail

        fragment="$rendered/tree/.pi/gentle-ai/profiles.json"
        test -e "$fragment" || {
          echo "the render did not produce .pi/gentle-ai/profiles.json" >&2
          exit 1
        }

        # Take the merger from the activation command line itself, so the
        # check runs exactly the binary the activation step would run rather
        # than resolving the merger a second time and trusting both to agree.
        # The script wraps the command across lines with the binary on the
        # `run` line above `--fragment`, so the step is taken as a block.
        step=$(grep -B1 -A2 -F -- "--fragment $rendered/tree/.pi/gentle-ai/profiles.json" "$activation/activate")
        merger=$(printf '%s\n' "$step" \
          | grep -oE '/nix/store/[a-z0-9]+-gentle-ai-merge/bin/gentle-ai-merge' \
          | head -n1)
        [ -n "$merger" ] || {
          echo "the activation script does not carry the gentle-ai-merge binary path" >&2
          cat "$activation/activate" >&2
          exit 1
        }
        test -x "$merger" || {
          echo "the merger extracted from the activation script is not executable: $merger" >&2
          exit 1
        }

        target="$PWD/.pi/gentle-ai/profiles.json"
        "$merger" --replace --fragment "$fragment" --target "$target"

        test -f "$target" && test ! -L "$target" || {
          echo "the write did not leave a regular file (symlinks and directories are both wrong here)" >&2
          ls -la "$PWD/.pi/gentle-ai/" >&2
          exit 1
        }
        test -w "$target" || {
          echo "the written file is not writable by its owner, so the client could not rewrite it" >&2
          ls -la "$target" >&2
          exit 1
        }
        cmp -s "$fragment" "$target" || {
          echo "the written file is not byte-identical to the rendered fragment" >&2
          cmp -l "$fragment" "$target" | head >&2
          exit 1
        }

        touch "$out"
      '';

  # Left at its default the option must do nothing: no activation step may
  # write for it, and the rendered file keeps its place in the projection,
  # exactly as before the option existed.
  runtimeWritablePathsDefaultLeavesTheProjectionAlone =
    let
      configuration = evaluate [
        {
          programs.gentle-ai = {
            enable = true;
            providers.pi = {
              enable = true;
              profiles.cheap.orchestrator = {
                provider = "anthropic";
                model = "claude-haiku";
              };
              activeProfile = "cheap";
            };
          };
        }
      ];
      activation = configuration.config.home.activationPackage;
      delivered = configuration.config.home.file.gentle-ai.source;
    in
    pkgs.runCommandLocal "gentle-ai-check-runtime-writable-paths-default"
      { inherit activation delivered; }
      ''
        set -euo pipefail

        test -e "$delivered/.pi/gentle-ai/profiles.json" || {
          echo "the default withheld a path no runtimeWritablePaths entry named" >&2
          exit 1
        }
        ! grep -qF -- '--target /home/test-user/.pi/gentle-ai/profiles.json' "$activation/activate" || {
          echo "the default still wrote a runtime-writable path at activation" >&2
          grep -B1 -A2 -F -- '--target /home/test-user/.pi/gentle-ai/profiles.json' "$activation/activate" >&2
          exit 1
        }

        touch "$out"
      '';

  # `providers.<name>.secrets` is resolved against `providerRoots`, so a
  # client Gentle AI has no adapter for -- or a typo -- has nothing to resolve
  # it against and must be refused rather than silently rendering nothing.
  unknownProviderSecretsRejected = treeCheck "unknown-provider-secrets-rejected" ''
    ${lib.optionalString
      (
        !(rejected [
          {
            programs.gentle-ai = {
              enable = true;
              providers.opencode.enable = true;
              providers.totally-unknown.secrets.paths = [ "foo.json" ];
            };
          }
        ])
      )
      ''
        echo "a provider with no known root was accepted for declaring secrets" >&2
        exit 1
      ''
    }
  '';

  # The package is a prebuilt release whose runtime the build rewrites (ELF
  # interpreter, rpath); evaluating and building it proves nothing about
  # whether the result starts, so this runs it and indexes a small project.
  codegraph-runs =
    pkgs.runCommandLocal "gentle-ai-check-codegraph-runs"
      {
        nativeBuildInputs = [
          self.packages.${system}.codegraph
          pkgs.git
        ];
      }
      ''
        set -euo pipefail
        export HOME="$TMPDIR/home" CODEGRAPH_TELEMETRY=0
        mkdir -p "$HOME" project

        test "$(codegraph --version)" = "${self.packages.${system}.codegraph.version}"

        cd project
        git init -q
        printf 'export function greet(name: string) {\n  return name;\n}\n' > greet.ts
        codegraph init . </dev/null
        test -d .codegraph

        touch "$out"
      '';

  formatting = pkgs.runCommandLocal "gentle-ai-check-formatting" { } ''
    cp -r --no-preserve=mode,ownership ${self} source
    ${
      lib.getExe self.formatter.${system}
    } --tree-root source --no-cache --fail-on-change source >/dev/null || {
      echo "the flake is not formatted; run 'nix fmt'" >&2
      exit 1
    }
    touch "$out"
  '';

  # versions.nix's `stable` and `beta` entries are each built into their own
  # package by flake.nix (`gentle-ai-stable`, `gentle-ai-beta`), so a pin that
  # cannot fetch or a vendorHash that no longer matches its go.sum fails a
  # flake check rather than someone's `programs.gentle-ai.package` build. The
  # `contract` entry is exempt: it is the flake's default and already builds
  # through every other check that evaluates the module.
  gentleAiReleaseChannelsBuild = pkgs.runCommandLocal "gentle-ai-check-release-channels-build" { } ''
    set -euo pipefail
    ${lib.getExe self.packages.${system}.gentle-ai-stable} --version
    ${lib.getExe self.packages.${system}.gentle-ai-beta} --version
    touch "$out"
  '';

  # flake.nix exports the model constructors as lib.models, and nothing in
  # them is a provider table: every id a constructor answers to is one the
  # caller declared, because the ids a machine has installed are its own.
  # This freezes the shapes -- the names `for` builds from an id and from an
  # alias, the effort levels, and what an effort leaves behind -- so a
  # rename is a decision rather than a drift.
  modelHelpersBuildDeclaredProviders =
    let
      models = self.lib.models;
      shapes = builtins.toJSON {
        fromAliases = builtins.attrNames (
          models.for {
            codex = "openai-codex";
            nan = "nan";
          }
        );
        fromIds = builtins.attrNames (
          models.for [
            "openai-codex"
            "cloudflare-ai"
            "nan"
          ]
        );
        generic = models.on "openrouter" "qwen3-coder";
        levels = builtins.attrNames models.effort;
        withEffort = models.effort.xhigh ((models.for { nan = "nan"; }).onNan "glm5.3-flash");
        withoutEffort = (models.for { nan = "nan"; }).onNan "glm5.3-flash";
      };
    in
    pkgs.runCommandLocal "gentle-ai-check-model-helpers-shapes"
      {
        inherit shapes;
        passAsFile = [ "shapes" ];
      }
      ''
        set -euo pipefail
        grep -q '"onCloudflareAi","onNan","onOpenaiCodex"' "$shapesPath"
        grep -q '"onCodex","onNan"' "$shapesPath"
        grep -q '"high","low","max","medium","minimal","off","xhigh"' "$shapesPath"
        grep -q '"withoutEffort":{"model":"glm5.3-flash","provider":"nan"}' "$shapesPath"
        grep -q '"withEffort":{"effort":"xhigh","model":"glm5.3-flash","provider":"nan"}' "$shapesPath"
        grep -q '"generic":{"model":"qwen3-coder","provider":"openrouter"}' "$shapesPath"
        touch "$out"
      '';

  # A provider id is the caller's declaration, so `for` refuses one that is
  # not an id instead of building a name out of nothing: a typo that
  # produced `onNone` would be a constructor nobody can call.
  modelHelpersRefuseNonProviderIds =
    let
      models = self.lib.models;
    in
    pkgs.runCommandLocal "gentle-ai-check-model-helpers-refuse"
      {
        notAList = if (builtins.tryEval (models.for 42)).success then "accepted" else "rejected";
        notAnId = if (builtins.tryEval (models.for [ 7 ])).success then "accepted" else "rejected";
        emptyId = if (builtins.tryEval (models.for [ "" ])).success then "accepted" else "rejected";
      }
      ''
        set -euo pipefail
        for outcome in "$notAList" "$notAnId" "$emptyId"; do
          test "$outcome" = rejected || { echo "models.for accepted a value that is not a provider id" >&2; exit 1; }
        done
        touch "$out"
      '';

  # `defaultEffort` says once what repeating a level on every assignment
  # said. This proves it reaches every assignment that states none -- in the
  # legacy OpenCode document shape and in Pi's independently rendered
  # profile overlay. The retired OpenCode profile declaration must not be
  # sent to the renderer; an assignment with its own effort still wins.
  defaultEffortFillsProfileAssignmentsWithoutOverridingThem =
    let
      models = self.lib.models;
      declared = models.for {
        codex = "openai-codex";
        nan = "nan";
      };
      pi = {
        enable = true;
        activeProfile = "helpers";
        profiles.helpers = {
          defaultEffort = "high";
          orchestrator = declared.onCodex "gpt-6-astra";
          phases.sdd-apply = declared.onNan "glm5.3-flash";
          phases.sdd-verify = models.effort.low (declared.onNan "glm5.3-flash");
        };
      };
      configuration = evaluate [
        {
          programs.gentle-ai = {
            enable = true;
            providers = {
              inherit pi;
              opencode = {
                enable = true;
                profiles.helpers = {
                  defaultEffort = "high";
                  orchestrator = models.on "anthropic" "claude-haiku";
                  phases.sdd-apply = models.on "anthropic" "claude-sonnet-5";
                  phases.sdd-verify = models.effort.low (models.on "anthropic" "claude-sonnet-5");
                };
              };
            };
          };
        }
      ];
      opencodeHelpers =
        configuration.config.programs.gentle-ai.document.selection.providers.opencode.profiles.helpers;
      rendered =
        (evaluate [
          {
            programs.gentle-ai = {
              enable = true;
              providers = { inherit pi; };
            };
          }
        ]).config.programs.gentle-ai.rendered;
      filled =
        opencodeHelpers.orchestrator.effort == "high"
        && opencodeHelpers.phaseAssignments.sdd-apply.effort == "high";
      kept = opencodeHelpers.phaseAssignments.sdd-verify.effort == "low";
    in
    pkgs.runCommandLocal "gentle-ai-check-default-effort-fills-and-yields" { inherit rendered; } ''
      set -euo pipefail
      ${lib.optionalString (!filled) ''
        echo "defaultEffort did not fill a profile assignment that stated no effort" >&2
        exit 1
      ''}
      ${lib.optionalString (!kept) ''
        echo "defaultEffort overrode an assignment that stated its own effort" >&2
        exit 1
      ''}

      profiles="$rendered/tree/.pi/gentle-ai/profiles.json"
      settings="$rendered/tree/.pi/agent/settings.json"

      test -f "$profiles" || { echo "Pi profiles.json was not rendered" >&2; exit 1; }
      grep -q '"active": "helpers"' "$profiles" || { echo "the active profile was not written" >&2; exit 1; }
      grep -q '"nan/glm5.3-flash"' "$profiles" || { echo "the phase model was not written" >&2; exit 1; }
      grep -q '"thinking": "high"' "$profiles" || { echo "defaultEffort did not reach Pi's phase routing" >&2; exit 1; }
      grep -q '"thinking": "low"' "$profiles" || { echo "an explicit effort was lost in Pi's phase routing" >&2; exit 1; }

      test -f "$settings" || { echo "Pi settings.json was not rendered" >&2; exit 1; }
      grep -q '"defaultThinkingLevel": "high"' "$settings" || { echo "defaultEffort did not reach the orchestrator defaults" >&2; exit 1; }
      touch "$out"
    '';

  # The default component set renders the OpenCode logo on an OpenCode 1.x
  # client and omits it on 2.x, which has no slot for it (the same omission the
  # imperative installer reports as skipped). Enabling skills renders the skill
  # registry as a skill. Neither tree should stage the retired OpenCode plugin
  # directories.
  openCodeRenderUsesDeclaredClientWithoutRetiredAssets =
    let
      configurationFor =
        extra:
        evaluate [
          {
            programs.gentle-ai = lib.recursiveUpdate {
              enable = true;
              providers.opencode = {
                enable = true;
                package = pkgs.opencode;
              };
            } extra;
          }
        ];
      defaultComponents = (configurationFor { }).config.programs.gentle-ai.rendered;
      declaredComponents =
        (configurationFor {
          components.skills.enable = true;
        }).config.programs.gentle-ai.rendered;
      logoSupported = !(lib.versionAtLeast pkgs.opencode.version "2");
    in
    pkgs.runCommandLocal "gentle-ai-check-opencode-render-without-retired-assets"
      {
        inherit defaultComponents declaredComponents;
        logoSupported = if logoSupported then "1" else "";
      }
      ''
        set -euo pipefail

        logo="$defaultComponents/tree/.config/opencode/tui-plugins/gentle-logo.tsx"
        if [ -n "$logoSupported" ]; then
          test -f "$logo" || {
            echo "the default OpenCode logo was not staged" >&2
            exit 1
          }
        else
          test ! -e "$logo" || {
            echo "the OpenCode logo was staged for an OpenCode 2.x client" >&2
            exit 1
          }
        fi
        test -f "$declaredComponents/tree/.config/opencode/skills/skill-registry/SKILL.md" || {
          echo "the declared OpenCode skill registry was not staged" >&2
          exit 1
        }
        for tree in "$defaultComponents/tree" "$declaredComponents/tree"; do
          for directory in plugins plugins-v2; do
            test ! -d "$tree/.config/opencode/$directory" || {
              echo "retired OpenCode $directory directory was staged" >&2
              exit 1
            }
          done
        done

        touch "$out"
      '';

  # The runtime guard policy is the one gentle-shell decision a declarative file
  # can own outright: Pi reads it, no command of Pi's writes it, and a store
  # symlink is therefore never in anything's way. This proves the declared
  # policy reaches the exact path and shape Pi reads, and that declaring nothing
  # leaves the file absent -- which is what keeps the harness's built-in
  # confirmation in place rather than freezing a policy nobody chose.
  piRuntimeGuardrailsAreRendered =
    let
      configurationFor =
        extra:
        evaluate [
          {
            programs.gentle-ai = lib.recursiveUpdate {
              enable = true;
              providers.pi.enable = true;
            } extra;
          }
        ];
      declared =
        (configurationFor {
          providers.pi.guardrails = {
            autonomousMode = true;
            guardedCommands.npmPublish = "allow";
          };
        }).config.programs.gentle-ai.rendered;
      bare = (configurationFor { }).config.programs.gentle-ai.rendered;
    in
    pkgs.runCommandLocal "gentle-ai-check-pi-runtime-guardrails"
      {
        inherit declared bare;
      }
      ''
        set -euo pipefail

        policy="$declared/tree/.pi/gentle-ai/runtime-guardrails.json"
        test -f "$policy" || {
          echo "the declared guard policy was not rendered" >&2
          exit 1
        }
        ${pkgs.jq}/bin/jq -e '.autonomousMode == true and .guardedCommands.npmPublish == "allow"' "$policy" >/dev/null || {
          echo "the rendered guard policy does not carry what was declared:" >&2
          cat "$policy" >&2
          exit 1
        }

        # Only the keys that were declared, in the shape Pi parses.
        ${pkgs.jq}/bin/jq -e '(.guardedCommands | keys) == [ "npmPublish" ]' "$policy" >/dev/null || {
          echo "the rendered guard policy carries keys nobody declared:" >&2
          cat "$policy" >&2
          exit 1
        }

        test -e "$bare/tree/.pi/gentle-ai/runtime-guardrails.json" && {
          echo "an undeclared guard policy was rendered anyway" >&2
          exit 1
        }

        touch "$out"
      '';

  # Two of gentle-shell's switches are environment rather than a file, because
  # the files they would otherwise live in are written by Pi's own commands and
  # a read-only store symlink is not writable. This proves the declared value
  # reaches the session, and that the defaults export nothing at all rather than
  # a value that happens to match.
  declaredGentleShellSwitchesReachTheSession =
    let
      configurationFor =
        extra:
        evaluate [
          {
            programs.gentle-ai = lib.recursiveUpdate {
              enable = true;
              providers.pi.enable = true;
            } extra;
          }
        ];
      declared =
        (configurationFor {
          telemetry.enable = false;
          providers.pi.quietTools = false;
        }).config.home.sessionVariables;
      defaults = (configurationFor { }).config.home.sessionVariables;
    in
    pkgs.runCommandLocal "gentle-ai-check-declared-switches-reach-the-session" { } ''
      set -euo pipefail

      ${lib.optionalString ((declared.GENTLE_AI_TELEMETRY or null) != "0") ''
        echo "telemetry.enable = false did not export GENTLE_AI_TELEMETRY=0" >&2
        exit 1
      ''}
      ${lib.optionalString ((declared.GENTLE_PI_QUIET_TOOLS or null) != "0") ''
        echo "providers.pi.quietTools = false did not export GENTLE_PI_QUIET_TOOLS=0" >&2
        exit 1
      ''}
      ${lib.optionalString (defaults ? GENTLE_AI_TELEMETRY) ''
        echo "telemetry exported a value while it was enabled" >&2
        exit 1
      ''}
      ${lib.optionalString (defaults ? GENTLE_PI_QUIET_TOOLS) ''
        echo "quiet tools exported a value while they were on" >&2
        exit 1
      ''}

      touch "$out"
    '';

  # ODD is not a component. The routing guidance is installed for every selected
  # agent that reads a system prompt, whether or not the SDD component is
  # selected, and it is what carries the mandatory ODD protocol. A render that
  # staged components only wrote a tree no install would ever produce, so this
  # check pins the behaviour in all three delivery shapes -- the prompt file, the
  # settings-document orchestrator prompt, and the Pi exception.
  routingGuidanceReachesEverySelectedAgent =
    let
      selected = evaluate [
        {
          programs.gentle-ai = {
            enable = true;
            providers = {
              claude-code.enable = true;
              codex.enable = true;
              opencode.enable = true;
            };
          };
        }
      ];
      piOnly = evaluate [
        {
          programs.gentle-ai = {
            enable = true;
            providers.pi.enable = true;
          };
        }
      ];
    in
    pkgs.runCommandLocal "gentle-ai-check-routing-guidance-render-through"
      {
        selected = selected.config.programs.gentle-ai.rendered;
        piOnly = piOnly.config.programs.gentle-ai.rendered;
      }
      ''
        set -euo pipefail

        # The prompt-file delivery every plain adapter uses.
        for prompt in "$selected/tree/.claude/CLAUDE.md" "$selected/tree/.codex/AGENTS.md"; do
          test -f "$prompt" || { echo "$prompt was not rendered" >&2; exit 1; }
          grep -qF '<!-- gentle-ai:agent-routing -->' "$prompt" || {
            echo "$prompt carries no routing section" >&2
            exit 1
          }
          grep -qF 'Organic Driven Development (ODD) is the predefined workflow of this orchestrator.' "$prompt" || {
            echo "$prompt does not state that ODD is the default workflow" >&2
            exit 1
          }
          grep -qF '### ODD protocol (MANDATORY, in this order, on every request)' "$prompt" || {
            echo "$prompt does not carry the ODD protocol" >&2
            exit 1
          }
          grep -qF 'odd/tasks/<feature-name>.md' "$prompt" || {
            echo "$prompt does not name the feature task document" >&2
            exit 1
          }
        done

        # OpenCode reads its always-on instructions from the managed orchestrator
        # agent definition inside its settings document, not from a prompt file,
        # so guidance written anywhere else would never reach the model.
        opencode="$selected/tree/.config/opencode/opencode.json"
        test -f "$opencode" || { echo "opencode's settings were not rendered" >&2; exit 1; }
        ${pkgs.jq}/bin/jq -e '[.. | strings | select(contains("gentle-ai:agent-routing"))] | length > 0' "$opencode" >/dev/null || {
          echo "opencode's orchestrator prompt carries no routing guidance:" >&2
          cat "$opencode" >&2
          exit 1
        }
        ${pkgs.jq}/bin/jq -e '[.. | strings | select(contains("### ODD protocol"))] | length > 0' "$opencode" >/dev/null || {
          echo "opencode's orchestrator prompt does not carry the ODD protocol" >&2
          exit 1
        }

        # Pi is the exception on both paths: gentle-pi owns the Pi parent's
        # instructions, so an install writes no guidance for it and a render must
        # not invent one.
        if grep -rlF '<!-- gentle-ai:agent-routing -->' "$piOnly/tree" >/dev/null 2>&1; then
          echo "a Pi-only render staged routing guidance no install would write:" >&2
          grep -rlF '<!-- gentle-ai:agent-routing -->' "$piOnly/tree" >&2
          exit 1
        fi

        touch "$out"
      '';

  # A custom provider's `assets` mapping names what a client carries, not what
  # the source must contain: a client whose declared set leaves a directory empty
  # has nothing to copy there. The copy is a plain `cp -rL` at activation, so an
  # asset the source does not have used to fail the whole switch -- which is
  # exactly what happened the first time a consumer removed the last file from
  # one of those directories. The guard is asserted here rather than trusted,
  # because the failure only shows up on a machine that has such a client.
  customProviderAssetMissingFromTheSourceIsSkipped =
    let
      configuration = evaluate [
        {
          programs.gentle-ai = {
            enable = true;
            providers.opencode.enable = true;
            customProviders.probe = {
              root = ".probe";
              from = "opencode";
              delivery = "copy";
              assets = {
                "AGENTS.md" = "AGENTS.md";
                # Never rendered, which is the case this check exists for.
                "commands" = "commands";
              };
            };
          };
        }
      ];
      activation = configuration.config.home.activationPackage;
    in
    pkgs.runCommandLocal "gentle-ai-check-custom-provider-missing-asset" { inherit activation; } ''
      set -euo pipefail

      script="$activation/activate"
      test -f "$script" || { echo "the activation script was not produced" >&2; exit 1; }

      # The absent asset is still named, and reaching it is guarded.
      grep -qF '.probe/commands' "$script" || {
        echo "the declared asset is missing from the activation script" >&2
        exit 1
      }
      grep -B 2 'cp -rL' "$script" | grep -q 'if \[ -e ' || {
        echo "the copy of a mapped asset is not guarded by the source's existence" >&2
        grep -n -B 3 'cp -rL' "$script" >&2
        exit 1
      }

      touch "$out"
    '';
}

# The server ships only inside upstream's `x86_64-linux` desktop release, so
# the check that renders its unit exists only there: `nix flake check`
# evaluates every system's checks, and nixpkgs refuses to evaluate the
# package on any other host platform before the unit could mean anything.
# The module option itself carries the same limit in its description.
// lib.optionalAttrs (system == "x86_64-linux") {
  # `desktop.server.enable` renders a systemd user unit, not a document entry:
  # this proves the rendered unit file carries what the options declared -- the
  # store-path `run` command with upstream's flag spellings, the PATH carrying
  # the flake's `gentle-shell` launcher (the server's sessions are its
  # children), the state-dir log both streams append to, upstream's restart
  # policy -- and that the unit is wanted at boot the way upstream's own
  # `install` wires it, with the state directory the log needs created at
  # activation. The configuration names no provider but opencode and no
  # `desktop.enable`, which is the point: the server is declarable on its own,
  # without the window. `allowIdentified` without `tailnet.enable` is refused
  # at eval, the same refusal the server itself makes at startup.
  desktopServerServiceIsRendered =
    let
      configuration = evaluate [
        {
          programs.gentle-ai = {
            enable = true;
            providers.opencode.enable = true;
            desktop.server = {
              enable = true;
              tailnet = {
                enable = true;
                allowIdentified = true;
              };
              web = {
                enable = true;
                local = true;
              };
              extraArgs = [ "--tailnet" ];
            };
          };
        }
      ];
      unit = configuration.config.xdg.configFile."systemd/user/gentle-shell-server.service".source;
      wants =
        configuration.config.xdg.configFile."systemd/user/default.target.wants/gentle-shell-server.service".source;
      server = configuration.config.programs.gentle-ai.desktop.server.package;
      # The module's default launcher build for the stable channel is the
      # flake's own `gentle-shell` package, which is what the unit's PATH
      # carries first and what enabling the server installs.
      launcher = self.packages.${system}.gentle-shell;
      profilePackages = configuration.config.home.packages;
      activation = configuration.config.home.activationPackage;
    in
    assert lib.any (package: package == server) profilePackages;
    assert lib.any (package: package == launcher) profilePackages;
    # Home Manager turns WantedBy into a `default.target.wants` link to the
    # same rendered unit file, not a second copy.
    assert wants == unit;
    pkgs.runCommandLocal "gentle-ai-check-desktop-server-service"
      {
        inherit
          unit
          server
          launcher
          activation
          ;
      }
      ''
        set -euo pipefail

        grep -qxF "ExecStart=${server}/bin/gentle-shell-server run --tailnet=47471 --tailnet-allow-identified --web=47472 --web-local --tailnet" "$unit" || {
          echo "the rendered unit does not run the server with the declared flags:" >&2
          cat "$unit" >&2
          exit 1
        }
        grep -qxF "Environment=PATH=${launcher}/bin:/run/wrappers/bin:/home/test-user/.nix-profile/bin:/run/current-system/sw/bin:/usr/bin:/bin" "$unit" || {
          echo "the rendered unit does not carry the packaged gentle-shell on PATH:" >&2
          cat "$unit" >&2
          exit 1
        }
        grep -qxF "Environment=XDG_STATE_HOME=/home/test-user/.local/state" "$unit" || {
          echo "the rendered unit does not carry the declared state home:" >&2
          cat "$unit" >&2
          exit 1
        }
        for stream in StandardOutput StandardError; do
          grep -qxF "$stream=append:/home/test-user/.local/state/gentle-shell-server/server.log" "$unit" || {
            echo "the rendered unit does not append $stream to the state-dir log:" >&2
            cat "$unit" >&2
            exit 1
          }
        done
        grep -qxF "Restart=on-failure" "$unit" || {
          echo "the rendered unit does not restart on failure:" >&2
          cat "$unit" >&2
          exit 1
        }
        grep -qxF "RestartSec=5" "$unit" || {
          echo "the rendered unit does not wait between restarts:" >&2
          cat "$unit" >&2
          exit 1
        }
        grep -qxF "WantedBy=default.target" "$unit" || {
          echo "the rendered unit is not wanted at boot:" >&2
          cat "$unit" >&2
          exit 1
        }

        # systemd never creates the parent of an `append:` path, so the
        # activation script is what puts the state directory there before the
        # unit first starts.
        grep -qF 'install -d -m 700 /home/test-user/.local/state/gentle-shell-server' "$activation/activate" || {
          echo "the activation script does not create the server's state directory:" >&2
          exit 1
        }

        ${lib.optionalString
          (
            !(rejected [
              {
                programs.gentle-ai = {
                  enable = true;
                  providers.opencode.enable = true;
                  desktop.server = {
                    enable = true;
                    tailnet.allowIdentified = true;
                  };
                };
              }
            ])
          )
          ''
            echo "allowIdentified without tailnet.enable was accepted at eval" >&2
            exit 1
          ''
        }

        # The same forced-piEnabled path the server takes, for the desktop that
        # took it first: neither may crash on the missing `pi` key a
        # provider-less configuration leaves behind.
        ${lib.optionalString
          (
            !(accepted [
              {
                programs.gentle-ai = {
                  enable = true;
                  providers.opencode.enable = true;
                  desktop.enable = true;
                };
              }
            ])
          )
          ''
            echo "a desktop-only configuration no longer evaluates" >&2
            exit 1
          ''
        }

        touch "$out"
      '';
}
