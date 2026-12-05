# Restore the ElixirDrops coverage minimum with

Slug: ed-restore-ci-coverage-minimum
Model: not applicable — this adds tests to raise a measured coverage number and has no application state

<!-- prettier-ignore-start -->

Acceptance:
- .kogen/intents/ed-restore-ci-coverage-minimum/acceptance.feature
- features/steps/ed-restore-ci-coverage-minimum__coverage.js

<!-- prettier-ignore-end -->

The last stage of the project gate, `mix test --cover --warnings-as-errors` (run by `mix ci` and so `make ci`), is red on main: with the `:feature` tests excluded by `test/test_helper.exs` it reports 734 tests, 0 failures, 210 excluded and 90.4% total coverage, against the 93.3% minimum in `coveralls.json`. Two Builds of item ef671cc1 (5a310f53, 2cb92fa1) were blocked in Review on this, on the base lock as well as the candidate.

The outcome is that `mix test --cover` in the test environment, with the `:feature` tests still excluded, ends with total coverage at or above 93.3% and exit status 0. Build adds ExUnit tests for the modules that lack coverage, read from the per-file report of a coverage run, so that the number is reached by testing real behavior. The work is tests only: new or extended files under `test/`. Production code under `lib/`, `coveralls.json` (its minimum and its skip list), `test/test_helper.exs` and the existing tests are not changed; no coverage is bought by lowering the minimum, extending the skip list, excluding more tags or deleting tests. Tests use the PostgreSQL database from `config/test.exs`, like the existing suite.

The acceptance scenario "Coverage meets the minimum" runs the suite once with coverage and reads the `[TOTAL]` line that ExCoveralls prints, together with the ExUnit summary line and exit status. It also compares the working tree with main: the run must still report 0 failures, at least the 734 existing tests, exactly 210 excluded and no skipped tests, and the only changed paths must be under `test/` (besides Intent and acceptance files); `coveralls.json` and `test/test_helper.exs` must be unchanged, no existing test file may be deleted and every `test` or `describe` declaration of an extended existing file must remain.

## Decisions

- Reuse the existing minimum of 93.3% in `coveralls.json` as the target and leave the skip list and minimum untouched. (decision: D1, round 1) (constraint: coveralls.json and test/test_helper.exs stay byte-identical to main) (evidence: coveralls.json; test/test_helper.exs; mix.exs) (source: request)
- The change is tests only: new test files or additions to existing test files under `test/`, with no edit to `lib/`. (decision: D2, round 1) (constraint: every changed path outside .kogen/ and features/ is under test/; no existing test file is deleted and no existing test or describe declaration is removed or renamed; the 734 existing tests keep passing with 210 excluded and none skipped) (evidence: test/test_helper.exs; mix.exs) (source: request)
- Acceptance measures coverage by running `mix test --cover` once in the test environment (`MIX_ENV=test`) through `mise exec --`, as the project's setup commands do, without `--warnings-as-errors`, and compares against main when a `main` ref exists, otherwise against `HEAD`. (decision: D3, round 1) (constraint: the run must finish inside the 120 s step limit; the step reads the ExCoveralls `[TOTAL]` line and the ExUnit summary from the combined output) (evidence: mix.exs; .kogen/project.yaml) (assumption: the acceptance environment has the PostgreSQL test database reachable and the suite finishes within the step limit; this shaping could not start PostgreSQL to time a full run) (source: request)
- No per-module coverage thresholds or test names are prescribed; Build picks the modules from the coverage report and writes behavior tests for them. (decision: D4, round 1) (constraint: total coverage only; no assertion of private helpers or call order in the new tests) (evidence: coveralls.json; test/test_helper.exs) (source: request)

## Source comparison

- Build item 1 (add ExUnit tests for modules lacking coverage so `mix test --cover` reaches at least 93.3%) is addressed by the Intent prose and the first two checks of the scenario. Build item 2 (tests only under `test/`) is addressed by D2 and the last check. Acceptance item 1 is addressed by the scenario's run, exit status and `[TOTAL]` checks. The check notes' comparison of `coveralls.json` and the test files against main is addressed by the last check; "any existing test file changed" is read together with "new or extended files" as: existing files may be extended but not deleted, and none of their `test` or `describe` declarations may disappear. Nothing is omitted or superseded.

## Tests

- Total coverage reaches the 93.3% minimum with every test passing and the `:feature` exclusion unchanged: acceptance scenario that runs the suite once with coverage (scenario)
- The minimum is met by tests, not by a relaxed gate: the same scenario's comparison with main of `coveralls.json`, `test/test_helper.exs`, the changed paths and the existing test declarations (scenario)
- The previously uncovered modules gain behavior tests: new or extended ExUnit files under `test/`, chosen from the per-file coverage report (unit)

## Feasibility

- none
