# Pin the ElixirDrops formatter baseline

Slug: elixirdrops-reproducible-formatter-ci-baseline
Model: not applicable — this is dependency pinning and a read-only formatter gate, not application state

<!-- prettier-ignore-start -->

Acceptance:
- .kogen/intents/elixirdrops-reproducible-formatter-ci-baseline/acceptance.feature
- features/steps/elixirdrops-reproducible-formatter-ci-baseline__formatter.js
- features/steps/elixirdrops-reproducible-formatter-ci-baseline__driver/formatter.cjs

<!-- prettier-ignore-end -->

Make the formatter stage of `make ci` reproducible on `main`. On signed base `3c162e83f6e9617cf8939204571516351e9f9228`, the request reports 57 Prettier warnings before the feature and 58 on the held feature candidate; the base has neither a tracked root npm lockfile nor formatter pins. Fix the base only. Leave the held candidate and deployment untouched. Factory can resume the held item only after this fix lands and normal CI passes.

### Toolchain and diff

Use the existing `assets/package.json` and `assets/package-lock.json`. Add the exact development dependencies in Decisions and lock their transitive dependencies without upgrading unrelated npm packages. Replace the floating formatter install in `mix setup` and the asset npm install in `mix assets.setup` with the single lockfile-based asset install in `mix assets.setup`; `mix setup` already calls it. Do not create a root npm project. Point `.prettierrc.js` at the plugin entry resolved from `./assets/node_modules/prettier-plugin-toml`; do not change style options or ignore lists.

Add the Make target `prettier-check` with the root recipe `@node assets/node_modules/prettier/bin/prettier.cjs --check .` and invoke it from `mix ci` as `cmd make prettier-check` in place of the floating `cmd npx prettier -c .` at the same stage. Keep `make ci` and the rest of its stages and outcome unchanged. The `mix prettier` write alias uses `cmd node assets/node_modules/prettier/bin/prettier.cjs --write .` from the repository root instead of `npx`. Neither check nor write may use a global or downloaded fallback. The repository keeps its root `.` check scope and existing ignore rules. The pinned command reports offending paths and fails on formatting violations; a clean check exits zero and reports `All matched files use Prettier code style!`.

Use the pinned tool's root `--list-different .` against the signed base with just the toolchain wiring applied to identify the repairs. Shape reproduced exactly 57 tracked paths, including the drops-container hook, previously tracked acceptance/Intent files and docs. Apply only deterministic formatter output to those baseline violations. For existing Intents and steps, preserve every behavior and assertion; do not borrow their bindings for this Intent. Prettier Markdown escaping changes raw step paths containing `__`; keep machine-read `Acceptance:` path lists literal with a minimal Markdown range marker where necessary, formatting the rest of each file. This is metadata preservation, not an ignore-list change. Keep the diff to toolchain wiring, necessary setup documentation, Intent artifacts and the actual formatter changes. Do not add exclusions or edit the application, feature or deployment behavior. Update the fresh-checkout prerequisites in `README.md` and replace the stale floating formatter instructions in `context/development.md` where they describe this workflow.

### Fresh-checkout proof

After implementing, start from a fresh checkout of the exact formatter-fix source, with no checkout-local `node_modules`, `deps` or `_build`. Use the `.tool-versions` runtimes, a trusted checkout for mise and the normal local test PostgreSQL service. With an isolated local test database partition when sharing the server, run:

```sh
MIX_ARCHIVES="${MIX_HOME:-$HOME/.mix}/archives-otp27" mise exec -- sh -ec 'mix local.hex --force --if-missing; mix local.rebar --force --if-missing; MIX_ENV=test mix deps.get; MIX_ENV=test mix assets.setup; make ci'
```

In Build verification evidence, record the exact command (including any partition or environment setup), checkout revision/tree, tool versions, gate exit code, and terminal stage/summary. Record that the standalone `mise exec -- make prettier-check` from the same installed checkout ran and passed; this does not stand in for the full gate. Shape's fresh experimental checkout passed `make prettier-check`, but the normal sequence above (with `MIX_TEST_PARTITION=_formatter_shape_probe`) exited 2: `mix hex.audit` reported advisories in unchanged Hex dependencies before reaching Prettier. This is an observed independent CI blocker, not a formatter failure or proof of the final candidate. Report the actual final run without bypassing or suppressing audit or any stages, updating unrelated dependencies, or treating a partial run as a pass. If normal CI remains blocked, leave the feature held and report the blocker separately.

### Verifier input custody

The source repository's signed base tracks `assets/js/hooks/drops_container.js` at blob `60c80fd1c0cb8cfb68a0ff0ce127343cadb6e157`. The byte-for-byte copy `signed-base-drops_container.js.txt` beside this Intent is fixture data, not formatter-covered source. It is 418 bytes, SHA-256 `2a1a65ec1d420c14b0e591686986d2e51ea40a0224f20378206905342345fbac`. The synthetic verifier reads that file as bytes and creates the original `.js` path in a temporary workspace. It does not run `git show` or require the original object or path in Git history. The TOML fixture also runs in a temporary workspace. Use the checkout's real Make target, config and local install; require a path-specific formatting warning (Prettier exit 1, reported by Make as exit 2), not a missing target, parser error or missing module. After writing each fixture with the pinned binary, require the same Make target's clean-check result. The full-checkout scenario uses the same target at the actual checkout root after normal asset setup.

## Decisions

- Pin Prettier 3.6.2 and prettier-plugin-toml 2.0.6 in the existing asset npm manifest and lockfile. (decision: D1, round 1) (constraint: Install from the lockfile with npm ci --prefix assets --include=dev --ignore-scripts.) (evidence: assets/package.json; assets/package-lock.json; mix.exs; .prettierrc.js) (source: request)
- Preserve the root formatter scope and style and every stage of the normal CI gate. (decision: D2, round 1) (constraint: Do not change check coverage or add unrelated source edits.) (evidence: Makefile; mix.exs; .prettierrc.js; .prettierignore; .gitignore) (source: request)
- Bind the exact signed-base JavaScript bytes as an Intent fixture rather than looking them up in the verifier's Git history. (decision: D3, round 1) (constraint: Keep rejection before repair, acceptance after formatting, and the complete pinned-format checkout check.) (evidence: assets/js/hooks/drops_container.js) (source: request)

## Source comparison

The request's [formatter-baseline evidence](https://app.kogen.studio/workspaces/optimum/projects/elixirdrops/documents/problem-29-elixirdrops-formatter-baseline-ef671cc1-20261201) and reported 57-to-58 divergence are addressed by **Toolchain and diff**, which pins the existing toolchain, repairs the 57 observed baseline paths without source behavior changes and replaces the floating formatter commands. The held candidate's extra warning is not reproduced or repaired here; that candidate and deployment remain deliberately out of scope, not superseded. **Fresh-checkout proof** addresses the exact normal `make ci` run and result and preserves the resume condition. The verifier clarification is addressed by **Verifier input custody** and both scenarios in `acceptance.feature`: the signed bytes replace `git show` as the input source, not the JavaScript or TOML rejection/acceptance assertions or the complete checkout check. No gate, file coverage or requirement is omitted; the observed audit failure is reported separately and does not authorize weakening CI.

## Tests

- The signed-base JavaScript is rejected before repair and accepted after formatting: repository checker scenario with the signed-base JavaScript example (regression)
- Unformatted TOML is rejected and formatted TOML is accepted: repository checker scenario with the unformatted TOML example (scenario)
- The complete checkout passes with the exact installed formatter and plugin pins: complete checkout scenario through the repository formatter target (integration)
- The normal fresh-checkout gate is run and its exact result recorded: unchanged full `make ci` target in Build verification (existing)

## Feasibility

- Source Git and the base worktree provided identical JavaScript bytes; the captured artifact is 418 bytes and matches the signed blob. The verifier does not depend on Git custody.
- Pinned Prettier 3.6.2 and plugin 2.0.6 installed successfully. The root `--list-different .` exited 1 and identified 57 tracked paths; after applying only formatter output in the scratch fresh checkout, the root check exited 0. The separate normal CI command exited 2 at the unchanged live audit stage as described above.
- The Prettier CLI documentation lookup retrieved https://prettier.io/docs/cli and documented check output and exit 0, 1 and 2. The plugins lookup retrieved https://prettier.io/docs/plugins and documented filepath loading. The Studio evidence link returned a login page; no private evidence was read there, so the request's warning history is treated as supplied evidence, not as a retrieved report.
- evidence: {"id":"fixture-observer","kind":"observer","inputs":[".kogen/intents/elixirdrops-reproducible-formatter-ci-baseline/signed-base-drops_container.js.txt"],"observers":["features/steps/elixirdrops-reproducible-formatter-ci-baseline__driver/formatter.cjs"],"checks":[{"name":"good","command":"node features/steps/elixirdrops-reproducible-formatter-ci-baseline__driver/formatter.cjs good","exit":0,"output":"observer accepted the formatted checkout and both fixture round trips\n"},{"name":"bad","command":"node features/steps/elixirdrops-reproducible-formatter-ci-baseline__driver/formatter.cjs bad","exit":1,"output":"observer rejected a checkout with unformatted TOML\n"}]}
