## programs\.gentle-ai\.enable



Whether to enable Gentle AI\.



*Type:*
boolean



*Default:*

```nix
false
```



*Example:*

```nix
true
```



## programs\.gentle-ai\.package



Gentle AI package\. It both renders the configuration and is installed,
so what runs matches what was rendered\.



*Type:*
package



*Default:*

```nix
gentle-ai-nix.packages.${pkgs.system}.gentle-ai
```



## programs\.gentle-ai\.backgroundSubagents\.opencode

Whether OpenCode runs its sub-agents in the background, which
changes the orchestration policy its prompts carry\.

` on ` and ` off ` are the answer; ` auto ` defers to whatever the
client’s runtime turns out to support, and renders the same thing as
declaring nothing, because a build cannot ask the runtime without
making the same configuration differ per machine\.



*Type:*
null or one of “auto”, “on”, “off”



*Default:*

```nix
null
```



*Example:*

```nix
"on"
```



## programs\.gentle-ai\.backgroundSubagents\.pi



Whether Pi runs its sub-agents in the background, which
changes the orchestration policy its prompts carry\.

` on ` and ` off ` are the answer; ` auto ` defers to whatever the
client’s runtime turns out to support, and renders the same thing as
declaring nothing, because a build cannot ask the runtime without
making the same configuration differ per machine\.



*Type:*
null or one of “auto”, “on”, “off”



*Default:*

```nix
null
```



*Example:*

```nix
"on"
```



## programs\.gentle-ai\.communityTools



The community tools to configure, keyed by Gentle AI’s own id\. The names
are deliberately not enumerated here: Gentle AI rejects one it does not
know rather than ignoring it, so a tool it gains works the day it ships\.



*Type:*
attribute set of (submodule)



*Default:*

```nix
{ }
```



## programs\.gentle-ai\.communityTools\.\<name>\.enable



Whether to enable the ‹name› community tool\.



*Type:*
boolean



*Default:*

```nix
false
```



*Example:*

```nix
true
```



## programs\.gentle-ai\.communityTools\.\<name>\.package



The tool’s own binary, installed alongside the harness when
this tool is enabled\.

Gentle AI would otherwise fetch it through a package manager
at install time\. Taking it from Nix is the same choice the
engram component makes: nothing is downloaded at activation
and the version is the one this configuration pins\.

A tool this flake packages already defaults to that package,
so enabling it is enough\. For any other tool the default is
null, and then the tool is configured and the binary is your
business\.



*Type:*
null or package



*Default:*
the package this flake ships for the tool, when it ships one, and ` null ` otherwise



*Example:*

```nix
pkgs.codegraph
```



## programs\.gentle-ai\.communityTools\.\<name>\.provision



Let the tool point itself at the declared clients during
activation, by running the command Gentle AI declares for it\.

Configuring a tool and never wiring it leaves prompts that
describe a server nothing configured\. The call is local and
idempotent, so unlike a client’s package installation it
follows the declaration instead of asking again\.



*Type:*
boolean



*Default:*

```nix
true
```



## programs\.gentle-ai\.components



The components to configure, keyed by Gentle AI’s own id\. The names are
deliberately not enumerated here: Gentle AI rejects one it does not know
rather than ignoring it, so a component it gains works the day it ships\.



*Type:*
attribute set of (submodule)



*Default:*

```nix
{ }
```



## programs\.gentle-ai\.components\.\<name>\.enable



Whether to enable the ‹name› component\.



*Type:*
boolean



*Default:*

```nix
false
```



*Example:*

```nix
true
```



## programs\.gentle-ai\.components\.\<name>\.package



The Engram binary to install in place of the one ` release ` builds,
which is what null selects\. The component is what configures the
clients to use it; this only puts the binary on PATH, which Nix does
rather than letting Gentle AI fetch it\. It overrides the release for
the binary alone: the Pi plugin above still follows ` release `\.

Only the engram component reads this; another component setting it is
refused at eval\.



*Type:*
null or package



*Default:*

```nix
gentle-ai-nix.packages.${pkgs.system}.engram
```



## programs\.gentle-ai\.components\.\<name>\.cloud\.autosync



Whether the wrapper also exports ` ENGRAM_CLOUD_AUTOSYNC=1 `, which
makes ` engram mcp ` and ` engram serve ` sync in the background\. Off,
syncing is manual through ` engram sync --cloud `\. Read only when
` server ` is set\.



*Type:*
boolean



*Default:*

```nix
true
```



## programs\.gentle-ai\.components\.\<name>\.cloud\.server



Engram Cloud server to sync memories with\. Setting it wraps the
installed ` engram ` so every client that runs it (the MCP server each
client starts, Engram’s Pi plugin, and the shell) gets
` ENGRAM_CLOUD_SERVER `, which Engram reads for autosync and
` engram sync --cloud `\. A value already exported in the environment
wins\. Null installs ` engram ` unwrapped\.

Only the engram component reads this; another component setting it
is refused at eval\.



*Type:*
null or string



*Default:*

```nix
null
```



*Example:*

```nix
"https://engram.example.com"
```



## programs\.gentle-ai\.components\.\<name>\.cloud\.tokenFile



Absolute path of a file holding the Engram Cloud token, read each
time ` engram ` runs and exported as ` ENGRAM_CLOUD_TOKEN ` unless that
variable is already set\. It is a string rather than a path on
purpose: a Nix path would be copied into the world-readable store,
and a path inside the store is refused at eval\. Point it at a
runtime secret such as ` config.sops.secrets.<name>.path ` or
` config.age.secrets.<name>.path `\. When the file is not readable,
` engram ` still runs, says so on stderr, and syncs unauthenticated\.

Null leaves the token to ` ENGRAM_CLOUD_TOKEN ` or to the
` cloud.json ` that ` engram cloud config ` writes in Engram’s data
directory\.



*Type:*
null or string



*Default:*

```nix
null
```



*Example:*

```nix
config.sops.secrets.engram-cloud-token.path
```



## programs\.gentle-ai\.components\.\<name>\.release



Which Engram release this component installs, by channel, and so
which build of Engram’s Pi plugin Pi installs when that release is
off the npm default\. ` engram-versions.nix ` is the table these names
index\.

One option controls both because the two are one release moving
together: a store with one Engram’s wire format and another’s Pi
plugin is not a configuration anyone chose on purpose\. ` stable ` is
the newest tagged release, and Pi installs its plugin from npm pinned
to the exact version that release ships, so the binary and the plugin
are the pair this flake tested rather than whatever ` latest `
resolves to\. ` main ` tracks the tip of Engram’s default branch;
choosing it has Pi install the plugin built from that same revision
instead of anything from npm, linked into the rendered tree at
` .pi/gentle-ai/plugins/gentle-engram `, a path stable across rebuilds
rather than the store path underneath it, because Pi records a local
source by its path\.

The default is ` stable `, unless Pi is enabled: Pi 0\.99 reads its MCP
servers from the native ` .pi/agent/mcp.json `, which the module
renders and retires against, and the ` main ` plugin is built from
the same revision as the Engram binary, so enabling Pi defaults
this option to ` main `\. Since ` gentle-engram@0.2.0 ` the stable npm
plugin also serves the native transport, so naming ` stable `
explicitly while Pi is enabled is an accepted choice\.

Only the engram component reads this; another component setting it is
refused at eval\.



*Type:*
one of “main”, “stable”



*Default:*

```nix
"stable"
```



## programs\.gentle-ai\.customProviders



Clients Gentle AI has no adapter for, given the harness another client
already produced\. This is how a tool that reads the same kind of agents
and skills participates without Gentle AI needing to learn about it\.



*Type:*
attribute set of (submodule)



*Default:*

```nix
{ }
```



*Example:*

```nix
{
  agens = {
    root = ".config/agens";
    from = "claude-code";
    delivery = "copy";
    assets = {
      "CLAUDE.md" = "AGENTS.md";
      agents = "agents";
      commands = "commands";
      skills = "skills";
    };
  };
}

```



## programs\.gentle-ai\.customProviders\.\<name>\.assets



What to take, mapped from a path inside the source client’s
directory to a path inside this one\. Left empty, the source
directory is taken whole\.



*Type:*
attribute set of string



*Default:*

```nix
{ }
```



*Example:*

```nix
{
  "CLAUDE.md" = "AGENTS.md";
  agents = "agents";
  skills = "skills";
}

```



## programs\.gentle-ai\.customProviders\.\<name>\.delivery



How the assets arrive\. Copy exists for clients that refuse to read
through a symbolic link; it is authoritative, so each target is
replaced on every activation and edits under it do not survive\.



*Type:*
one of “symlink”, “copy”



*Default:*

```nix
"symlink"
```



## programs\.gentle-ai\.customProviders\.\<name>\.from



The declared client whose rendered harness this one receives\. Gentle
AI has no adapter for ‹name›, so rather than mapping every asset by
hand it is given what a client Gentle AI does know already produced\.



*Type:*
string



*Example:*

```nix
"claude-code"
```



## programs\.gentle-ai\.customProviders\.\<name>\.frontmatterDefaults



Frontmatter keys filled into the markdown files of the named asset
when a file does not already state them, keyed by the asset’s source
path as declared in ` assets `\.

A borrowed harness speaks the source client’s dialect, and this
client may require a field the source never writes: agens refuses an
agent definition without ` mode: `, while Claude Code has no such
field\. That requirement belongs to this projection rather than to
the source files, so it is declared here and inserted at build time\.

Only a missing key is filled — a file that states the key keeps its
own value — and a file without a frontmatter block is left alone\.



*Type:*
attribute set of attribute set of string



*Default:*

```nix
{ }
```



*Example:*

```nix
{
  agents = {
    mode = "subagent";
  };
}

```



## programs\.gentle-ai\.customProviders\.\<name>\.rewriteReferences



Point the assets’ own cross-references at this client’s directory
instead of the source client’s\.

A harness names the directory it was rendered for: an agent taken
from Claude Code tells the model to read
` ~/.claude/skills/_shared/... `, which sends this client back into
the source tree even though the same file arrived beside it\. Where
the assets were copied precisely because the client refuses to read
through a symbolic link, that reference resolves to a path it cannot
open at all\.

The replacements come from ` assets `, so the mapping is the one
declared above rather than a second copy of it that drifts: a path
named there is rewritten to what it was renamed to, and the source
directory covers everything it does not name\. Rewriting happens at
build time, so what activation delivers is the store copy, and only
text is touched — anything that is not valid UTF-8 arrives byte for
byte\.



*Type:*
boolean



*Default:*

```nix
false
```



## programs\.gentle-ai\.customProviders\.\<name>\.root



Directory this client reads, relative to the home directory\.



*Type:*
string



*Example:*

```nix
".config/agens"
```



## programs\.gentle-ai\.desktop\.enable



Whether to install Gentle Shell Desktop, the native window that shows
Gentle Shell sessions\.

It is not in nixpkgs, so set ` desktop.package ` to the flake’s
` gentle-shell-gpui ` alongside this\. Enabling it without a package
installs nothing, because this module cannot supply one itself\.



*Type:*
boolean



*Default:*

```nix
false
```



## programs\.gentle-ai\.desktop\.package



The Gentle Shell Desktop build to install, taken from this flake’s
` gentle-shell-gpui ` attribute, which packages upstream’s prebuilt
release for ` x86_64-linux `\.



*Type:*
null or package



*Default:*

```nix
"the packaged upstream release, built from this flake"
```



## programs\.gentle-ai\.desktop\.keymap



The desktop’s ` keymap.json `, written where the app reads it\.

Its schema is the one Configuration -> Keyboard edits: ` leader ` sets the
prefix, and each ` bindings ` entry names ` keys ` with an ` action `, or
` action = null ` to leave those keys unbound\. Entries win over the
built-in defaults, so this is how a default chord is taken away rather
than added\.

The file belongs to the app, so this seeds it: activation writes it when
it is missing or unchanged since the last switch, and leaves it alone
once the app has written it\. Nothing here is a symlink into the store\.



*Type:*
null or (attribute set)



*Default:*

```nix
null
```



*Example:*

```nix
{
  bindings = [
    {
      action = null;
      keys = "ctrl-w";
    }
  ];
}
```



## programs\.gentle-ai\.desktop\.server\.enable



Whether to run ` gentle-shell-server ` as a systemd user service: the
headless sibling of ` desktop.enable `, serving agent sessions to any
Gentle Shell client over its own socket without opening a window\.

` desktop.enable ` is not required and nothing about the window is
implied: the server binary ships inside the same upstream archive as
the desktop, and this option runs it alone\. The unit is rendered from
` desktop.server.package ` and the structured flags below, in the shape
upstream’s own ` gentle-shell-server install ` writes: the PATH a user
unit starts without, ` run ` in the foreground, both output streams
appended to a log in the state folder, restart on failure, wanted at
boot\.

Everything stays under the account, because it is a user unit over
the user’s own XDG paths: state in
` ~/.local/state/gentle-shell-server ` (following ` xdg.stateHome `),
nothing running as root\. Enabling it also installs the ` gentle-shell `
launcher, because every session the server runs is one
` gentle-shell --mode rpc ` child found on the PATH the unit carries\.

Use it from a NixOS host or deploy-rs the same way as from standalone
Home Manager: import this module under ` home-manager.users.<name> ` and
the unit, PATH and state land under that user unchanged, which is why
this flake ships no NixOS module for it – a wrapper could only
re-expose the same per-user options with nothing system-level to add\.
To keep the server running while the user is logged out, enable linger
on the host (` loginctl enable-linger <name> `)\.

Only ` x86_64-linux ` has a build to run: upstream publishes the server
inside its ` gentle-shell-gpui ` release and nothing else carries the
binary\.



*Type:*
boolean



*Default:*

```nix
false
```



## programs\.gentle-ai\.desktop\.server\.package



The build whose ` bin/gentle-shell-server ` the service runs, taken from
this flake’s ` gentle-shell-gpui ` attribute: the server ships inside the
desktop’s release archive, so the two share one package\. Null installs
nothing and renders no unit, the same escape ` desktop.package ` has\.

The package also lands in the profile when enabled, so the client side
of the server – ` gentle-shell-server status `, ` list `, ` rpc <id> `, and
` ssh HOST gentle-shell-server stdio `, which is how Gentle Shell Desktop
on another machine joins it – is on PATH\.



*Type:*
null or package



*Default:*

```nix
"the packaged upstream release, built from this flake"
```



## programs\.gentle-ai\.desktop\.server\.extraArgs



Further arguments for ` gentle-shell-server run `, appended verbatim
after the structured ones – the escape hatch for a flag newer than
this module’s options\. The server refuses an unknown option at
startup, and a wrong one crash-loops under ` Restart=on-failure `, so
only a flag the server actually takes belongs here\. An argument
containing spaces must carry the quoting systemd’s ` ExecStart ` expects,
because the whole command line is one unit line\.



*Type:*
list of string



*Default:*

```nix
[ ]
```



*Example:*

```nix
[ "--tailnet" ]
```



## programs\.gentle-ai\.desktop\.server\.tailnet\.enable



Whether the server also listens on this machine’s Tailscale addresses
(` --tailnet `), so Gentle Shell Desktop on another tailnet machine
reaches it as ` tailscale://host `\. Only the Tailscale user who owns this
machine gets in; on a tagged machine, ` allowIdentified ` is needed for
anyone at all\.



*Type:*
boolean



*Default:*

```nix
false
```



## programs\.gentle-ai\.desktop\.server\.tailnet\.allowIdentified



Let in anyone Tailscale identifies (` --tailnet-allow-identified `),
needed on a Tailscale-tagged machine; the tailnet’s own access rules
still decide who reaches the port\. Refused at eval unless
` tailnet.enable ` is on, mirroring upstream’s own refusal\.



*Type:*
boolean



*Default:*

```nix
false
```



## programs\.gentle-ai\.desktop\.server\.tailnet\.port



The port the tailnet listener binds, attached to ` --tailnet ` in the
unit the way upstream’s own ` install ` writes it\. Upstream’s default is
47471\.



*Type:*
16 bit unsigned integer; between 0 and 65535 (both inclusive)



*Default:*

```nix
47471
```



## programs\.gentle-ai\.desktop\.server\.web\.enable



Serve phone access on loopback (` --web `) while this machine is the
tailnet host, to put behind ` tailscale serve `: the secret path that
command prints is what the phone opens\. Only this machine’s owner in
Tailscale gets in\.



*Type:*
boolean



*Default:*

```nix
false
```



## programs\.gentle-ai\.desktop\.server\.web\.local



Also serve requests that do not come through ` tailscale serve `
(` --web-local `), for testing on this machine itself\.



*Type:*
boolean



*Default:*

```nix
false
```



## programs\.gentle-ai\.desktop\.server\.web\.port



The port phone access is served on\. Upstream’s default is 47472\.



*Type:*
16 bit unsigned integer; between 0 and 65535 (both inclusive)



*Default:*

```nix
47472
```



## programs\.gentle-ai\.desktop\.setup\.diagramRenderer\.enable



Whether to provide the Mermaid diagram renderer Gentle Shell Desktop
uses in Markdown previews\.

The app installs it on demand from upstream’s release, into
` gentle-shell-gpui/toolchain/bin ` under the XDG data directory, and
looks nowhere else\. Providing it here writes the same file, so the app
reports the renderer as installed instead of downloading it\.



*Type:*
boolean



*Default:*

```nix
false
```



## programs\.gentle-ai\.desktop\.setup\.diagramRenderer\.package



The diagram renderer to provide, ` merman-cli ` from the release the app
pins\. Its only supported platform is ` x86_64-linux `\.



*Type:*
package



*Default:*

```nix
"the pinned merman release, built from this flake"
```



## programs\.gentle-ai\.document



The desired-state document these options produced\.



*Type:*
attribute set of anything *(read only)*



*Default:*

```nix
{ }
```



## programs\.gentle-ai\.extraFiles



Files layered onto the rendered tree, replacing whatever Gentle AI put
at the same path\. This is how you add a skill of your own or override a
generated one without forking Gentle AI\.



*Type:*
attribute set of (submodule)



*Default:*

```nix
{ }
```



*Example:*

```nix
{
  ".config/opencode/skills/house-style/SKILL.md".source = ./house-style.md;
  ".claude/agents/gentle-apply.md".text = "---\nname: gentle-apply\n---\nMy own prompt.\n";
}

```



## programs\.gentle-ai\.extraFiles\.\<name>\.mode



How this content meets what Gentle AI rendered at the same path\.

` replace ` overwrites it\. ` append ` adds after it, which is how a
section of your own survives in a file Gentle AI regenerates\.

` fill ` copies only what is not there already, so a directory of your
own can be layered over a directory Gentle AI renders without your
copy of a file it also ships winning\. That is what lets you keep a
tree of extra agents or skills beside the generated ones without
listing them, and without a stale copy shadowing the current one\.

` merge ` merges structured content into what Gentle AI rendered, so
a tool that has to register itself inside a file Gentle AI also
writes — a hook in a settings file — arrives without either one
overwriting the other\. JSON and TOML only\. See ` unionLists ` for the
arrays that accumulate rather than being replaced\.



*Type:*
one of “replace”, “append”, “fill”, “merge”



*Default:*

```nix
"replace"
```



## programs\.gentle-ai\.extraFiles\.\<name>\.source



File or directory to copy\. Set exactly one of source or text\.



*Type:*
null or absolute path



*Default:*

```nix
null
```



## programs\.gentle-ai\.extraFiles\.\<name>\.target



Path relative to the home directory\.



*Type:*
string



*Default:*

```nix
"‹name›"
```



## programs\.gentle-ai\.extraFiles\.\<name>\.text



Inline content\. Set exactly one of text or source\.



*Type:*
null or strings concatenated with “\\n”



*Default:*

```nix
null
```



## programs\.gentle-ai\.extraFiles\.\<name>\.unionLists



With ` mode = "merge" `, the dotted paths to arrays that accumulate
instead of being replaced\. Everything else follows the same rule as
` secrets.merge `: an array is replaced unless it is named here\.



*Type:*
list of string



*Default:*

```nix
[ ]
```



*Example:*

```nix
[ "hooks.SessionStart" ]
```



## programs\.gentle-ai\.install\.channel



Release channel\.



*Type:*
null or string



*Default:*

```nix
null
```



## programs\.gentle-ai\.install\.scope



Install scope\.



*Type:*
null or string



*Default:*

```nix
null
```



## programs\.gentle-ai\.mcpServers



MCP servers, keyed by name\. A server a component already configures does
not need an entry here; this is for the ones only you know about\.

Rendered by ` gentle-nix mcp ` as post-processing of the tree, not by
Gentle AI itself: wiring a user-declared server is not something Gentle
AI does imperatively\. Every enabled client can express one, including
hermes (a stdio-only YAML shape; a ` url `-based server is refused for
it) and the OS-variant IDE clients this module resolves through
` clientLocations ` (windsurf, trae-ide, vscode-copilot, antigravity)\.



*Type:*
attribute set of (submodule)



*Default:*

```nix
{ }
```



## programs\.gentle-ai\.mcpServers\.\<name>\.enable



Whether the client should start this server\.



*Type:*
null or boolean



*Default:*

```nix
null
```



## programs\.gentle-ai\.mcpServers\.\<name>\.args



Arguments for the command\.



*Type:*
list of string



*Default:*

```nix
[ ]
```



## programs\.gentle-ai\.mcpServers\.\<name>\.command



Executable for a local server\.



*Type:*
null or string



*Default:*

```nix
null
```



## programs\.gentle-ai\.mcpServers\.\<name>\.env



Environment for the command\.



*Type:*
attribute set of string



*Default:*

```nix
{ }
```



## programs\.gentle-ai\.mcpServers\.\<name>\.headers



Credentials a remote server takes in an HTTP header\. Without them a
hosted endpoint can be named but not reached\.



*Type:*
attribute set of string



*Default:*

```nix
{ }
```



*Example:*

```nix
{ Authorization = "Bearer @TOKEN@"; }
```



## programs\.gentle-ai\.mcpServers\.\<name>\.url



Endpoint for a remote server\. Mutually exclusive with command\.



*Type:*
null or string



*Default:*

```nix
null
```



## programs\.gentle-ai\.models\.claudePhases



Claude phase assignments carrying both a model and an effort\.



*Type:*
attribute set of anything



*Default:*

```nix
{ }
```



*Example:*

```nix
{ sdd-apply = { model = "opus"; effort = "high"; }; }
```



## programs\.gentle-ai\.models\.codexCarril



Codex carril to model id\.



*Type:*
attribute set of string



*Default:*

```nix
{ }
```



## programs\.gentle-ai\.models\.codexOrchestrator



Model and effort for the Codex main session\.



*Type:*
null or (attribute set of anything)



*Default:*

```nix
null
```



## programs\.gentle-ai\.models\.codexPhases



Codex phase to model id\.



*Type:*
attribute set of string



*Default:*

```nix
{ }
```



## programs\.gentle-ai\.openCodePlugins



The OpenCode plugins to configure, keyed by Gentle AI’s own id\. The names are
deliberately not enumerated here: Gentle AI rejects one it does not know
rather than ignoring it, so a OpenCode plugin it gains works the day it ships\.



*Type:*
attribute set of (submodule)



*Default:*

```nix
{ }
```



## programs\.gentle-ai\.openCodePlugins\.\<name>\.enable



Whether to enable the ‹name› OpenCode plugin\.



*Type:*
boolean



*Default:*

```nix
false
```



*Example:*

```nix
true
```



## programs\.gentle-ai\.overrideRendered



Arbitrary post-processing of the rendered tree, applied after
` extraFiles `\. The derivation holds ` tree/ ` and ` manifest.json `\.



*Type:*
function that evaluates to a(n) package



*Default:*

```nix
lib.id
```



## programs\.gentle-ai\.permissions\.allow



Rules allowed on top of the shipped guardrails\.



*Type:*
list of string



*Default:*

```nix
[ ]
```



## programs\.gentle-ai\.permissions\.ask



Rules that prompt on top of the shipped guardrails\.



*Type:*
list of string



*Default:*

```nix
[ ]
```



## programs\.gentle-ai\.permissions\.deny



Rules denied on top of the shipped guardrails\.



*Type:*
list of string



*Default:*

```nix
[ ]
```



## programs\.gentle-ai\.persona



Persona applied to the generated guidance\.



*Type:*
null or string



*Default:*

```nix
null
```



## programs\.gentle-ai\.piProvisionExtra



` --extra <source> ` arguments for the Pi packages ` providers.pi.packages `
declares that name none of Pi’s fixed packages, in the same order
` gentle-nix provision --print ` would sort them\.



*Type:*
list of string *(read only)*



*Default:*

```nix
[ ]
```



## programs\.gentle-ai\.piProvisionOverrides



` --override name=source ` arguments ` gentle-nix provision ` needs to
rewrite Pi’s fixed install sequence back to what
` providers.pi.packages ` and the plugin channels declare, now that
neither is in the rendered document\. Keyed the same way
` providers.pi.packages ` is: by the npm package name a fixed Pi
package installs as\.



*Type:*
attribute set of string *(read only)*



*Default:*

```nix
{ }
```



## programs\.gentle-ai\.preset



Preset the installation starts from\.



*Type:*
null or string



*Default:*

```nix
null
```



## programs\.gentle-ai\.providers



Clients to configure, keyed by Gentle AI’s own provider id\.



*Type:*
attribute set of (submodule)



*Default:*

```nix
{ }
```



*Example:*

```nix
{
  opencode.enable = true;
  claude-code = {
    enable = true;
    skills = [ "cognitive-doc-design" ];
    settings.theme = "system";
  };
}

```



## programs\.gentle-ai\.providers\.\<name>\.enable



Whether to enable the ‹name› client\.



*Type:*
boolean



*Default:*

```nix
false
```



*Example:*

```nix
true
```



## programs\.gentle-ai\.providers\.\<name>\.package



This client’s own binary, made available to the renderer\.

Gentle AI decides what to stage for a client by running it: v3\.3\.0
onward runs ` opencode --version ` to choose between the v1 and v2
managed runtime assets, and a Nix build sandbox has no client of
its own\. OpenCode is the client probed today, and it is probed on
every render rather than only on the ones that use it, because the
default component set stages the OpenCode logo plugin: even a
configuration that never mentions OpenCode needs an answer\. Unset,
` pkgs.opencode ` gives one, and an installation whose OpenCode is a
different build should name its own – the variant staged follows
the build that answers, and a mismatch stages the wrong plugin
directory without saying so\.

Nix never installs this: it is the render’s evidence, not a
delivered program\. A client whose renderer does not interrogate it
ignores the value\.



*Type:*
null or package



*Default:*

```nix
null
```



*Example:*

```nix
pkgs.opencode
```



## programs\.gentle-ai\.providers\.\<name>\.packages



Pi packages this installation adds, keyed by package name with a Pi
install source as the value: ` npm:<name>[@version] `,
` git:<host>/<user>/<repo>[@ref] `, an ` https:// ` or ` ssh:// ` URL, or
an absolute local path – any other shape, such as a bare package
name missing its ` npm: ` prefix, is refused at eval\. A Pi extension
is itself an npm (or git) package, installed the same way as
gentle-pi’s own harness, so this is where one is declared\.

` gentle-pi ` and ` gentle-engram ` are managed by a channel instead:
` providers.pi.release ` and ` components.engram.release `\. Both are
refused here at eval, and so is ` pi-mcp-adapter `: it is the
retired legacy MCP transport, its servers live in Pi’s native
` mcp.json ` now, and declaring it would reintroduce the adapter
this module retires\. A key naming
one of Pi’s own remaining fixed packages
(` @juicesharp/rpiv-ask-user-question `, ` pi-web-access `,
` pi-btw `) overrides that package’s install source in place
rather than adding a second entry alongside it\.

Removing a package from this set retires its installed entry on
the next switch, the same way changing its source while the name
stays the same does – both are recorded against what the
previous switch declared, the same way a channel change retires
` gentle-pi ` or ` gentle-engram `\. The very first switch after this
behavior was added has no earlier declaration to compare
against, so a package already removed before that switch still
needs one manual ` pi remove `; every removal after it is
automatic\. A dropped key naming one of Pi’s own remaining fixed
packages goes back to that package’s harness default instead of
being removed, since the key only ever overrode its source\.

Only Pi reads this; a provider other than pi is refused for
setting it\.



*Type:*
attribute set of string



*Default:*

```nix
{ }
```



*Example:*

```nix
{ pi-btw = "npm:pi-btw"; }
```



## programs\.gentle-ai\.providers\.\<name>\.activeProfile



Names one of this provider’s ` profiles ` to activate\.

For Pi, the renderer writes it into gentle-pi’s global profile
store alongside the profiles themselves and materialises that
profile’s routing and orchestrator defaults, the same thing
running ` /gentle:profiles ` inside Pi would do\. Declaring it here
is the declarative form of that command: the profile named wins
over whatever gentle-pi last had active, on the next switch\.

Only Pi reads this; a profile is otherwise activated by the
client’s own runtime\.



*Type:*
null or string



*Default:*

```nix
null
```



*Example:*

```nix
"cheap"
```



## programs\.gentle-ai\.providers\.\<name>\.guardrails



The runtime guard policy Pi applies to itself, written to
` .pi/gentle-ai/runtime-guardrails.json `\.

Null leaves the file unwritten and the harness’s own default in
place, which is the built-in confirmation for every guarded
command\. Naming it here is what makes the policy declarative: the
file is read-only at runtime and no command of Pi’s writes it, so
a rendered copy is the only thing that answers\.

Two things outrank it, in this order: a project’s own
` .pi/gentle-ai/runtime-guardrails.json `, and
` GENTLE_PI_AUTONOMOUS_MODE=1 ` in the environment, which forces the
mode on regardless of this file\. Neither is exposed as an option,
because two ways to say one thing is how a policy stops being
readable\.

Only Pi reads this; a provider other than pi setting it is refused
at eval\.



*Type:*
null or (submodule)



*Default:*

```nix
null
```



## programs\.gentle-ai\.providers\.\<name>\.guardrails\.autonomousMode



Whether the guarded commands run without asking\. With it
off, a guarded command falls back to the harness’s built-in
confirmation; with it on, each one takes its action from
` guardedCommands `, or the default for its key\.



*Type:*
boolean



*Default:*

```nix
false
```



## programs\.gentle-ai\.providers\.\<name>\.guardrails\.guardedCommands



What each guarded command does once ` autonomousMode ` is on,
keyed by the command: ` gitPush `, ` gitRebase `,
` gitBranchDeleteForce `, ` npmPublish ` or ` piRemove `\. An
unknown key is refused rather than ignored, and a key left
out keeps its default – allow for ` git push `, confirm for
every other one, block for ` npm publish `\.

` allow `, ` confirm ` and ` block ` are the whole domain: there
is no way to say “ask unless this”, so a command left on
` confirm ` is the one that keeps asking\.



*Type:*
attribute set of (one of “allow”, “confirm”, “block”)



*Default:*

```nix
{ }
```



*Example:*

```nix
{ npmPublish = "allow"; }
```



## programs\.gentle-ai\.providers\.\<name>\.launcher



The standalone ` gentle-shell ` launcher this installation puts on
PATH\. See ` enable ` and ` package ` inside\.

Only Pi reads this; a provider other than pi setting it is refused
at eval\.



*Type:*
submodule



*Default:*

```nix
{ }
```



## programs\.gentle-ai\.providers\.\<name>\.launcher\.enable



Put the standalone ` gentle-shell ` launcher on PATH\.

gentle-shell is its own entry point: it runs the Pi this
flake packages (` pi-coding-agent `, under Node, selected
through ` GENTLE_SHELL_PI `), applies the version gate, and boots
the session in its own home
(` ~/.gentle-shell/agent `) unless ` --link ` – or
` gentle-shell home link ` – reuses ` ~/.pi/agent `\. That
distinction matters here: this module renders into
` ~/.pi/agent `, so a launcher left on its default home runs
without anything this flake renders\. Linking the two homes
is what makes them meet, and it is a runtime decision the
launcher owns, not a file this module writes\.

Enabling it also makes Pi provision gentle-pi from the
launcher package’s own ` lib/gentle-shell ` directory instead
of the source ` providers.pi.release ` names, so ` pi ` and
` gentle-shell --link ` load a single copy rather than the
launcher injecting its own next to the one Pi installed\.
Disabling it restores the channel source\.

It is off by default: the binary is only worth building for
an installation that actually launches it, and enabling it
does not require ` providers.pi.enable ` – the launcher is
standalone and carries its own runtime\.



*Type:*
boolean



*Default:*

```nix
false
```



## programs\.gentle-ai\.providers\.\<name>\.launcher\.package



Which gentle-shell build to put on PATH\.

Null resolves to this flake’s own build of the channel
` providers.pi.release ` selects (` packages/gentle-shell.nix `,
built from the repository archive with the dependencies its
pnpm lockfile pins, wired to run this flake’s packaged Pi)\.
An installation that wants a different
build – a locally patched one, say – names it here\.



*Type:*
null or package



*Default:*

```nix
null
```



*Example:*

```nix
pkgs.gentle-shell
```



## programs\.gentle-ai\.providers\.\<name>\.mcpServers



MCP servers for this client only, replacing the flat set\. A client
that identifies itself to a server, or one an installation gives
tools the others have no use for, is named here; the rest take the
flat set\.

Rendered by ` gentle-nix mcp ` the same way the top-level
` programs.gentle-ai.mcpServers ` is; see that option for which
clients can express one\.



*Type:*
attribute set of (submodule)



*Default:*

```nix
{ }
```



## programs\.gentle-ai\.providers\.\<name>\.mcpServers\.\<name>\.enable



Whether the client should start this server\.



*Type:*
null or boolean



*Default:*

```nix
null
```



## programs\.gentle-ai\.providers\.\<name>\.mcpServers\.\<name>\.args



Arguments for the command\.



*Type:*
list of string



*Default:*

```nix
[ ]
```



## programs\.gentle-ai\.providers\.\<name>\.mcpServers\.\<name>\.command



Executable for a local server\.



*Type:*
null or string



*Default:*

```nix
null
```



## programs\.gentle-ai\.providers\.\<name>\.mcpServers\.\<name>\.env



Environment for the command\.



*Type:*
attribute set of string



*Default:*

```nix
{ }
```



## programs\.gentle-ai\.providers\.\<name>\.mcpServers\.\<name>\.headers



Credentials a remote server takes in an HTTP header\. Without them a
hosted endpoint can be named but not reached\.



*Type:*
attribute set of string



*Default:*

```nix
{ }
```



*Example:*

```nix
{ Authorization = "Bearer @TOKEN@"; }
```



## programs\.gentle-ai\.providers\.\<name>\.mcpServers\.\<name>\.url



Endpoint for a remote server\. Mutually exclusive with command\.



*Type:*
null or string



*Default:*

```nix
null
```



## programs\.gentle-ai\.providers\.\<name>\.modelFamily



The client whose model profile this one borrows, by Gentle AI’s own
id\.

A client with no catalogue of its own — Pi runs on whatever provider
it was pointed at — has a profile that can only assign reasoning
effort\. Naming the provider it actually runs on takes that
provider’s model table too, the one Gentle AI tunes, instead of
restating it here\.

The agents that table does not name keep the profile’s levels, and
` models ` still wins over both\.



*Type:*
null or string



*Default:*

```nix
null
```



*Example:*

```nix
"codex"
```



## programs\.gentle-ai\.providers\.\<name>\.modelPreset



One of Gentle AI’s own model profiles for this client, by name\.
Profiles are per client because subscriptions are: the cheap tier on
one and the expensive tier on another is a thing you can want, and a
single global profile cannot say it\.

Naming the profile rather than restating the models it resolves to
is what keeps it the profile Gentle AI recommends today\. An
assignment set explicitly in ` models ` still wins over it\.

Not every client offers profiles; one that does not is reported
rather than accepted and ignored\.



*Type:*
null or string



*Default:*

```nix
null
```



*Example:*

```nix
"economy"
```



## programs\.gentle-ai\.providers\.\<name>\.modelProviders



Pi’s own custom-provider overlay (` ~/.pi/agent/models.json `),
keyed by provider id\. The value is passed through exactly as
written into ` {"providers": ...} ` – no field is invented or
defaulted by this module, and Pi validates the file itself at
startup, so a wrong field surfaces as its diagnostic there, not
as a build failure\.

The file exists because two Pi runtimes pass ` --no-extensions `
– notably the review host relay’s locked-down reviewer
subprocess – and therefore never see a provider registered by
a Pi package; the overlay is read from the agent dir
independently of extensions\.

This module owns the file whole: it is written as one file, not
merged, because Pi only ever reads it\. An existing hand-written
` models.json ` must be removed before the first switch, since
home-manager will not replace a real file with a store symlink\.

This is not the same file as ` models ` above, which routes this
provider’s phases and agents into ` .pi/gentle-ai/models.json `\.

Only Pi reads this; a provider other than pi is refused for
setting it\.



*Type:*
attribute set of attribute set of anything



*Default:*

```nix
{ }
```



## programs\.gentle-ai\.providers\.\<name>\.models



Model assignments in this provider’s own vocabulary, keyed by the
phase or agent it routes\. Providers express models differently — an
alias, a reasoning effort, a provider/model pair — so values are
passed through as written\.

Where the client also offers a ` modelPreset `, what is named here
wins over what the profile would have given that key\.



*Type:*
attribute set of anything



*Default:*

```nix
{ }
```



*Example:*

```nix
{ sdd-apply = "opus"; }
```



## programs\.gentle-ai\.providers\.\<name>\.orchestratorMode



Force gentle-pi’s orchestrator workflow mode for every process this
home starts, instead of letting each profile’s own ` workflow ` decide\.

This is the escape hatch for headless and CI runs, where there is no
session to switch profiles in: it is exported as
` GENTLE_PI_ORCHESTRATOR_MODE `, which gentle-pi applies to the process
rather than persisting\. Leave it null so switching profiles keeps
changing the mode, which a global value would freeze\.



*Type:*
null or one of “organic”, “full-delegation”



*Default:*

```nix
null
```



## programs\.gentle-ai\.providers\.\<name>\.profileStrategy



How profiles are materialised for this client: generated alongside
the default agents, or left to an external profile manager that
keeps one active at a time\. Omitted, Gentle AI detects it\.

This is OpenCode’s own concept: Pi’s profiles live in gentle-pi’s
profile store instead, and are switched with ` activeProfile `
rather than a materialisation strategy\.



*Type:*
null or string



*Default:*

```nix
null
```



*Example:*

```nix
"generated-multi"
```



## programs\.gentle-ai\.providers\.\<name>\.profiles



Named SDD profiles for this client, switchable at runtime\.

OpenCode generates its own orchestrator and phase agents per
profile, alongside the default set, so a task can run on cheap
models without reconfiguring anything\. Pi has no agents of its
own to generate: it keeps these in gentle-pi’s global profile
store, ` ~/.pi/gentle-ai/profiles.json `, and its own ` apply `
switches between them; see ` activeProfile ` for declaring which
one is active\. A profile’s name follows gentle-pi’s own rule —
letters or digits, then letters, digits, ` . `, ` _ ` or ` - `, at most
64 characters — because that is the name gentle-pi has to accept
it under, on Pi\.



*Type:*
attribute set of (submodule)



*Default:*

```nix
{ }
```



*Example:*

```nix
{
  cheap.orchestrator = {
    provider = "anthropic";
    model = "claude-haiku";
  };
}

```



## programs\.gentle-ai\.providers\.\<name>\.profiles\.\<name>\.controlledEngineering



Turn on gentle-pi’s Controlled Engineering for this profile: authoring
rules against machinery nobody asked for, plus its writer and
verifier reminders\.

Only Pi carries this, beside ` workflow ` in gentle-pi’s own profile
store\. ` false ` writes nothing, so leaving it off keeps the rendered
document exactly as it was; on its own it keeps the ` organic ` mode\.



*Type:*
boolean



*Default:*

```nix
false
```



## programs\.gentle-ai\.providers\.\<name>\.profiles\.\<name>\.defaultEffort



Reasoning effort every assignment in this profile takes when it
states none of its own\.

A profile is usually uniform in effort: the one you switch to for a
cheap task is low throughout, the one for a hard change is high
throughout\. Repeating that level on every phase says nothing the
profile does not already say once here\.

It reaches only this profile’s own assignments — ` orchestrator `
and every entry of ` phases `\. An assignment that states an effort
keeps it, and ` models ` and ` roles.<id>.model ` are not this
profile’s to fill\.

Passed through as written, the same way ` effort ` is: which levels
a client accepts is the client’s own answer, not this module’s\.



*Type:*
null or string



*Default:*

```nix
null
```



*Example:*

```nix
"high"
```



## programs\.gentle-ai\.providers\.\<name>\.profiles\.\<name>\.fallbacks



Ordered models gentle-pi falls back to when an agent’s own model
fails with a quota, auth, rate-limit, unavailable-provider, timeout
or network error, keyed by agent name – ` orchestrator ` or a
phase – or by ` * ` for every agent of this profile without a chain
of its own\. A phase whose gentle-pi agent is named differently,
such as ` sdd-propose `, is written under that agent’s name\.

gentle-pi keeps these in their own file,
` ~/.pi/gentle-ai/profile-fallbacks.json `, next to the profile
store\. A chain holds at most 8 steps and names each model once;
gentle-pi discards the whole file when any chain breaks a rule,
so ` gentle-nix pi routing ` refuses such a chain at build time
instead\. A step takes no ` tier `, and ` defaultEffort ` does not
reach it: a step without an ` effort ` keeps the level the session
already runs at\.

Only Pi reads this; a provider other than pi is refused for
setting it\.



*Type:*
attribute set of list of (submodule)



*Default:*

```nix
{ }
```



*Example:*

```nix
{
  orchestrator = [
    {
      provider = "openai";
      model = "gpt-5.6";
      effort = "high";
    }
  ];
  "*" = [
    {
      provider = "anthropic";
      model = "claude-sonnet-5";
    }
  ];
}

```



## programs\.gentle-ai\.providers\.\<name>\.profiles\.\<name>\.fallbacks\.\<name>\.\*\.effort



Reasoning effort, where the provider expresses one\.



*Type:*
null or string



*Default:*

```nix
null
```



## programs\.gentle-ai\.providers\.\<name>\.profiles\.\<name>\.fallbacks\.\<name>\.\*\.model



Model id within the provider\.



*Type:*
string



## programs\.gentle-ai\.providers\.\<name>\.profiles\.\<name>\.fallbacks\.\<name>\.\*\.provider



Model provider id\.



*Type:*
string



## programs\.gentle-ai\.providers\.\<name>\.profiles\.\<name>\.orchestrator



Model this profile’s orchestrator runs on\.



*Type:*
null or (submodule)



*Default:*

```nix
null
```



## programs\.gentle-ai\.providers\.\<name>\.profiles\.\<name>\.orchestrator\.effort



Reasoning effort, where the provider expresses one\.



*Type:*
null or string



*Default:*

```nix
null
```



## programs\.gentle-ai\.providers\.\<name>\.profiles\.\<name>\.orchestrator\.model



Model id within the provider\.



*Type:*
string



## programs\.gentle-ai\.providers\.\<name>\.profiles\.\<name>\.orchestrator\.provider

Model provider id\.



*Type:*
string



## programs\.gentle-ai\.providers\.\<name>\.profiles\.\<name>\.orchestrator\.tier



gentle-pi’s service tier for this assignment: ` fast ` asks the
provider for its priority tier, ` standard ` for its default one\.
Omitted, gentle-pi uses its own default\.

gentle-pi applies it only to the OpenAI and OpenAI Codex models
that offer a fast tier and ignores it on every other model, so a
profile can set it without knowing which of its models honour it\.
Pi’s own ` models ` takes the same field, as ` tier ` on an entry\.

Only Pi reads this; a provider other than pi is refused for
setting it\.



*Type:*
null or one of “standard”, “fast”



*Default:*

```nix
null
```



*Example:*

```nix
"fast"
```



## programs\.gentle-ai\.providers\.\<name>\.profiles\.\<name>\.phases



Model per SDD phase within this profile\.



*Type:*
attribute set of (submodule)



*Default:*

```nix
{ }
```



*Example:*

```nix
{
  sdd-apply = {
    provider = "anthropic";
    model = "claude-sonnet-5";
  };
}

```



## programs\.gentle-ai\.providers\.\<name>\.profiles\.\<name>\.phases\.\<name>\.effort



Reasoning effort, where the provider expresses one\.



*Type:*
null or string



*Default:*

```nix
null
```



## programs\.gentle-ai\.providers\.\<name>\.profiles\.\<name>\.phases\.\<name>\.model



Model id within the provider\.



*Type:*
string



## programs\.gentle-ai\.providers\.\<name>\.profiles\.\<name>\.phases\.\<name>\.provider



Model provider id\.



*Type:*
string



## programs\.gentle-ai\.providers\.\<name>\.profiles\.\<name>\.phases\.\<name>\.tier



gentle-pi’s service tier for this assignment: ` fast ` asks the
provider for its priority tier, ` standard ` for its default one\.
Omitted, gentle-pi uses its own default\.

gentle-pi applies it only to the OpenAI and OpenAI Codex models
that offer a fast tier and ignores it on every other model, so a
profile can set it without knowing which of its models honour it\.
Pi’s own ` models ` takes the same field, as ` tier ` on an entry\.

Only Pi reads this; a provider other than pi is refused for
setting it\.



*Type:*
null or one of “standard”, “fast”



*Default:*

```nix
null
```



*Example:*

```nix
"fast"
```



## programs\.gentle-ai\.providers\.\<name>\.profiles\.\<name>\.workflow



Who writes in this profile’s sessions\.

` organic ` lets the orchestrator implement inline and delegate only
when a delegation trigger fires\. ` full-delegation ` never lets it
implement: every authorized change goes to a bounded writer, small
ones included\.

Only Pi carries this, because the mode belongs to gentle-pi’s own
profile store\. ` organic ` writes nothing — it is the absence of the
entry — so declaring it, or leaving it out, keeps the rendered
document exactly as it was\.



*Type:*
null or one of “organic”, “full-delegation”



*Default:*

```nix
null
```



## programs\.gentle-ai\.providers\.\<name>\.provisionEnvironment



Environment given to this client’s provisioning commands\.

A package installer is free to expect things a Nix machine does not
have — an FHS path, a system extractor, a writable prefix — and it
usually offers a variable to say so\. Setting it here keeps that
answer with the declaration instead of in a shell profile that the
activation does not read anyway\.



*Type:*
attribute set of string



*Default:*

```nix
{ }
```



*Example:*

```nix
{ GENTLE_PI_SKIP_GENTLE_AI_INSTALL = "1"; }
```



## programs\.gentle-ai\.providers\.\<name>\.provisionPackages



Run the package installation this client’s harness needs, using the
client’s own tool, during activation\.

Some clients keep their harness in packages rather than in files —
Pi is the one that does today\. Rendering produces the configuration
around such a harness but cannot produce the harness itself, because
installing it means running that client’s installer against a
network\. Enabling this runs exactly the commands Gentle AI declares
for the client, once per change to that command list, and skips with
a message when the client’s own binary is not on PATH\.

It is off by default: it is the one part of this module that
reaches the network, and what it installs is not tracked by Nix\.



*Type:*
boolean



*Default:*

```nix
false
```



## programs\.gentle-ai\.providers\.\<name>\.provisionRefresh



Run this client’s provisioning commands on every activation instead
of once per change to the command list\.

The commands a client declares name packages without naming
versions, so their text never changes while what they resolve to
does\. Stamping them by their own text therefore means they run once
and the packages stay at whatever the first activation installed,
with no signal that a newer one exists\.

Enabling this trades a network call on every switch for packages
that follow their channel\. It is off by default because the cost is
paid by every activation, including the ones that changed nothing\.



*Type:*
boolean



*Default:*

```nix
false
```



## programs\.gentle-ai\.providers\.\<name>\.quietTools



Whether Pi renders its own tool rows for the commands the harness
already shows (` read `, ` bash `, ` ls `, ` find `, ` grep `) quietly\. With
it off, ` GENTLE_PI_QUIET_TOOLS=0 ` is exported for the session so
those rows come back\.

Only Pi reads this; a provider other than pi setting it is refused
at eval\.



*Type:*
boolean



*Default:*

```nix
true
```



## programs\.gentle-ai\.providers\.\<name>\.release



Which gentle-pi release Pi installs, by channel\.

` stable ` is the exact published npm release this flake supports,
installed explicitly so a switch cannot silently follow npm’s
latest tag\. ` main ` is the tip of gentle-pi’s main branch pinned to
a revision, installed from git instead of npm – the same “a pin
is how a flake expresses a branch” argument
` programs.gentle-ai.release ` makes for Gentle AI’s own beta
channel\. ` pi-versions.nix ` is the table these names index\.

gentle-pi is not a package this flake builds: Nix only supplies
the install source Pi’s ` pi install ` uses at activation\. Only Pi
reads this; a provider other than pi setting it is refused at
eval\.



*Type:*
one of “main”, “stable”



*Default:*

```nix
"stable"
```



## programs\.gentle-ai\.providers\.\<name>\.secrets\.merge



Like ` programs.gentle-ai.secrets.merge `, but every path is
relative to ‹name›'s own root; see ` paths ` above for the
` ../ ` escape hatch and how a per-provider path is resolved to
the home-relative spelling the merge step actually uses\. This is
the preferred spelling over the global option’s home-relative
paths: declaring a merge target here takes no knowledge of
where Gentle AI rooted ‹name›, only what the client itself
calls the file\. Global and per-provider entries are folded into
the same merge set, so the two forms are interchangeable\.



*Type:*
list of (string or (submodule))



*Default:*

```nix
[ ]
```



*Example:*

```nix
[
  {
    path = "agent/settings.json";
    unionLists = [ "packages" ];
  }
]

```



## programs\.gentle-ai\.providers\.\<name>\.secrets\.paths



Like ` programs.gentle-ai.secrets.paths `, but every entry is
relative to ‹name›'s own root instead of the home directory, so
declaring one takes no knowledge of where Gentle AI rooted this
client\. Resolved against that root and folded into the same
withheld set the global option populates – both forms are
interchangeable, and an entry declared here reaches exactly the
same file a home-relative path in the global option would have
named\.

A leading ` ../ ` reaches outside the root for the rare file a
client keeps beside it rather than inside it\. The result is
still normalised to a home-relative path, and an entry that
would resolve outside the home directory entirely is refused at
eval rather than silently clipped\.



*Type:*
list of string



*Default:*

```nix
[ ]
```



*Example:*

```nix
[ "mcp/atlas.json" ]
```



## programs\.gentle-ai\.providers\.\<name>\.settings



Provider-specific configuration the neutral contract does not model\.
It is recursively merged into this provider’s settings and no other’s\.



*Type:*
attribute set of anything



*Default:*

```nix
{ }
```



*Example:*

```nix
{ share = "disabled"; }
```



## programs\.gentle-ai\.providers\.\<name>\.skills



Skills for this provider only\. Null takes the globally enabled
skills, so a provider is named here only when it must differ\.

Resolved by ` gentle-nix skills ` as post-processing of the tree,
not by Gentle AI itself: the document’s own ` skills ` field is one
flat list shared by every client, so a per-client override has no
shape to travel through it\. This client’s skills directory is
pruned down to exactly this list once activation renders – a
full replacement of the globally enabled skills for this client
only, not a further narrowing of them, so the top-level ` skills `
option’s own disabled entries are not applied on top of it\.



*Type:*
null or (list of string)



*Default:*

```nix
null
```



## programs\.gentle-ai\.release



Which Gentle AI release to build, by channel\.

` stable ` is the newest tagged release\. ` beta ` is the tip of Gentle AI’s
main branch, which is what ` gentle-ai upgrade --channel beta ` resolves
to\. ` contract ` is main with the declarative configuration contract this
module renders through on top, and is the default only because no
upstream channel has that contract yet: choosing another one builds
fine and then fails when the renderer runs, because ` gentle-ai config `
does not exist there\.

Setting ` package ` directly overrides this\.



*Type:*
one of “beta”, “contract”, “stable”



*Default:*

```nix
"contract"
```



## programs\.gentle-ai\.rendered



The rendered tree, after extraFiles and overrideRendered\.



*Type:*
package *(read only)*



## programs\.gentle-ai\.review\.mode



Global review kill switch\. Left unset, the machine’s own setting stands:
this is a user-owned choice, so declaring it is opting into managing it\.



*Type:*
null or string



*Default:*

```nix
null
```



## programs\.gentle-ai\.roles



Logical agent roles, keyed by id\. References name ids, never rendered names\.



*Type:*
attribute set of (submodule)



*Default:*

```nix
{ }
```



*Example:*

```nix
{
  orchestrator = {
    renderedName = "my-orchestrator";
    mode = "primary";
    references = [ "apply" ];
  };
  apply = {
    renderedName = "my-apply";
    mode = "subagent";
  };
}

```



## programs\.gentle-ai\.roles\.\<name>\.description



One-line description shown by the client\.



*Type:*
null or string



*Default:*

```nix
null
```



## programs\.gentle-ai\.roles\.\<name>\.hidden



Whether the client hides this role from its agent list\.



*Type:*
null or boolean



*Default:*

```nix
null
```



## programs\.gentle-ai\.roles\.\<name>\.mode



Whether the operator addresses this role directly or another role
delegates to it\.



*Type:*
null or one of “primary”, “subagent”



*Default:*

```nix
null
```



## programs\.gentle-ai\.roles\.\<name>\.model



Model this role runs on\.



*Type:*
null or (submodule)



*Default:*

```nix
null
```



## programs\.gentle-ai\.roles\.\<name>\.model\.effort



Reasoning effort, where the provider expresses one\.



*Type:*
null or string



*Default:*

```nix
null
```



## programs\.gentle-ai\.roles\.\<name>\.model\.model



Model id within the provider\.



*Type:*
string



## programs\.gentle-ai\.roles\.\<name>\.model\.provider



Model provider id\.



*Type:*
string



## programs\.gentle-ai\.roles\.\<name>\.prompt



System prompt for this role\.



*Type:*
null or strings concatenated with “\\n”



*Default:*

```nix
null
```



## programs\.gentle-ai\.roles\.\<name>\.references



Ids of the roles this one delegates to\.



*Type:*
list of string



*Default:*

```nix
[ ]
```



## programs\.gentle-ai\.roles\.\<name>\.renderedName



Name this role is rendered as\. Null renders it under its id\. Other
roles always reference the id, so changing this is one edit\.



*Type:*
null or string



*Default:*

```nix
null
```



## programs\.gentle-ai\.roles\.\<name>\.tools



Tools this role may use\. Null leaves the client’s default\.



*Type:*
null or (list of string)



*Default:*

```nix
null
```



## programs\.gentle-ai\.runtimeWritablePaths



Rendered paths the client rewrites at runtime\. Like ` secrets.paths `
they are kept out of the projection and written as real files at
activation, but without placeholder substitution: what the client
needs here is not a credential but a file it can write, and a store
symlink can be neither written nor kept through the
temp-file-and-rename such a write goes through\.

The declaration is a seed: it is rewritten on every activation, so
what the client changes at runtime lasts until the next switch\. An
entry naming a path the render does not produce fails at activation,
naming the path\.

Every entry is relative to the home directory\.



*Type:*
list of string



*Default:*

```nix
[ ]
```



*Example:*

```nix
[ ".pi/gentle-ai/profiles.json" ]
```



## programs\.gentle-ai\.schemaVersion



Version of the Gentle AI configuration schema this document is written
against\. Gentle AI rejects a version it cannot interpret, so pinning it
turns an incompatible upgrade into a build failure rather than a silent
reinterpretation\.



*Type:*
string



*Default:*

```nix
"v1"
```



## programs\.gentle-ai\.sdd\.mode



SDD orchestrator mode\.



*Type:*
null or string



*Default:*

```nix
null
```



## programs\.gentle-ai\.sdd\.strictTdd



Whether SDD phases enforce strict TDD\.



*Type:*
boolean



*Default:*

```nix
false
```



## programs\.gentle-ai\.secrets\.envFiles



Files of ` NAME=value ` lines, each supplying a placeholder\. This is the
shape a shell-sourced secret file already has, and the shape a sops
template can render, so an existing one needs no rewriting\.

An unreadable file is reported and its placeholders stay unresolved\.



*Type:*
list of string



*Default:*

```nix
[ ]
```



*Example:*

```nix
[ "/home/you/.config/secrets/mcp.env" ]
```



## programs\.gentle-ai\.secrets\.merge



Rendered paths Gentle AI shares with the client itself\. Claude Code
keeps its OAuth and project history in ` .claude.json `, Codex its
per-project trust levels in ` config.toml `, so writing the rendered
copy over them would take that state with it\. The fragment is merged
in instead and everything it does not mention is left alone\.

JSON and TOML are supported; TOML keeps its comments and ordering\.
Merging is additive, so a server dropped from the document is not
removed from the file — that entry may be one the client wrote, and
this file is not ours to prune\.

An entry is a path, or an attribute set naming the arrays in it the
client appends to itself\. See ` unionLists ` for when that matters\.

Every path here is relative to the home directory\.
` providers.<name>.secrets.merge ` takes the same entries relative to
that client’s own root instead, and is the preferred spelling: it
needs no knowledge of where Gentle AI rooted the client, only what
the client itself calls the file\.



*Type:*
list of (string or (submodule))



*Default:*

```nix
[ ]
```



*Example:*

```nix
[
  ".claude.json"
  {
    path = ".pi/agent/settings.json";
    unionLists = [ "packages" ];
  }
]

```



## programs\.gentle-ai\.secrets\.paths



Rendered paths that carry a credential and that Gentle AI owns whole\.
They are kept out of the projection and written as real files at
activation with every placeholder below replaced, because a store
symlink can be neither private nor written\.

Every entry here is relative to the home directory, which means
knowing where Gentle AI rooted the client that owns it\.
` providers.<name>.secrets.paths ` takes the same entries relative to
that client’s own root instead, and is the preferred spelling for a
path that belongs to one client\.



*Type:*
list of string



*Default:*

```nix
[ ]
```



*Example:*

```nix
[ ".claude/mcp/atlas.json" ]
```



## programs\.gentle-ai\.secrets\.placeholders



Maps a placeholder name to a file holding its value, read at
activation\. ` ATLAS_TOKEN ` replaces every ` @ATLAS_TOKEN@ ` in the paths
above\. A sops-nix or agenix secret exposes exactly such a path\.



*Type:*
attribute set of string



*Default:*

```nix
{ }
```



*Example:*

```nix
{ ATLAS_TOKEN = config.sops.secrets."ai/atlas-token".path; }
```



## programs\.gentle-ai\.settings



Raw ` selection ` fields merged last, overriding everything the grouped
options produced\. This is the escape hatch for a contract field newer
than this module\.



*Type:*
attribute set of anything



*Default:*

```nix
{ }
```



*Example:*

```nix
{ someNewContractField = true; }
```



## programs\.gentle-ai\.skills



Skills, keyed by Gentle AI’s own id\. Naming none installs every skill
Gentle AI ships, so this is only for narrowing that: an entry set to
false excludes one skill and leaves the rest, and any entry set to true
narrows the installation to the ones named\.

This resolves the same way for every client except one that sets its
own ` providers.<id>.skills `, which fully replaces this resolution for
that client only\. Resolution happens through ` gentle-nix skills ` as
post-processing of the tree: setting an entry to ` true ` narrows the
document’s ` skills ` to those named (unioned with every assignment);
` false ` entries alone, or none at all, leave ` skills ` out of the
document entirely, so a client without its own assignment keeps
Gentle AI’s default set minus any ` false ` entries\.



*Type:*
attribute set of (submodule)



*Default:*

```nix
{ }
```



*Example:*

```nix
{ go-testing.enable = false; }
```



## programs\.gentle-ai\.skills\.\<name>\.enable



Whether to enable the ‹name› skill\.



*Type:*
boolean



*Default:*

```nix
false
```



*Example:*

```nix
true
```



## programs\.gentle-ai\.telemetry\.enable



Whether Gentle AI and its Pi harness may send telemetry\. Setting it
false exports ` GENTLE_AI_TELEMETRY=0 ` for the session, which is
Gentle AI’s own switch and stops both the runtime usage events and the
install/heartbeat trigger Pi would otherwise spawn\.

Deliberately not ` DO_NOT_TRACK `: that is a standard variable every other
program reads, so exporting it from here would be a much wider decision
than the one this option names\. Export it yourself if that is what you
want\. ` CI=true ` suppresses the same things, which is why an automated
run is never counted as usage\.



*Type:*
boolean



*Default:*

```nix
true
```


