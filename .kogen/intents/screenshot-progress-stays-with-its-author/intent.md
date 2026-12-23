# Keep screenshot progress with its author

Slug: screenshot-progress-stays-with-its-author
Model: not applicable — each message is accepted or ignored by comparing one owner and one saved Drop, with no multi-step state worth modelling
Acceptance:
- .kogen/intents/screenshot-progress-stays-with-its-author/acceptance.feature
- features/steps/screenshot-progress-stays-with-its-author__run.js
- features/steps/screenshot-progress-stays-with-its-author__driver/screenshot_progress_test.exs

The start, progress and completion of a Drop's screenshot are broadcast on the one topic for all Drops. The pages for one's own Drops (`ElixirDropsWeb.UserDropLive.Index`: the list at `/profile`, the new form at `/drops/new`, the edit form at `/drops/:short_id/edit`) react to three of these messages without checking whose Drop it is: the start and the progress when a form is open, and the start when the list is open. So another author's save opens the progress window in an open form, and sends a scrolled list back to its first batch.

After this change these pages react to the start, progress and completion of a screenshot only for Drops of the signed-in user. An open form shows progress only for the Drop last saved from that form, also when the same user saves a Drop, even the same Drop, in a second window. For any other Drop the form shows no progress window and no link to that Drop, and the browser is sent neither `screenshot_generation_started` nor `screenshot_progress_update`. The start is broadcast while the save is still being handled, so the saved Drop must be known to the form's page by the time that message is handled.

The list still reloads when a screenshot of an own Drop starts, and still updates the card when it is completed. The home page is unchanged: it shows new Drops of everybody. The topic, the broadcasts, the screenshot worker and the look of the progress window stay as they are.

The production change is in `lib/elixir_drops_web/live/user_drop_live/index.ex` and `lib/elixir_drops_web/live/user_drop_live/form_component.ex`. `spec/discovery.md` states the form rule next to the author rule it already has.

## Decisions
- The list, the new form and the edit form of one's own Drops react to the start, progress and completion of a screenshot only for Drops of the signed-in user, decided from the owner of the broadcast Drop. (decision: D1, round 1) (evidence: lib/elixir_drops_web/live/user_drop_live/index.ex; lib/elixir_drops/drops.ex) (source: request)
- An open form shows progress only for the Drop last saved from that form, also when the same user saves a Drop in a second window; the saved Drop is recorded while the save is handled, before the start message can be handled. (decision: D2, round 1) (constraint: a form from which nothing was saved shows no progress for any Drop) (evidence: lib/elixir_drops_web/live/user_drop_live/form_component.ex; lib/elixir_drops_web/live/user_drop_live/index.ex) (source: request)
- The browser is sent screenshot_generation_started and screenshot_progress_update only for a message the form accepted, so the page no longer sends the start event by itself ahead of the form's decision. (decision: D3, round 1) (evidence: lib/elixir_drops_web/live/user_drop_live/index.ex; lib/elixir_drops_web/live/user_drop_live/form_component.ex; assets/js/hooks/screenshot_progress.js) (source: request)
- The list of one's own Drops still reloads when a screenshot of an own Drop starts and still updates the card when it is completed, and the home page is unchanged. (decision: D4, round 1) (evidence: lib/elixir_drops_web/live/user_drop_live/index.ex; lib/elixir_drops_web/live/drop_live/index.ex) (source: request)
- No comment that silences a lint rule is added and no lint configuration is changed. (decision: D5, round 1) (evidence: .credo.exs) (source: request)
- The behavior contract in spec/discovery.md gains the rule that an open form shows progress only for the Drop last saved from it, in B02 or U03. (decision: D6, round 1) (evidence: README.md; spec/discovery.md) (source: request)
- No existing test is removed or changed to make it pass; the two existing test files of these pages and of the home page keep at least their present 55 and 82 tests. (decision: D7, round 1) (evidence: test/elixir_drops_web/live/user_drop_live_test.exs; test/elixir_drops_web/live/drop_live_test.exs) (source: request)

## Source comparison
- Need 1 and acceptance 1, 2 and 3: D1 and D3; scenarios "New Drop form ignores another author", "Edit form ignores another author" and "Own list keeps its place".
- Need 2 and acceptance 4 and 5: D2; scenarios "Saving form follows its Drop" and "Forms follow only the Drop saved from them".
- Need 3 and acceptance 6: D4; scenario "Own list follows own screenshots".
- Need 4: D4; the home page tests named in scenario "Existing page tests stay and pass".
- Need 5: D5; the configured checks run the linter and Review reads the change for silencing comments.
- Acceptance 7: D7; scenario "Existing page tests stay and pass" for the two affected test files, and the configured checks for the whole project.
- Earlier tests and scenarios made false: none, as the request states.

## Tests
- The new form and the edit form ignore the start, progress and completion of another author's screenshot: add tests to test/elixir_drops_web/live/user_drop_live_test.exs (regression)
- The list keeps its loaded batches when another author's screenshot starts: add a test to test/elixir_drops_web/live/user_drop_live_test.exs (regression)
- A form shows progress only for the Drop last saved from it, with other windows of the same user open: add a test to test/elixir_drops_web/live/user_drop_live_test.exs (regression)
- The saving form shows the progress window and then the screenshot with its links: add tests for the new and the edit form to test/elixir_drops_web/live/user_drop_live_test.exs (integration)
- The list reloads on an own start and shows an own Drop as finished after its completion: add tests to test/elixir_drops_web/live/user_drop_live_test.exs (integration)
- The home page keeps showing new Drops of everybody: test/elixir_drops_web/live/drop_live_test.exs (existing)
- All page rules through the real pages with two made-up users: features/steps/screenshot-progress-stays-with-its-author__driver/screenshot_progress_test.exs (scenario)

## Proof size
The behavior is only observable inside a connected LiveView that receives messages from the test, and the request asks for LiveView tests without a browser. No existing step can send these messages, so one ExUnit file with nine short tests is run once for the first six scenarios.

## Feasibility
- none
