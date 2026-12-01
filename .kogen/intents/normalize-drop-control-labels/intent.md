# Normalize Drop control labels and repair ownership

Slug: normalize-drop-control-labels
Model: not applicable — this is a copy correction on static labels plus a test repair; there is no interacting state to model.

<!-- prettier-ignore-start -->

Acceptance:
- .kogen/intents/normalize-drop-control-labels/acceptance.feature
- features/steps/normalize-drop-control-labels__run.js
- features/steps/normalize-drop-control-labels__driver/labels_test.exs

<!-- prettier-ignore-end -->

Edit actions on a Drop read `Edit Drop` and the search controls read `Search Drops`, matching the existing `Create Drop` and `Copy Drop link` wording where the product names its unit "Drop". Source changes are limited to `lib/elixir_drops_web/live/drop_components.ex` and directly related existing tests; identifiers, events, routes, persisted content, authorization, punctuation and all unrelated prose stay as they are. No documentation, setting, permission rule or new feature is added.

Required final labels in `drop_components.ex`:

- The three edit actions read `Edit Drop`: the Drop card menu row, the Drop page menu row and the link shown in the completed screenshot popup.
- Every existing search placeholder, screenreader label and aria name reads `Search Drops`: the mobile search trigger aria name, the desktop search screenreader label and placeholder, the mobile overlay placeholder and aria name, and the profile header search screenreader label (previously `Search your drops`) and placeholder.

Existing tests that assert the old strings are updated: `test/elixir_drops_web/live/drop_live_test.exs` (rendered `Edit drop` assertions), `test/elixir_drops_web/features/visitor_browsing_test.exs` (navbar placeholder selector), and the test `only drop owner sees edit button` in `test/elixir_drops_web/features/visitor_authentication_test.exs`. That test must visit the owner's Drop and open its options menu (`#action-row-menu-btn-<drop id>`) before asserting the `Edit Drop` link, then visit as the non-owner, open the same menu and refute `Edit Drop`. Both assertions stay; the old test asserted a bare `Edit` link before the hidden menu was opened.

The existing direct-edit-URL permission tests are kept unchanged as regressions. They already pass on the unchanged tree and must still pass.

## Decisions

- The three edit actions in `drop_components.ex` (Drop card menu, Drop page menu, completed-screenshot popup link) read `Edit Drop`; their ids, hrefs and navigation are unchanged. (evidence: lib/elixir_drops_web/live/drop_components.ex) (source: request)
- Every existing search placeholder, screenreader label and aria name in `drop_components.ex` reads `Search Drops`, including the profile header label that read `Search your drops`; punctuation is unchanged. (evidence: lib/elixir_drops_web/live/drop_components.ex) (source: request)
- The `Edit drop` heading in `form_component.html.heex` and `docs/ui-design-system.md` are left unchanged: they are outside `drop_components.ex`, the request limits source changes to that file and requires no documentation change, and the heading is not an edit-action control. (evidence: lib/elixir_drops_web/live/user_drop_live/form_component.html.heex; docs/ui-design-system.md) (assumption: the form heading stays `Edit drop` because it is not an edit-action control and lies outside the file limit) (source: request)
- Acceptance renders the real components through LiveView tests in a helper ExUnit file (home and Drop page owner menus, the completed-screenshot popup component, guests and non-owners, the navbar, mobile overlay and profile header search for guests and signed-in users), and runs the existing ownership and permission tests by name through `mix test <file>:<line>` with the line found at run time. The permission regressions are expected to pass on the unchanged tree. (evidence: test/elixir_drops_web/live/drop_components_test.exs; test/elixir_drops_web/features/visitor_authentication_test.exs; test/elixir_drops_web/live/user_drop_live_test.exs; test/support/conn_case.ex; mix.exs) (assumption: mix test accepts the helper file outside test/ and each run finishes within the 120 s step limit; no database or browser was available in this session to run it) (source: request)
- The ownership test is checked both by running it (a real Playwright browser, `FEATURE_TESTS=true`) and by requiring that a click precedes the `Edit Drop` assertion and refutation, so that a test that drops the menu-opening step or the non-owner refutation is rejected. (evidence: test/elixir_drops_web/features/visitor_authentication_test.exs; test/elixir_drops_web/features/mobile_experience_test.exs) (source: request)
- No Quint model, probe or collection scenario is added: the request changes static labels and one test and processes no collection. (decision: D6, round 1) (assumption: no probe was run because the change is static copy; no database was available in this session) (source: request)
- The three edit actions in drop_components.ex (Drop card menu, Drop page menu, completed-screenshot popup link) read Edit Drop; ids, hrefs and navigation unchanged. (decision: D1, round 1) (evidence: lib/elixir_drops_web/live/drop_components.ex) (source: request)
- Every existing search placeholder, screenreader label and aria name in drop_components.ex reads Search Drops, including the profile header label that read Search your drops; punctuation unchanged. (decision: D2, round 1) (evidence: lib/elixir_drops_web/live/drop_components.ex) (source: request)
- The Edit drop heading in form_component.html.heex and docs/ui-design-system.md are left unchanged: outside drop_components.ex, no documentation change is required, and the heading is not an edit-action control. (decision: D3, round 1) (evidence: lib/elixir_drops_web/live/user_drop_live/form_component.html.heex; docs/ui-design-system.md) (assumption: the form heading stays Edit drop because it is not an edit-action control and lies outside the file limit) (source: request)
- Acceptance renders the real components through LiveView tests in a helper ExUnit file and runs the existing ownership and permission tests by name through mix test file:line with the line found at run time; permission regressions are expected green on the unchanged tree. (decision: D4, round 1) (evidence: test/elixir_drops_web/live/drop_components_test.exs; test/elixir_drops_web/features/visitor_authentication_test.exs; test/elixir_drops_web/live/user_drop_live_test.exs; test/support/conn_case.ex; mix.exs) (assumption: mix test accepts the helper file outside test/ and each run finishes within the 120 s step limit; no database or browser was available in this session to run it) (source: request)
- The ownership test is checked both by running it in the real browser with FEATURE_TESTS=true and by requiring that a click precedes the Edit Drop assertion and refutation. (decision: D5, round 1) (evidence: test/elixir_drops_web/features/visitor_authentication_test.exs; test/elixir_drops_web/features/mobile_experience_test.exs) (source: request)

## Source comparison

- Edit drop labels (three in `drop_components.ex`): addressed by D1 and scenario 1 (source: request).
- Search drops labels, placeholders and aria names, including every screenreader label: addressed by D2 and scenario 2 (source: request).
- Stale `only drop owner sees edit button` test: addressed by scenario 3 (source: request).
- Direct edit URL authorization and guests gaining no edit action: kept unchanged, scenario 4 (source: request).
- Line numbers named in the request are navigation aids only and are not asserted (source: request).
- Omitted: documentation, the edit form heading, broad copy audit, deployment readback and closeout steps, which belong to the delivery route and not to the executable acceptance (source: request).

## Tests

- Owner edit actions read Edit Drop in every rendered branch: helper ExUnit LiveView tests for the home card, the Drop page menu and the completed-screenshot popup, plus the updated rendered assertions in drop_live_test.exs (scenario)
- Search placeholders, screenreader labels and aria names read Search Drops: helper ExUnit LiveView tests over guest and signed-in home, Bookmarks, profile and Drop pages, plus the updated navbar selector in visitor_browsing_test.exs (scenario)
- The ownership test opens the options menu before asserting Edit Drop for the owner and refuting it for the non-owner: the updated `only drop owner sees edit button` browser test (regression)
- Direct edit URL authorization and no edit action for guests are unchanged: existing permission tests in visitor_authentication_test.exs and user_drop_live_test.exs plus a helper guest and non-owner test (existing)

## Feasibility

- none
