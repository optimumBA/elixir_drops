# Add Quint lifecycle model to the spec check

Slug: elixirdrops-add-quint-spec
Model: not applicable — the change adds specification files and a check script and leaves application state and behaviour unchanged
Acceptance:
- .kogen/intents/elixirdrops-add-quint-spec/acceptance.feature
- features/steps/elixirdrops-add-quint-spec__steps.js

`optimumBA/elixirdrops` gets a minimal state model under `spec/quint/`, readable scenarios under `spec/features/` and the script `spec/check.sh` that verifies them, so every build verifies the living spec. The model covers the user/subscription and drop lifecycle. Application code, tests, the existing `quint/` models, `scripts/check_quint.py` and `.kogen/project.yaml` do not change. `spec/README.md` and `spec/verification.md` say where the new model, scenarios and check live.

## Decisions
- Add one Quint module under spec/quint/ covering the account session (login, logout), the newsletter subscription (none, pending, active, unsubscribed; subscribe, confirm, unsubscribe, the 7 day confirmation expiry and the 1 hour resend wait) and the Drop (publish by a signed-in user, edit by its author only, screenshot skipped, pending, completed or failed, with a failed screenshot able to complete on retry), using those status names as string values (decision: D1, round 1) (constraint: Name the combined invariant val inv, written as a conjunction of named properties) (constraint: Give the module deterministic run scenarios whose names end in Test) (evidence: lib/elixir_drops/newsletter.ex; lib/elixir_drops/drops/screenshot.ex; lib/elixir_drops/workers/screenshot_generator_worker.ex; spec/domain.md; scripts/check_quint.py) (assumption: user/subscription means user accounts with their sessions plus the newsletter subscription) (source: request)
- Leave Drop deletion and the per-IP subscription limit out of the minimal model; Drop deletion has a context function but no caller in the web application (decision: D2, round 1) (evidence: lib/elixir_drops/drops.ex; lib/elixir_drops/newsletter.ex; spec/domain.md) (assumption: the minimal model does not need Drop deletion or the per-IP limit) (source: request)
- spec/check.sh is a POSIX sh script that uses the pinned quint/node_modules/.bin/quint and, for every model under spec/quint/, runs typecheck, test and a seeded run with --invariant=inv on the Rust backend, stopping with a nonzero status on the first failure; it also fails when a file under spec/features/ has no Feature or Scenario line or when the pinned tool is missing (decision: D3, round 1) (constraint: The script depends only on files under spec/ and the pinned Quint tool and does not run scripts/check_quint.py) (evidence: scripts/check_quint.py; quint/package.json; spec/verification.md) (source: request)
- Wire the check so every build verifies the living spec by adding sh spec/check.sh to the Makefile spec target after python3 scripts/check_quint.py, which the configured spec check already runs through make spec (decision: D4, round 1) (constraint: Keep the python3 scripts/check_quint.py line and leave .kogen/project.yaml unchanged) (evidence: Makefile; .kogen/project.yaml) (source: request)
- Keep the existing quint/ models where they are and add spec/quint/ beside them without copying or moving them (decision: D5, round 1) (evidence: quint/README.md; spec/README.md) (assumption: the request wants a small addition under spec/, not a move of the whole-app suite) (source: request)
- spec/features/ holds one short Gherkin feature describing the modelled lifecycle as examples; its scenarios are not executed against the application (decision: D6, round 1) (evidence: spec/README.md) (assumption: readable scenarios are enough for spec/features/, without step bindings) (source: request)

## Source comparison
- Missing `spec/quint/`: added with the lifecycle model (D1); the scenarios check its states and that a broken invariant fails.
- Missing `spec/check.sh`: added (D3); the scenarios run it.
- Missing `spec/features/`: added with one feature file (D6); the first scenario checks it.
- "every build verifies the living spec": D4; the last scenario runs `make spec`.
- The request's premise does not mention the existing root `quint/` suite; it stays unchanged (D5). Nothing is omitted or superseded.

## Tests
- The spec check passes on the checkout and spec/features/ holds scenarios: acceptance scenario running the check script (scenario)
- The state model names the subscription and screenshot states: acceptance scenario reading the models (scenario)
- A violated invariant fails the spec check: acceptance scenario breaking the invariant in a disposable copy (scenario)
- The spec make target runs the spec check: acceptance scenario running make spec in a disposable copy with the root model gate stubbed (scenario)
- The existing whole-app models still pass: configured spec check (existing)

## Feasibility
- none
