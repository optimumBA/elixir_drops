# Wait for the comment in the mark-as-read test

Slug: notification-read-test-decides-reliably
Model: not applicable — one existing test gains a wait and no application state or behaviour changes
Acceptance:
- .kogen/intents/notification-read-test-decides-reliably/acceptance.feature
- features/steps/notification-read-test-decides-reliably__run.js

The test `user can mark notifications as read` in `test/elixir_drops_web/live/drop_live/show_test.exs` fails some of the time, and so does `make ci` (one full-suite run without any change gave `763 tests, 1 failure` in this test).

The cause is a race. The test submits `#new-comment-form` with `render_submit`. The form is a LiveComponent (`lib/elixir_drops_web/live/comment/form_component.ex`) that only sends the message `new_comment` to its own LiveView process. The comment and notification are written later, in `handle_info` of `ElixirDropsWeb.DropLive.Show` (`lib/elixir_drops_web/live/drop_live/show.ex`). The test mounts the drop author's view at once and asserts that `#notifications-count` shows 1, which fails when that mount reads the database first.

The fix is a wait on an ordering guarantee, not on time: a `render(view)` of the submitting view after `render_submit` is handled after the pending message.

## Decisions
- The test `user can mark notifications as read` waits until the first view has handled the submitted comment before it mounts the second view, so it decides the same way every run: it calls `render(view)` on the submitting view after `render_submit`, and does not use `assert_receive`. (decision: D1, round 1) (evidence: test/elixir_drops_web/live/drop_live/show_test.exs; lib/elixir_drops_web/live/comment/form_component.ex; lib/elixir_drops_web/live/drop_live/show.ex) (source: request)
- No retry, no skip or tag exclusion, no sleep, no raised timeout, no change to `async: true`. (decision: D2, round 1) (evidence: test/elixir_drops_web/live/drop_live/show_test.exs) (source: request)
- Keep what the test protects: the drop author sees a count of 1, clicks `#mark-notifications-as-read`, and the count element is gone. (decision: D3, round 1) (evidence: test/elixir_drops_web/live/drop_live/show_test.exs) (source: request)
- Application behaviour does not change: comments and notifications are created as they are now. The committed change is in `show_test.exs` only. (decision: D4, round 1) (evidence: lib/elixir_drops_web/live/drop_live/show.ex; lib/elixir_drops_web/live/comment/form_component.ex; test/elixir_drops_web/live/drop_live/show_test.exs) (source: request)
- The Build edits `test/elixir_drops_web/live/drop_live/show_test.exs` and no other project file; the Intent and its acceptance step file are Kogen's own package files beside that change. (decision: D5, round 1) (assumption: that Kogen's own Intent and acceptance step files may be committed beside the one-file test change) (source: request)
- `make ci` stays the whole gate, and no earlier landed expectation becomes false. (decision: D6, round 1) (evidence: Makefile; test/elixir_drops_web/live/drop_live/show_test.exs) (source: request)
- Acceptance forces each order in a temporary copy of the repository that shares only `deps` and `assets/node_modules`, runs the one named test there with `mix test`, and requires that exactly that one test executed. (decision: D7, round 1) (evidence: features/steps/separate-card-metadata-controls__run.js; lib/elixir_drops_web/live/drop_live/show.ex; lib/elixir_drops_web/live/live_helpers.ex; mix.exs) (assumption: External session runs on a scratch copy took under 10 s each and ExUnit exited 0 for a skipped test; Kogen's host timing is observed by its own readiness run.) (source: request)

## Source comparison
- Addressed: the race and its cause; see the prose above and D1.
- Addressed: acceptance 1, the `new_comment` handling in `DropLive.Show` delayed by 2 s before the comment is created and the test passes; scenario "The test passes when the submitted comment is handled late".
- Addressed: acceptance 2, handling the mark-all-as-read click (`handle_shared_event` in `lib/elixir_drops_web/live/live_helpers.ex`) leaves the shown count unchanged and the test still fails; scenario "The test still fails when the click leaves the count unchanged".
- Addressed: no retry, skip, tag exclusion, sleep, raised timeout or `async: true` change (D2), and the protected assertions (D3).
- Addressed: with the application unchanged, all of `show_test.exs` passes and `make ci` stays the whole gate (D6, the configured `make-ci` check).
- Omitted, conflicting or superseded: none.

## Tests
- `user can mark notifications as read` waits for the first view to handle the submitted comment before the second mount: update that test in `test/elixir_drops_web/live/drop_live/show_test.exs` (regression)
- That test still fails when the mark-all-as-read click leaves the shown count unchanged: its existing count assertions in `show_test.exs` (existing)

## Proof size
A single run of the unchanged application proves nothing about a race, and no existing step can force either order. The one step file therefore changes a temporary copy of the repository and runs the test there; the committed application code stays untouched.

## Feasibility
- evidence: {"id":"test-run-observers","kind":"observer","inputs":["features/steps/notification-read-test-decides-reliably__run.js","lib/elixir_drops_web/live/drop_live/show.ex","lib/elixir_drops_web/live/live_helpers.ex","test/elixir_drops_web/live/drop_live/show_test.exs"],"observers":["features/steps/notification-read-test-decides-reliably__run.js"],"checks":[{"name":"good","command":"node features/steps/notification-read-test-decides-reliably__run.js good","exit":0,"output":"observer accepted a passing run\nobserver accepted a failure after the click\n"},{"name":"bad","command":"node features/steps/notification-read-test-decides-reliably__run.js bad","exit":1,"output":"observer rejected a skipped test\nobserver rejected a run that passed\n"}]}
