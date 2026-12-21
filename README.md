# Gentle AI for Home Manager

Declare a Gentle AI installation in your Home Manager configuration and let Gentle AI decide what that means on disk. This flake carries no knowledge of agents, skills, commands or provider file layouts: it hands your declaration to `gentle-ai config render` and projects the result. A change to how Gentle AI renders its own assets arrives with the package, not with a matching change here.

## Quick path

1. Add the input to your flake:

   ```nix
   inputs.gentle-ai-nix.url = "github:0xErwin1/gentle-ai-nix";
   inputs.gentle-ai-nix.inputs.nixpkgs.follows = "nixpkgs";
   ```

2. Import the module and declare what you want:

   ```nix
   {
     imports = [ inputs.gentle-ai-nix.homeManagerModules.default ];

     programs.gentle-ai = {
       enable = true;

       providers = {
         opencode.enable = true;
         claude-code.enable = true;
       };

       components = {
         skills.enable = true;
         persona.enable = true;
         permissions.enable = true;
         sdd.enable = true;
         engram.enable = true;
       };

       persona = "neutral";
       sdd.mode = "single";
     };
   }
   ```

3. Switch, then restart your clients. They read agents, commands, skills and settings only at startup.

A document Gentle AI rejects fails the build with its diagnostics, so an invalid declaration never reaches your home directory.

## What you declare

Options are grouped the way you think about the installation. Names inside the groups are Gentle AI's own ids and are deliberately not enumerated here: Gentle AI rejects one it does not know rather than ignoring it, so anything it gains works the day it ships.

| Group | Purpose |
|-------|---------|
| `providers.<name>` | A client, with `modelPreset`, `modelFamily`, `profiles`, `activeProfile`, `skills`, `settings`, `models`, `packages`, `mcpServers` and its package provisioning for it alone. |
| `components.<name>` | What Gentle AI configures — skills, persona, permissions, sdd, theme, engram, gga. |
| `skills.<name>` | Naming none installs every skill Gentle AI ships. Entries only narrow that: `false` drops one, `true` restricts to the ones named. |
| `communityTools.<name>` | The optional extras, plus the `package` Nix supplies for one and whether it wires itself in. |
| `openCodePlugins.<name>` | The optional OpenCode plugins, same shape as the skills. |
| `roles.<id>` | Logical agent roles. `references` name ids, so renaming one is a single edit. |
| `sdd`, `review`, `install`, `backgroundSubagents` | Workflow mode and strict TDD, the review kill switch, scope and channel, background policy. |
| `models` | Assignments the contract keeps outside a provider. |
| `permissions`, `mcpServers` | Rules layered over the shipped guardrails, and servers no component configures. |
| `persona`, `preset`, `schemaVersion`, `package` | The rest. |

Two different things are called a profile, and both live on the client. `providers.<name>.modelPreset` names a tier Gentle AI recommends — Codex, Claude and Kiro each offer their own, with their own vocabulary. `providers.<name>.profiles.<name>` is a model configuration *you* name, switchable at runtime; OpenCode and Pi both take it, but materialise it differently. OpenCode generates its own orchestrator and phase agents per profile, alongside the default set — `providers.opencode.profileStrategy` says whether Gentle AI generates them itself or leaves an external profile manager to keep one active. Pi has no agents of its own to generate: its profiles live in gentle-pi's global profile store, `~/.pi/gentle-ai/profiles.json`, and `providers.pi.activeProfile` is the declarative form of running `/gentle:profiles` inside Pi. Unlike every other provider's own fields, these five — `models`, `profiles`, `activeProfile`, `modelFamily`, `modelPreset` — never reach the Gentle AI document for Pi: gentle-nix writes `profiles.json`, `models.json` and `profile-fallbacks.json` and merges the orchestrator defaults into Pi's own settings directly, because gentle-pi's routing and profile store are not a Gentle AI feature.

### Model assignment helpers

The model assignments a profile takes repeat two shapes — a model, and a model
with a reasoning effort — so the flake ships constructors for them on its `lib`
output, and `defaultEffort` states the effort a uniform profile otherwise
repeats on every assignment it holds:

```nix
let
  models = gentle-ai-nix.lib.models;
  declared = models.for {
    codex = "openai-codex";
    nan = "nan";
  };
in
{
  programs.gentle-ai.providers.pi.profiles.hard = {
    # Effort the whole profile takes; an assignment stating its own keeps it.
    defaultEffort = "high";
    orchestrator = declared.onCodex "gpt-6-astra";
    phases.sdd-apply = models.on "nan" "glm5.3-flash";
    phases.sdd-verify = models.effort.low (declared.onNan "glm5.3-flash");
  };
}
```

`models.on` names one model, and `models.effort.<level>` adds the effort an
assignment does not state itself — effort is a prefix, not a third argument:
`models.effort.high (models.on "nan" "glm5.3-flash")`. `models.for` builds one
`on<Provider>` constructor per provider you name, an attribute set when you want
to choose the names and a plain list when you do not. None of them carry a
provider table: Pi resolves provider ids at runtime from the packages installed
beside it, so the ids are whichever ones your machine has, and `for` only ever
names the ones you declared. The same declarations work for any client that
takes profiles — [`examples/home.nix`](examples/home.nix) sets `defaultEffort`
on its cheap profile.

A profile and explicit assignments compose rather than exclude each other. For OpenCode, name the profile for the shape you want, then override the phases you care about with `providers.<name>.models`, and the rest stay on the profile. For Pi, routing follows one precedence order: an explicit `providers.pi.models` entry wins, then the active profile, then `modelPreset` and `modelFamily` fill in whatever agent neither of those named.

Pi's profiles take two fields no other client reads, and another client setting either is refused. `tier` on a profile assignment (or on a `providers.pi.models` entry) is gentle-pi's service tier: `"fast"` asks for the provider's priority tier, `"standard"` for its default one, and gentle-pi applies it only to the OpenAI and OpenAI Codex models that offer a fast tier. `fallbacks` is an ordered chain of models per agent, or `"*"` for every agent without its own, that gentle-pi switches to when the agent's model fails on quota, auth, rate limits, an unavailable provider, a timeout or the network. Chains go to their own file, `~/.pi/gentle-ai/profile-fallbacks.json`, hold at most 8 steps and name each model once:

```nix
programs.gentle-ai.providers.pi.profiles.daily = {
  orchestrator = (models.on "openai" "gpt-5.6") // { tier = "fast"; };
  fallbacks = {
    orchestrator = [ (models.on "anthropic" "claude-opus-5-5") ];
    "*" = [ (models.effort.low (models.on "openai" "gpt-5.6-mini")) ];
  };
};
```

Model profiles live on the client, not on the installation: `providers.codex.modelPreset = "low-cost"` alongside `providers.claude-code.modelPreset = "performance"` is a thing you can want, because subscriptions differ per client. Naming the profile rather than restating the models it resolves to is what keeps it the profile Gentle AI recommends today rather than the one it recommended when you wrote the file. A client that offers no profiles is reported rather than accepted and ignored.

Engram is a component, not something to wire by hand: `components.engram.enable` is what configures the MCP server, the plugin and the protocol section in every client that takes them. Nix supplies the binary through `components.engram.package` so nothing is downloaded at activation.

Engram is built per channel too, in
[`packages/engram-versions.nix`](packages/engram-versions.nix), and the channel
is declared where the component is: `components.engram.release`. `stable` is the
default, so enabling the component without naming a channel resolves to it.
`main` tracks the tip of Engram's default branch, and taking it is a decision
written into the configuration rather than a version bump that arrives with a
flake update:

```nix
programs.gentle-ai.components.engram.release = "main";
```

Engram's two lines move independently — the Go binary on tags, the Pi plugin on
npm — and `main` is where the plugin gets ahead of the last one. `stable` pins
the plugin to the version its release actually ships; `main` builds the plugin
from the same revision as the binary and installs it by path, so the pair cannot
drift apart there by construction.

`components.engram.package` overrides the binary alone, for a build this flake
does not package; the Pi plugin still follows the release.

Engram Cloud sync is declared on the same component. Engram reads its cloud
settings from the environment, and every client runs the `engram` on PATH, so
setting a server wraps that binary: it exports `ENGRAM_CLOUD_SERVER`,
`ENGRAM_CLOUD_AUTOSYNC=1` (unless `autosync = false`), and the token it reads
from `tokenFile` each time it runs. The token file is a runtime secret, never a
Nix path, so it stays out of the store:

```nix
programs.gentle-ai.components.engram.cloud = {
  server = "https://engram.example.com";
  tokenFile = config.sops.secrets.engram-cloud-token.path;
};
```

A value already exported in the environment wins over the wrapper's. The
clients start `engram` when they start, so restart them after a switch to pick
up the new settings.

A community tool takes the same shape one level down. `communityTools.codegraph.enable` writes the guidance, `communityTools.codegraph.package` is where its binary comes from, and the CLI call that points it at the declared clients runs at activation from the commands Gentle AI put in the manifest:

```nix
communityTools.codegraph.enable = true;
```

CodeGraph is packaged here, so `package` already points at it and the binary comes from Nix rather than the `npm install -g` Gentle AI would otherwise print. Set it yourself to pin a different one. For a tool this flake does not package the default is null, and then the tool is configured and the binary is your business. Without `provision` — it defaults on — the guidance is written and nothing is wired, which is a configuration describing a server that was never set up.

## Editing the harness

A wrapper you cannot edit is a worse harness than the one you wrote yourself. Three ways in, cheapest first.

| You want to | Use |
|-------------|-----|
| Add a skill, agent or command Gentle AI does not ship | `extraFiles."<path>".source` |
| Replace a file Gentle AI does ship | `extraFiles."<path>".text` — same path, your content wins |
| Keep a section of your own in a file Gentle AI regenerates | `extraFiles.<name> = { target; mode = "append"; text; }` |
| Layer a tree of your own beside a generated one, without shadowing it | `extraFiles.<name> = { target; mode = "fill"; source; }` |
| Register something inside a file Gentle AI also writes — a hook in a settings file | `extraFiles.<name> = { target; mode = "merge"; unionLists; source; }` |
| Change a provider's own settings | `providers.<name>.settings` |
| Reach a contract field newer than this module | `settings` — raw `selection`, merged last |
| Anything else | `overrideRendered` — a function over the rendered derivation |

```nix
programs.gentle-ai = {
  extraFiles.".config/opencode/skills/house-style/SKILL.md".source = ./house-style.md;
  extraFiles.".claude/agents/gentle-apply.md".text = "---\nname: gentle-apply\n---\nMy own prompt.\n";

  overrideRendered = rendered: pkgs.runCommandLocal "patched" { } ''
    cp -r --no-preserve=mode,ownership ${rendered} "$out"
    substituteInPlace "$out/tree/.config/opencode/AGENTS.md" --replace-warn "Gentle AI" "Our harness"
  '';
};
```

`extraFiles` is layered onto the rendered tree rather than declared as a second `home.file` entry, which is what makes overriding a generated file possible at all: two Home Manager entries for one path collide instead of layering.

See [`examples/home.nix`](examples/home.nix) for a configuration using all of it.

## Beyond the contract

Two things live here rather than in Gentle AI, because they are how a Nix
installation works rather than what a Gentle AI installation is.

**A client Gentle AI has no adapter for** can still receive the harness another
client produced:

```nix
customProviders.agens = {
  root = ".config/agens";
  from = "claude-code";
  delivery = "copy";                      # for a client that refuses symlinks
  rewriteReferences = true;               # so the prose names this client's own tree
  assets = { "CLAUDE.md" = "AGENTS.md"; agents = "agents"; skills = "skills"; };
};
```

A borrowed harness names the directory it was rendered for, so an agent taken
from Claude Code still tells the model to read `~/.claude/skills/...` — back
into the tree this client refuses to read through, which is why the assets were
copied in the first place. `rewriteReferences` rewrites those references from
the `assets` mapping itself, at build time, so the copy points at its own files
and the mapping is not restated anywhere that could drift from it.

**A client whose harness is packages rather than files** — Pi installs its
through its own tool — cannot have that part rendered at all, because installing
it means running the client's installer against a network:

```nix
providers.pi = {
  enable = true;
  provisionPackages = true;
  provisionEnvironment.SOME_INSTALLER_FLAG = "1";
};
```

The commands come from the rendered manifest, so this module holds no copy of a
package list that could go stale. They run once per change to that list, and skip
with a message when the client's own binary is not on PATH. It is off by default:
it is the one part of this module that reaches a network, and what it installs is
not tracked by Nix.

Two of Pi's own packages are picked by channel rather than declared directly.
`providers.pi.release = "stable" | "main"` chooses gentle-pi itself: `stable`
pins `npm:gentle-pi@4.5.1`, so a switch converges on the version this flake
supports instead of npm's moving `latest` tag; `main` pins a commit SHA on the
canonical
[`Gentleman-Programming/gentle-shell`](https://github.com/Gentleman-Programming/gentle-shell)
main branch and installs it from git instead. The repository was renamed, but the
npm package and Pi package key remain `gentle-pi`. It is refreshed the same way
[`packages/versions.nix`](packages/versions.nix) tracks Gentle AI's own beta
channel — `git ls-remote` against the branch, then a new pin.
`components.engram.release = "stable" | "main"` drives both the Engram binary
and, when Pi is enabled, which build of Engram's Pi plugin Pi installs, so the
wire format and the plugin can never drift apart: on `stable` the plugin comes
from npm pinned to the exact version the release ships, and on `main` it is
built from that same Engram revision and linked into the rendered tree at
`.pi/gentle-ai/plugins/gentle-engram`, installed by path because gentle-pi's
git installer cannot reach a subdirectory of a repository.

Everything else Pi installs is `providers.pi.packages`, keyed by name with a Pi
install source as the value — `npm:<name>[@version]`,
`git:<host>/<user>/<repo>[@ref]`, or an absolute local path:

```nix
providers.pi.packages.pi-btw = "npm:pi-btw";
```

`gentle-pi` and `gentle-engram` are refused here at eval; the two channel
options above own them. Naming one of Pi's other fixed packages
(`pi-mcp-adapter`, `@juicesharp/rpiv-ask-user-question`, `pi-web-access`,
`pi-btw`) overrides its install source in place rather than adding a second
entry.

A switch that changes a channel or a declared package's source retires the
entry it displaces — the previous `gentle-pi` build, the previous plugin path,
the previous source for a name that stayed the same — but only once the
replacement is confirmed installed, so a registry or git host unreachable
during provisioning costs a missed retirement rather than the previous,
working install. Removing a package from `packages` entirely does not retire
it on its own: the module has no record of what an earlier generation
declared, only what this one does, so that still needs a manual `pi remove`.

**The standalone launcher** is the other way to reach the session, and the one
Pi's provisioning cannot provide. gentle-shell ships its own `gentle-shell`
binary: it runs the Pi its package carries, applies the version gate, and
boots the session in its own home (`~/.gentle-shell/agent`) unless `--link` —
or `gentle-shell home link` — reuses `~/.pi/agent`. That binary lives in the
package Pi installs, which is not on PATH and, with `release = "main"`, is a
git checkout Pi manages itself. This flake builds it from the same channel
table instead (`packages/gentle-shell.nix`, from the repository archive with
the dependencies its pnpm lockfile pins) and puts it on PATH when you opt in:

```nix
providers.pi.launcher.enable = true;   # defaults to false
providers.pi.launcher.package = null;  # override for a different build
```

One caveat decides how the two paths meet: this module renders into
`~/.pi/agent`, while the launcher's default home is `~/.gentle-shell/agent`.
A launcher left on its default home runs without anything this flake renders —
passing `--link` when launching it, or running `gentle-shell home link` once,
is what reuses `~/.pi/agent` and makes the two the same session. The launcher
runs the Pi this flake packages (`nix build .#pi-coding-agent`, Pi 1.10.0 pinned
from upstream main, under Node), pointed at through `GENTLE_SHELL_PI`, rather than
the 1.2.0 peer its pnpm lockfile pins or a `pi` on PATH: Pi 1.2.0 delivers
`session_start` to extensions loaded after gentle-pi many seconds late. Running
Pi under Node is also what lets gentle-pi's helper processes (its native
notification audio among them) start: they are spawned through
`process.execPath`, which under the standalone Pi binary is Pi itself rather
than Node. A `GENTLE_SHELL_PI` already set in the environment still selects a
different Pi at runtime.

Enabling the launcher also changes where Pi installs gentle-pi from: the
launcher's own package root (`<launcher>/lib/gentle-shell` in the store)
replaces the npm or git source the channel names. The launcher recognises a
path declaration that resolves to itself and injects nothing, so plain `pi`
and `gentle-shell --link` load the same copy instead of registering every
gentle-pi tool twice. The build also carries the Gentle AI runtime the
package's `postinstall` would have downloaded (`.gentle-ai/v<version>/`, with
its integrity manifest), since a read-only store path cannot install one at
boot. Turning the launcher off again restores the channel source and retires
the launcher path once that source is installed.

**A file that has to carry a credential** cannot be a store symlink — the store
is world-readable and read-only. Those paths are held back from the projection
and written at activation with the placeholder replaced:

```nix
mcpServers.atlas.env.ATLAS_TOKEN = "@ATLAS_TOKEN@";

secrets = {
  paths = [ ".config/opencode/opencode.json" ];
  placeholders.ATLAS_TOKEN = config.sops.secrets."ai/atlas-token".path;
};
```

Where that path comes from is not this flake's business: a sops-nix or agenix
secret exposes exactly such a file, and so does a plain one, so none of them is
a dependency here.

**A file the client also writes** — Claude Code keeps its OAuth session and
project history in `.claude.json`, Codex its per-project trust levels in
`config.toml` — cannot be replaced either. Those are merged instead:

```nix
secrets.merge = [ ".claude.json" ".codex/config.toml" ];
```

The fragment goes in and everything it does not mention stays, comments and all.
Merging is additive: an entry dropped from the document is not removed from the
file, because the entry may be one the client wrote and the file is not ours to
prune.

An array is replaced, because one the harness owns has to be able to lose an
entry: a rule taken out of the declaration has to disappear from the file. Where
the client is the one appending — a list of installed packages it maintains —
replacing is what destroys state, so those are named:

```nix
secrets.merge = [
  ".claude.json"
  { path = ".pi/agent/settings.json"; unionLists = [ "packages" ]; }
];
```

| | `secrets.paths` | `secrets.merge` |
|---|---|---|
| Ownership | Gentle AI owns the file whole | shared with the client |
| Written | replaced | merged in |
| Formats | any | JSON and TOML |

Every path above is relative to the home directory, which means knowing where
Gentle AI rooted the client that owns it; `providers.<name>.secrets.{paths,merge}`
takes the same entries relative to that client's own root instead (`../` for
the rare file, like `.claude.json`, that a client keeps beside its root rather
than inside it), and is the preferred spelling for a path that belongs to one
client.

**A decision the client reads but never writes** is the one shape this module can
own outright, so it is declared instead of left to a command or a file you edit
by hand:

```nix
providers.pi.guardrails = {
  autonomousMode = true;
  guardedCommands = { npmPublish = "allow"; gitPush = "confirm"; };
};
```

That is the runtime guard policy: what Pi does with a guarded command once the
mode is on. The actions are `allow`, `confirm` and `block`, over `gitPush`,
`gitRebase`, `gitBranchDeleteForce`, `npmPublish` and `piRemove`, and the file
lands at `.pi/gentle-ai/runtime-guardrails.json`. Left undeclared it stays
absent and the harness's built-in confirmation stands. A project's own copy of
that file and `GENTLE_PI_AUTONOMOUS_MODE=1` both outrank it; neither is exposed
here, because two ways to say one thing is how a policy stops being readable.

**A file the client rewrites at runtime** needs the same escape hatch minus the
credential. Pi keeps state it rewrites itself — the profile store, model
routing, personas, the background-subagent table — in `~/.pi/gentle-ai/*.json`,
and a store symlink can be neither written nor kept through the
temp-file-and-rename such a write goes through: the symlink is silently
replaced and the file falls out of Home Manager's hands. Declaring the path
holds it back from the projection and writes the rendered copy as a real file
at activation, with no placeholder substitution:

```nix
runtimeWritablePaths = [ ".pi/gentle-ai/profiles.json" ];
```

The declaration is a seed, not a lease: it is rewritten on every activation, so
what the client changed at runtime lasts until the next switch. An entry naming
a path the render does not produce fails at activation, naming the path.

**Two switches are environment rather than a file**, because the files they
would otherwise live in are written by Pi's own commands and a read-only store
symlink is not writable:

```nix
telemetry.enable = false;           # exports GENTLE_AI_TELEMETRY=0
providers.pi.quietTools = false;    # exports GENTLE_PI_QUIET_TOOLS=0
```

`DO_NOT_TRACK` is deliberately not exported: it is a standard variable every
other program reads, so setting it from here would decide far more than the
option's name says. Export it yourself if that is what you want.

## Reference

Every option, with its type, default and example, is in [`docs/options.md`](docs/options.md). It is generated from the module itself and a check fails the build if the committed copy drifts, so it cannot describe an option the module does not have.

```console
nix build .#options-doc && cp result docs/options.md
```

For the fields these options produce — what each accepts, and what omitting it means — see the [contract reference](https://github.com/Gentleman-Programming/gentle-ai/blob/main/docs/declarative-config-reference.md) in Gentle AI itself.

## How it works

```
programs.gentle-ai.settings ─────────────────┐
programs.gentle-ai.providers.<name>.settings ┘─► gentle-ai.json ─► gentle-ai config render ─► store tree ┐
                                                                                                          ├─► home.file
programs.gentle-ai.roles ────────────────────────────────────────────────► gentle-nix roles ─────────────┘
```

Renaming or defining roles is not something Gentle AI does imperatively, so
`roles` never reaches `gentle-ai.json`: `gentle-nix roles` renders them as
post-processing of the store tree `gentle-ai config render` already
produced, for the five clients that can express a role at all.

`gentle-nix pi routing` and `gentle-nix pi models` are the same kind of
post-processing step for Pi. The latter writes Pi's own custom-provider
overlay (`~/.pi/agent/models.json`), which exists so a provider registered
by a Pi package still resolves in the runtimes that pass `--no-extensions`
-- notably the review host relay's locked-down reviewer subprocess.

| Decision | Why |
|----------|-----|
| Rendering happens in a derivation | The result is a store path: reproducible, cacheable, and inspectable through `programs.gentle-ai.rendered` before it is linked. |
| The document carries your home directory | Rendered content records absolute paths to its own files, so it is built for the directory it will live in rather than for the build sandbox. |
| The tree is linked recursively | Every file is its own symlink, so unrelated files in the same directories are left alone and a genuine collision is reported instead of one module shadowing another's directory. |
| Nothing is rewritten at activation | Activation only links what was already rendered and verified at build time. |

Gentle AI decides some things by running the client rather than by reading the
configuration. Since v3.3.0 the renderer runs `opencode --version` to choose
between its v1 and v2 managed assets, and it does that on **every** render, not
only on the ones that use OpenCode: the default component set stages the
OpenCode logo plugin. A build sandbox has no client on PATH, so
`providers.opencode.package` is how an installation names the OpenCode it
actually runs. Unset, `pkgs.opencode` answers -- which is your overlay's
OpenCode if you define one, so declaring the client once in an overlay is
usually enough. The variant staged follows whichever build answers, so an
OpenCode installed outside Nix should be named here rather than left to the
default.

## Releases

Gentle AI is built per channel, selected declaratively:

```nix
programs.gentle-ai.release = "beta";   # stable | beta | contract
```

| Channel | What it builds |
|---------|----------------|
| `stable` | the newest release |
| `beta` | the tip of Gentle AI's main branch, the same thing `gentle-ai upgrade --channel beta` installs |
| `contract` | main, with the declarative configuration contract on top |

The versions each one resolves to live in
[`packages/versions.nix`](packages/versions.nix), alongside whether that release
has `gentle-ai config` at all.

`contract` is the default, and only because the declarative configuration
contract this flake renders through is not in a release yet. Choosing a
channel without it is rejected while the configuration is evaluated, naming
the reason, rather than failing later inside the renderer. Setting
`programs.gentle-ai.package` overrides the channel entirely.

The channels are also packages: `nix build .#gentle-ai-stable`,
`nix build .#gentle-ai-beta`.

Adding a release is one entry in [`packages/versions.nix`](packages/versions.nix).

## Requirements

This flake calls `gentle-ai config render`, the declarative configuration contract from [Gentle AI issue #3248](https://github.com/Gentleman-Programming/gentle-ai/issues/3248). It is not in an upstream release yet, which is what the `contract` channel above exists for. Once it merges, drop that entry from `packages/versions.nix` and set `providesContract = true` on the release that carries it; nothing else changes.

A rendered tree is what an install would write for the same declaration, including the injections no component owns. The one worth knowing about is the routing guidance: ODD is installed for every selected agent that reads a system prompt, whether or not the SDD component is selected, so the mandatory ODD protocol reaches Claude Code, Codex, OpenCode and the rest through the render. Pi is the exception on both paths, because `gentle-pi` owns the Pi parent's instructions and an install only retires legacy blocks from them. The `routingGuidanceReachesEverySelectedAgent` check fails if a render ever stops carrying it.

## Checklist

- [ ] `nix flake check` passes against your pinned Gentle AI package.
- [ ] `nix build .#homeConfigurations.<name>.activationPackage` succeeds before switching.
- [ ] Every adapter named in `roles`, `settings.skillAssignments` or `extensions` also appears in `settings.agents`.
- [ ] Clients were restarted after the switch.

## Next step

Inspect what your declaration produces without switching:

```console
nix eval --raw .#homeConfigurations.<name>.config.programs.gentle-ai.rendered
```
