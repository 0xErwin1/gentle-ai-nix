// Package pirouting owns the files the pinned Gentle AI fork used to
// render for Pi from the document's providers.pi block --
// .pi/gentle-ai/profiles.json, .pi/gentle-ai/models.json, and the
// orchestrator defaults merged into .pi/agent/settings.json -- plus
// .pi/gentle-ai/profile-fallbacks.json, gentle-pi's per-profile model
// fallback chains -- now that
// gentle-nix stops emitting providers.pi.{models,profiles,activeProfile,
// modelFamily,modelPreset} in the document at all. Pi's own routing and
// gentle-pi's own profile store are not Gentle AI features: they are
// gentle-pi's, and gentle-nix reaches them directly instead of asking the
// document to carry fields only this flake needs.
//
// This package reproduces exactly what the fork's own
// internal/model.PiModelsFromCodexPreset, internal/config.applyPiActiveProfile
// and internal/cli/config_stager.go's stagePiModelRouting/stagePiAgentProfiles/
// stagePiActiveProfileDefaults wrote, so the bytes on disk do not change the
// day this flake takes over writing them.
package pirouting

import (
	"encoding/json"
	"fmt"
	"os"
	"path/filepath"
	"regexp"
	"sort"
	"strings"

	"github.com/0xErwin1/gentle-ai-nix/internal/settings"
)

// ValidationError marks a problem with the declared spec itself -- a bad
// profile name, an incomplete assignment, an unknown preset -- as opposed to
// an I/O failure while writing the result. gentle-nix pi routing uses this
// distinction to exit 2 for the former and 1 for the latter, the same split
// gentle-nix settings already makes for an unknown provider.
type ValidationError struct{ msg string }

func (e ValidationError) Error() string { return e.msg }

func validationErrorf(format string, args ...any) error {
	return ValidationError{msg: fmt.Sprintf(format, args...)}
}

// ModelAssignment is one phase's or orchestrator's model, in the same shape
// modelAssignmentType in modules/home-manager.nix renders it: a provider and
// a model are both required, effort is optional. This mirrors the pinned
// fork's own config.ModelAssignment, plus gentle-pi's own service tier.
type ModelAssignment struct {
	Provider string `json:"provider"`
	Model    string `json:"model"`
	Effort   string `json:"effort,omitempty"`
	Tier     string `json:"tier,omitempty"`
}

// AgentRouting is one Pi agent's routing: a model, a reasoning level, or
// both. Either half stands alone, mirroring the fork's own
// model.PiAgentRouting -- a model with no level takes the level Pi is
// running at, and a level with no model applies to whatever model the
// session is on. Tier is gentle-pi's own service tier ("standard" or
// "fast"); gentle-pi applies it only to the OpenAI models that offer a fast
// tier and ignores it everywhere else.
type AgentRouting struct {
	Model    string `json:"model,omitempty"`
	Thinking string `json:"thinking,omitempty"`
	Tier     string `json:"tier,omitempty"`
}

// Profile is one named gentle-pi profile: an orchestrator entry and a set of
// per-phase entries, the same shape modules/home-manager.nix's own `profile`
// function renders it in (see providerBlock's whenSet "phaseAssignments").
//
// Fallbacks are the profile's ordered model fallback chains, keyed by agent
// name or by "*" for every agent without a chain of its own. gentle-pi keeps
// them in their own file, profile-fallbacks.json, so profiles.json keeps the
// shape older gentle-pi versions read.
type Profile struct {
	Orchestrator     *ModelAssignment             `json:"orchestrator,omitempty"`
	PhaseAssignments map[string]ModelAssignment   `json:"phaseAssignments,omitempty"`
	Fallbacks        map[string][]ModelAssignment `json:"fallbacks,omitempty"`

	// Workflow is the orchestrator workflow mode this profile declares.
	// gentle-pi treats "organic" as the absence of an entry, so only a
	// "full-delegation" mode is written and a profile that never opted in
	// serializes exactly as it did before this field existed.
	Workflow string `json:"workflow,omitempty"`

	// ControlledEngineering turns on gentle-pi's Controlled Engineering
	// authoring rules for this profile. gentle-pi reads only an exact `true`
	// and never writes the key while it is off, so false writes nothing.
	ControlledEngineering bool `json:"controlledEngineering,omitempty"`
}

// profileWorkflow is gentle-pi's ProfileWorkflow entry (lib/agent-profiles.ts):
// an object, never a bare string, which gentle-pi drops as malformed.
type profileWorkflow struct {
	OrchestratorMode      string `json:"orchestratorMode"`
	ControlledEngineering bool   `json:"controlledEngineering,omitempty"`
}

// defaultOrchestratorMode is gentle-pi's DEFAULT_ORCHESTRATOR_MODE, written
// when a profile declares Controlled Engineering without a mode.
const defaultOrchestratorMode = "organic"

// Spec is gentle-nix pi routing's own input contract: what the Nix module
// writes from providers.pi.{models,profiles,activeProfile,modelFamily,
// modelPreset}, plus the presets document that provider's model table comes
// from when a family and a preset are both named.
type Spec struct {
	Models        map[string]AgentRouting `json:"models,omitempty"`
	Profiles      map[string]Profile      `json:"profiles,omitempty"`
	ActiveProfile string                  `json:"activeProfile,omitempty"`
	ModelFamily   string                  `json:"modelFamily,omitempty"`
	ModelPreset   string                  `json:"modelPreset,omitempty"`

	// Presets is either the gentle-ai.model-presets/v1 document itself (a
	// JSON object) or a JSON string naming the path to a file holding it.
	// Only read when ModelFamily and ModelPreset are both set.
	Presets json.RawMessage `json:"presets,omitempty"`
}

// validThinkingLevels mirrors the fork's own model.PiThinkingLevel.Valid.
var validThinkingLevels = map[string]bool{
	"off": true, "minimal": true, "low": true, "medium": true,
	"high": true, "xhigh": true, "max": true,
}

// ValidThinking reports whether level is empty or one of gentle-pi's own
// reasoning levels.
func ValidThinking(level string) bool {
	return level == "" || validThinkingLevels[level]
}

// ValidTier reports whether tier is empty or one of gentle-pi's own service
// tiers, mirroring its isServiceTier. gentle-pi drops an unknown tier
// silently, so naming one here is a mistake worth failing on instead.
func ValidTier(tier string) bool {
	return tier == "" || tier == "standard" || tier == "fast"
}

// safeModelID mirrors gentle-pi's own SAFE_MODEL_ID_PATTERN.
var safeModelID = regexp.MustCompile(`^[A-Za-z0-9._~:@/+%-]+$`)

// safeAgentName mirrors gentle-pi's own SAFE_AGENT_NAME_PATTERN.
var safeAgentName = regexp.MustCompile(`^[A-Za-z0-9._:@/+%-]+$`)

// defaultChainKey is the fallback chain key gentle-pi applies to every agent
// of a profile that has no chain of its own.
const defaultChainKey = "*"

// maxChainLength mirrors gentle-pi's own MAX_CHAIN_LENGTH.
const maxChainLength = 8

// safeProfileName mirrors the fork's own safePiProfileName: the pattern
// gentle-pi validates a profile name against.
var safeProfileName = regexp.MustCompile(`^[A-Za-z0-9][A-Za-z0-9._-]{0,63}$`)

var reservedProfileNames = map[string]bool{
	"__proto__": true, "constructor": true, "prototype": true,
}

// reservedPhaseKey is the phase key gentle-pi reserves for the profile's
// orchestrator entry; a phase assignment cannot reuse it.
const reservedPhaseKey = "orchestrator"

// supportedModelFamilies are the providers whose model table this package
// knows how to fill Pi's routing from. Pi has no catalogue of its own, so
// naming a family it cannot borrow from is a document mistake worth failing
// on rather than silently filling nothing.
var supportedModelFamilies = map[string]bool{"codex": true}

// Validate reports the first problem found in spec, in the same spirit as
// the fork's own validateProviderModelFamily/validateProviderModelPreset/
// validatePiProfileNames/validatePiProfileValues/validatePiRoutingValues:
// one clear message per mistake, rather than a partial apply.
func Validate(spec Spec) error {
	for agent, routing := range spec.Models {
		if !ValidThinking(routing.Thinking) {
			return validationErrorf("models.%s.thinking: unsupported reasoning level %q", agent, routing.Thinking)
		}
		if !ValidTier(routing.Tier) {
			return validationErrorf("models.%s.tier: unsupported tier %q; use standard or fast", agent, routing.Tier)
		}
	}

	for name, profile := range spec.Profiles {
		if reservedProfileNames[name] || !safeProfileName.MatchString(name) {
			return validationErrorf("profiles.%s: invalid profile name; use letters or digits, then letters, digits, '.', '_' or '-', at most 64 characters, and not a reserved name", name)
		}

		if profile.Orchestrator != nil {
			if err := validateAssignment("profiles."+name+".orchestrator", *profile.Orchestrator); err != nil {
				return err
			}
		}

		if _, reserved := profile.PhaseAssignments[reservedPhaseKey]; reserved {
			return validationErrorf("profiles.%s.phaseAssignments.%s: phase %q is reserved for the profile's orchestrator entry", name, reservedPhaseKey, reservedPhaseKey)
		}

		for phase, assignment := range profile.PhaseAssignments {
			if err := validateAssignment(fmt.Sprintf("profiles.%s.phaseAssignments.%s", name, phase), assignment); err != nil {
				return err
			}
		}

		chainOwners := make(map[string]string, len(profile.Fallbacks))
		for _, agent := range sortedKeys(profile.Fallbacks) {
			if err := validateChain(fmt.Sprintf("profiles.%s.fallbacks.%s", name, agent), agent, profile.Fallbacks[agent]); err != nil {
				return err
			}
			piAgent := fallbackAgent(agent)
			if other, taken := chainOwners[piAgent]; taken {
				return validationErrorf("profiles.%s.fallbacks: %q and %q name the same gentle-pi agent %q; keep one", name, other, agent, piAgent)
			}
			chainOwners[piAgent] = agent
		}
	}

	if spec.ActiveProfile != "" {
		if _, ok := spec.Profiles[spec.ActiveProfile]; !ok {
			return validationErrorf("activeProfile %q does not name a declared profile", spec.ActiveProfile)
		}
	}

	if spec.ModelPreset != "" && spec.ModelFamily == "" {
		return validationErrorf("modelPreset %q was set without modelFamily; naming the family is what tells Pi's routing which provider table to borrow", spec.ModelPreset)
	}

	if spec.ModelFamily != "" && !supportedModelFamilies[spec.ModelFamily] {
		return validationErrorf("modelFamily %q is not a provider gentle-nix can fill Pi's routing from", spec.ModelFamily)
	}

	return nil
}

func validateAssignment(path string, assignment ModelAssignment) error {
	if assignment.Provider == "" || assignment.Model == "" {
		return validationErrorf("%s: a model assignment requires both provider and model", path)
	}
	if !ValidThinking(assignment.Effort) {
		return validationErrorf("%s.effort: unsupported reasoning level %q", path, assignment.Effort)
	}
	if !ValidTier(assignment.Tier) {
		return validationErrorf("%s.tier: unsupported tier %q; use standard or fast", path, assignment.Tier)
	}
	return nil
}

// validateChain mirrors gentle-pi's own normalizeFallbacksFile rules. One
// broken chain makes gentle-pi discard the whole profile-fallbacks.json, so
// each rule it enforces is checked here first.
func validateChain(path, agent string, chain []ModelAssignment) error {
	if agent != defaultChainKey && !safeAgentName.MatchString(agent) {
		return validationErrorf("%s: invalid agent name; use an agent name or %q for every agent without a chain of its own", path, defaultChainKey)
	}
	if len(chain) > maxChainLength {
		return validationErrorf("%s: a fallback chain holds at most %d steps, got %d", path, maxChainLength, len(chain))
	}

	seen := make(map[string]bool, len(chain))
	for index, step := range chain {
		stepPath := fmt.Sprintf("%s[%d]", path, index)
		if step.Tier != "" {
			return validationErrorf("%s.tier: a fallback step takes no tier; gentle-pi keeps only model and thinking", stepPath)
		}
		if err := validateAssignment(stepPath, step); err != nil {
			return err
		}
		model := step.Provider + "/" + step.Model
		if !safeModelID.MatchString(model) {
			return validationErrorf("%s: %q is not a model id gentle-pi accepts", stepPath, model)
		}
		if seen[model] {
			return validationErrorf("%s: model %q appears more than once in the chain", stepPath, model)
		}
		seen[model] = true
	}
	return nil
}

// routingFromAssignment mirrors the fork's own piRoutingFromAssignment /
// piProfileEntryFromAssignment: a phase's provider-qualified model becomes
// "<provider>/<model>", and its effort becomes the reasoning level.
func routingFromAssignment(assignment ModelAssignment) AgentRouting {
	routing := AgentRouting{Thinking: assignment.Effort, Tier: assignment.Tier}
	if assignment.Provider != "" || assignment.Model != "" {
		routing.Model = assignment.Provider + "/" + assignment.Model
	}
	return routing
}

// Result is what Build resolves from a validated Spec: the bytes for
// profiles.json (nil when there is nothing to write), the routing table for
// models.json (nil when empty), the bytes for profile-fallbacks.json (nil
// when no profile declares a chain), and the orchestrator defaults to merge
// into Pi's own settings.json (nil when the active profile assigns none).
type Result struct {
	ProfilesDocument  []byte
	ModelRouting      map[string]AgentRouting
	FallbacksDocument []byte
	SettingsDefaults  map[string]string
}

// piAgentForPhase renames the phases whose gentle-pi agent name differs from
// Gentle AI's own phase id. Mirrors the fork's own piAgentForPhase.
var piAgentForPhase = map[string]string{
	"sdd-propose": "sdd-proposal",
}

// familyProviderPrefix maps a model family to the provider prefix Pi
// resolves a bare model id through, e.g. "openai-codex/<model>" for codex.
// One small table, extended only as gentle-nix learns to fill Pi's routing
// from another provider's preset table.
var familyProviderPrefix = map[string]string{
	"codex": "openai-codex/",
}

// Build resolves spec into the files gentle-nix pi routing writes.
// loadPresets is called only when spec.ModelFamily and spec.ModelPreset are
// both set, and receives spec.Presets verbatim (an embedded document or a
// path string) so callers can keep the file-reading concern outside this
// pure function.
func Build(spec Spec, presets *PresetsDocument) (Result, error) {
	if err := Validate(spec); err != nil {
		return Result{}, err
	}

	routing := map[string]AgentRouting{}

	// Lowest precedence: the family preset fills only the agents the fork's
	// own PiModelsFromCodexPreset would have filled.
	if spec.ModelFamily != "" && spec.ModelPreset != "" {
		if presets == nil {
			return Result{}, validationErrorf("modelFamily %q and modelPreset %q were declared but no presets document was given", spec.ModelFamily, spec.ModelPreset)
		}
		fill, err := familyPresetFill(spec.ModelFamily, spec.ModelPreset, *presets)
		if err != nil {
			return Result{}, err
		}
		for agent, entry := range fill {
			routing[agent] = entry
		}
	}

	// Middle precedence: the active profile's expansion, orchestrator
	// included under its reserved key.
	var settingsDefaults map[string]string
	if spec.ActiveProfile != "" {
		profile := spec.Profiles[spec.ActiveProfile]
		if profile.Orchestrator != nil {
			routing[reservedPhaseKey] = routingFromAssignment(*profile.Orchestrator)
			settingsDefaults = orchestratorDefaults(*profile.Orchestrator)
		}
		for phase, assignment := range profile.PhaseAssignments {
			routing[phase] = routingFromAssignment(assignment)
		}
	}

	// Highest precedence: an explicit model assignment always wins.
	for agent, entry := range spec.Models {
		routing[agent] = entry
	}

	var profilesDocument []byte
	if len(spec.Profiles) > 0 {
		encoded, err := marshalProfilesDocument(spec)
		if err != nil {
			return Result{}, err
		}
		profilesDocument = encoded
	}

	var modelRouting map[string]AgentRouting
	if len(routing) > 0 {
		modelRouting = routing
	}

	fallbacksDocument, err := marshalFallbacksDocument(spec)
	if err != nil {
		return Result{}, err
	}

	return Result{
		ProfilesDocument:  profilesDocument,
		ModelRouting:      modelRouting,
		FallbacksDocument: fallbacksDocument,
		SettingsDefaults:  settingsDefaults,
	}, nil
}

func orchestratorDefaults(assignment ModelAssignment) map[string]string {
	overlay := map[string]string{}
	if assignment.Provider != "" {
		overlay["defaultProvider"] = assignment.Provider
	}
	if assignment.Model != "" {
		overlay["defaultModel"] = assignment.Model
	}
	if assignment.Effort != "" {
		overlay["defaultThinkingLevel"] = assignment.Effort
	}
	if len(overlay) == 0 {
		return nil
	}
	return overlay
}

// profileEntry is one phase's routing inside the staged profile document,
// mirroring the fork's own piModelEntry.
type profileEntry struct {
	Model    string `json:"model,omitempty"`
	Thinking string `json:"thinking,omitempty"`
	Tier     string `json:"tier,omitempty"`
}

func entryFromRouting(routing AgentRouting) profileEntry {
	return profileEntry{Model: routing.Model, Thinking: routing.Thinking, Tier: routing.Tier}
}

// profilesDocument mirrors the fork's own piAgentProfilesDocument: the file
// gentle-pi's own "apply" reads profiles from.
type profilesDocument struct {
	Kind     string                    `json:"kind"`
	Version  int                       `json:"version"`
	Active   string                    `json:"active,omitempty"`
	Profiles map[string]map[string]any `json:"profiles"`

	// Workflow carries each profile's workflow entry (orchestrator mode and
	// Controlled Engineering), keyed by profile name, beside the profiles
	// rather than inside them: gentle-pi reads a profile's own keys as agent
	// names, and a profile on every default needs no entry.
	Workflow map[string]profileWorkflow `json:"workflow,omitempty"`
}

const profilesKind = "gentle-pi.agent_model_profiles"

func marshalProfilesDocument(spec Spec) ([]byte, error) {
	document := profilesDocument{
		Kind:     profilesKind,
		Version:  1,
		Active:   spec.ActiveProfile,
		Profiles: make(map[string]map[string]any, len(spec.Profiles)),
	}

	for name, profile := range spec.Profiles {
		entries := make(map[string]any, len(profile.PhaseAssignments)+2)
		if profile.Orchestrator != nil {
			entries[reservedPhaseKey] = entryFromRouting(routingFromAssignment(*profile.Orchestrator))
		}
		for phase, assignment := range profile.PhaseAssignments {
			entries[phase] = entryFromRouting(routingFromAssignment(assignment))
		}
		document.Profiles[name] = entries
	}

	for name, profile := range spec.Profiles {
		if profile.Workflow == "" && !profile.ControlledEngineering {
			continue
		}
		mode := profile.Workflow
		if mode == "" {
			mode = defaultOrchestratorMode
		}
		if document.Workflow == nil {
			document.Workflow = make(map[string]profileWorkflow, 1)
		}
		document.Workflow[name] = profileWorkflow{
			OrchestratorMode:      mode,
			ControlledEngineering: profile.ControlledEngineering,
		}
	}

	encoded, err := json.MarshalIndent(document, "", "  ")
	if err != nil {
		return nil, fmt.Errorf("marshal Pi agent profiles: %w", err)
	}
	return append(encoded, '\n'), nil
}

// fallbackStep is one step of a fallback chain, mirroring gentle-pi's own
// FallbackStep: exactly a model and an optional thinking level.
type fallbackStep struct {
	Model    string `json:"model"`
	Thinking string `json:"thinking,omitempty"`
}

// fallbacksDocument mirrors gentle-pi's own FallbacksFile.
type fallbacksDocument struct {
	Kind     string                               `json:"kind"`
	Version  int                                  `json:"version"`
	Profiles map[string]map[string][]fallbackStep `json:"profiles"`
}

const fallbacksKind = "gentle-pi.profile_model_fallbacks"

// fallbackAgent renames a phase key to the gentle-pi agent it names, the same
// way familyPresetFill does, so a chain keyed by sdd-propose still applies.
func fallbackAgent(key string) string {
	if renamed, ok := piAgentForPhase[key]; ok {
		return renamed
	}
	return key
}

// marshalFallbacksDocument returns nil when no profile declares a non-empty
// chain: gentle-pi drops empty chains and emptied profiles itself, so
// writing them would only produce a file it reads as empty.
func marshalFallbacksDocument(spec Spec) ([]byte, error) {
	profiles := map[string]map[string][]fallbackStep{}
	for name, profile := range spec.Profiles {
		chains := map[string][]fallbackStep{}
		for agent, chain := range profile.Fallbacks {
			if len(chain) == 0 {
				continue
			}
			steps := make([]fallbackStep, 0, len(chain))
			for _, step := range chain {
				steps = append(steps, fallbackStep{Model: step.Provider + "/" + step.Model, Thinking: step.Effort})
			}
			chains[fallbackAgent(agent)] = steps
		}
		if len(chains) > 0 {
			profiles[name] = chains
		}
	}
	if len(profiles) == 0 {
		return nil, nil
	}

	encoded, err := json.MarshalIndent(fallbacksDocument{Kind: fallbacksKind, Version: 1, Profiles: profiles}, "", "  ")
	if err != nil {
		return nil, fmt.Errorf("marshal Pi profile fallbacks: %w", err)
	}
	return append(encoded, '\n'), nil
}

// PresetsDocument is the gentle-ai.model-presets/v1 document `gentle-ai
// config presets --provider <family> --json` prints.
type PresetsDocument struct {
	Schema    string                          `json:"schema"`
	Providers map[string]presetsProviderEntry `json:"providers"`
}

type presetsProviderEntry struct {
	Presets map[string]map[string]presetPhaseEntry `json:"presets"`
}

type presetPhaseEntry struct {
	Model  string `json:"model"`
	Effort string `json:"effort"`
}

// DecodePresets accepts either an embedded gentle-ai.model-presets/v1
// document or a JSON string naming the path to one, exactly as the "presets"
// field of Spec may carry it.
func DecodePresets(raw json.RawMessage) (*PresetsDocument, error) {
	if len(raw) == 0 {
		return nil, nil
	}

	var path string
	if err := json.Unmarshal(raw, &path); err == nil {
		content, err := os.ReadFile(path)
		if err != nil {
			return nil, fmt.Errorf("read presets document %q: %w", path, err)
		}
		raw = content
	}

	var document PresetsDocument
	if err := json.Unmarshal(raw, &document); err != nil {
		return nil, fmt.Errorf("decode presets document: %w", err)
	}
	return &document, nil
}

// familyPresetFill mirrors the fork's own PiModelsFromCodexPreset, sourced
// from the flat gentle-ai.model-presets/v1 document instead of the fork's own
// tier-group tables: every phase the preset names becomes a Pi agent entry,
// except "default" (Codex's main session, which Pi has no agent for) and
// renamed through piAgentForPhase the same way the fork does.
func familyPresetFill(family, preset string, document PresetsDocument) (map[string]AgentRouting, error) {
	prefix, ok := familyProviderPrefix[family]
	if !ok {
		return nil, validationErrorf("modelFamily %q is not a provider gentle-nix can fill Pi's routing from", family)
	}

	provider, ok := document.Providers[family]
	if !ok {
		return nil, validationErrorf("presets document has no %q provider", family)
	}
	phases, ok := provider.Presets[preset]
	if !ok {
		return nil, validationErrorf("unsupported %s model preset %q", family, preset)
	}

	routing := make(map[string]AgentRouting, len(phases))
	for phase, entry := range phases {
		if phase == "default" || phase == reservedPhaseKey {
			// Codex routes its main session under "default" and names its
			// orchestrator alongside the phases; Pi has no agent by either
			// name -- its orchestrator is the profile's own entry, not a
			// routed agent -- and inventing one would write an entry
			// gentle-pi discards.
			continue
		}

		agent := phase
		if renamed, ok := piAgentForPhase[phase]; ok {
			agent = renamed
		}

		thinking := entry.Effort
		if !ValidThinking(thinking) {
			thinking = ""
		}

		model := entry.Model
		if model != "" && !strings.Contains(model, "/") {
			model = prefix + model
		}

		routing[agent] = AgentRouting{Model: model, Thinking: thinking}
	}
	return routing, nil
}

// WriteTree writes Build(spec)'s result into tree: profiles.json,
// models.json and profile-fallbacks.json under .pi/gentle-ai, and the orchestrator defaults merged into
// .pi/agent/settings.json. It runs before gentle-nix settings so a value
// declared through providers.pi.settings keeps winning over a routing
// default at the same key, the same way an operator's own setting always
// wins over what a profile or preset would have written.
func WriteTree(tree string, spec Spec, presets *PresetsDocument) error {
	result, err := Build(spec, presets)
	if err != nil {
		return err
	}

	gentleAIDir := filepath.Join(tree, ".pi", "gentle-ai")

	if result.ProfilesDocument != nil {
		if err := os.MkdirAll(gentleAIDir, 0o755); err != nil {
			return fmt.Errorf("create Pi gentle-ai directory: %w", err)
		}
		if err := os.WriteFile(filepath.Join(gentleAIDir, "profiles.json"), result.ProfilesDocument, 0o644); err != nil {
			return fmt.Errorf("write Pi agent profiles: %w", err)
		}
	}

	if result.ModelRouting != nil {
		encoded, err := json.MarshalIndent(result.ModelRouting, "", "  ")
		if err != nil {
			return fmt.Errorf("marshal Pi model routing: %w", err)
		}
		if err := os.MkdirAll(gentleAIDir, 0o755); err != nil {
			return fmt.Errorf("create Pi gentle-ai directory: %w", err)
		}
		if err := os.WriteFile(filepath.Join(gentleAIDir, "models.json"), append(encoded, '\n'), 0o644); err != nil {
			return fmt.Errorf("write Pi model routing: %w", err)
		}
	}

	if result.FallbacksDocument != nil {
		if err := os.MkdirAll(gentleAIDir, 0o755); err != nil {
			return fmt.Errorf("create Pi gentle-ai directory: %w", err)
		}
		if err := os.WriteFile(filepath.Join(gentleAIDir, "profile-fallbacks.json"), result.FallbacksDocument, 0o644); err != nil {
			return fmt.Errorf("write Pi profile fallbacks: %w", err)
		}
	}

	if len(result.SettingsDefaults) > 0 {
		block, err := json.Marshal(result.SettingsDefaults)
		if err != nil {
			return fmt.Errorf("marshal Pi active profile defaults: %w", err)
		}
		settingsPath := filepath.Join(tree, ".pi", "agent", "settings.json")
		if err := settings.MergeInto(settingsPath, block); err != nil {
			return err
		}
	}

	return nil
}

// sortedKeys is a small helper kept for callers (and tests) that need
// deterministic iteration over a routing or profile map.
func sortedKeys[V any](m map[string]V) []string {
	keys := make([]string, 0, len(m))
	for key := range m {
		keys = append(keys, key)
	}
	sort.Strings(keys)
	return keys
}
