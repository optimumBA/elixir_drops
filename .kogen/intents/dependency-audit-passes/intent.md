# Update hackney and plug to pass the Hex audit

Slug: dependency-audit-passes
Model: not applicable — the change only moves locked dependency versions and one requirement and holds no application state
Acceptance:
- .kogen/intents/dependency-audit-passes/acceptance.feature
- features/steps/dependency-audit-passes__audit.js

`make ci` fails on the unchanged tree because the `mix ci` alias runs `mix hex.audit`, which reports three advisories on hackney 4.12.0 and one on plug 1.20.6. Lock both packages at versions with no advisory so that `mix hex.audit` and `make ci` exit 0 again.

How to do it: in `mix.exs` change the plug requirement from `~> 1.20.3` to `~> 1.21`, keep its override option, and run `mix deps.update hackney plug`. The hackney requirement `~> 4.9` already allows the fixed releases and stays. On 23 December 2026 this moved exactly hackney to 4.15.0, plug to 1.21.0, certifi to 2.20.0, h2 to 0.20.0, quic to 3.4.0, ssl_verify_fun to 1.1.9 and webtransport to 0.5.16, and `mix hex.audit` reported `No retired or security advisory packages found`.

If an advisory published after 23 December 2026 makes the audit fail on another locked package, or on these two again, and a fixed release exists, lock that fixed release too. If such an advisory has no fixed release and is what keeps `mix hex.audit` failing, do not ignore it: every other step of `make ci` must pass when run on its own, and the hand-off names that advisory.

What must stay unchanged:

- `mix hex.audit` stays in the `ci` alias. No advisory is ignored, silenced or listed as an exception.
- What visitors see and can do.
- The `ci` target in `Makefile`, the lint and analysis configuration and `.kogen/project.yaml`.
- The Wallaby driver setting in `config/config.exs`. The screenshot tests need `chromedriver` and Chrome, which the build host provides. Choosing another driver, or skipping or excluding those tests, is not a fix.
- The locked revisions of the git dependencies.
- No test is removed, skipped or weakened.

The earlier Intent patch-db-connection-cve-2026-133555 recorded certifi 2.18.0 and ssl_verify_fun 1.1.8 as versions that must not move. That described the earlier change only, and its files stay as they are.

## Decisions
- Raise the plug requirement in mix.exs from ~> 1.20.3 to ~> 1.21 and leave the hackney requirement ~> 4.9 as it is (decision: D1, round 1) (constraint: no other requirement in mix.exs changes unless a new advisory from D4 needs it) (evidence: mix.exs; mix.lock) (source: request)
- Move other locked packages only where hackney or plug, or a new advisory from D4, require it or where they are dependencies of hackney and plug (decision: D2, round 1) (constraint: the locked revisions of the git dependencies never change) (evidence: mix.lock) (assumption: a scratch run of mix deps.update hackney plug on 23 December 2026 moved only certifi, h2, quic, ssl_verify_fun and webtransport beside the two; Hex data may change before the Build) (source: request)
- mix hex.audit stays in the ci alias and no advisory is ignored, silenced or listed as an exception (decision: D3, round 1) (constraint: no ignore_advisories or ignore_retirements entry in mix.exs and no HEX_IGNORE_ADVISORIES anywhere) (evidence: mix.exs; Makefile) (source: request)
- An advisory published after 23 December 2026 that has a fixed release is fixed by locking that release; one without a fixed release is named in the hand-off, is not ignored, and every other step of make ci passes when run on its own (decision: D4, round 1) (constraint: acceptance looks up the publication date and the latest release on hex.pm only when the audit fails or another package moved) (evidence: mix.exs) (assumption: this branch was exercised only with simulated advisories because none exists today) (source: request)
- Keep the new defaults of plug 1.21.0 for request bodies: the app has no file upload and no JSON endpoint of its own, so Plug.Parsers gets no :length and no :file_length option (decision: D5, round 1) (evidence: lib/elixir_drops_web/endpoint.ex) (source: request)
- Accept that certifi 2.20.0 stops trusting some old root certificates, because the newest hackney requires it (decision: D6, round 1) (evidence: mix.lock) (assumption: hackney serves only the screenshot sessions and the time zone data updater, as the request states) (source: request)
- The Wallaby driver setting in config/config.exs stays, and no test is removed, skipped or weakened (decision: D7, round 1) (constraint: application or test code changes only where a new version breaks it) (evidence: config/config.exs; test/test_helper.exs) (assumption: in a scratch copy with the new lock the test environment compiled with warnings as errors and the worker tests and controller tests passed; the whole suite was not run there) (source: request)
- make ci, compile and spec are proven by the configured checks of the same names, not by an acceptance step, because make ci takes longer than a step may (decision: D8, round 1) (evidence: .kogen/project.yaml; Makefile) (source: request)

## Source comparison
- Acceptance 1, the locked versions: scenario "Only what the audit needs moves in the lock".
- Acceptance 2, the four advisories: scenario "A maintainer audits the locked dependencies".
- Acceptance 3, `mix hex.audit` exits 0: the same scenario. `make ci` exits 0: the configured make-ci check.
- Acceptance 4, a new advisory without a fixed release: the audit step of the same scenario accepts only that case; the rest is D4.
- Acceptance 5: the configured `compile` and `spec` checks.
- Superseded: the versions of certifi and ssl_verify_fun recorded by patch-db-connection-cve-2026-133555, whose files stay as they are.

## Tests
- mix hex.audit passes and names none of the four advisories: scenario "A maintainer audits the locked dependencies" (scenario)
- hackney and plug are locked at fixed versions and unrelated packages stay: scenario "Only what the audit needs moves in the lock" (scenario)
- The application and its tests work with the new versions: the whole test suite in the configured make-ci check, including the screenshot worker tests (existing)
- The project compiles and its behavioral models hold: the configured compile and spec checks (existing)

## Feasibility
- none
