# Page search results by one total order

Slug: search-results-page-completely
Model: not applicable — quint/discovery.qnt already models tied ranks and complete traversal, and the change adds no new state
Acceptance:
- .kogen/intents/search-results-page-completely/acceptance.feature
- features/steps/search-results-page-completely__run.js
- features/steps/search-results-page-completely__driver/search_paging_test.exs

A search is paged by rank alone today, and its place is kept in the same map as the search. Drops of the same rank as the last one shown are skipped on the home page, the own Drops page and the public profile; "New Drops", a reload of the own Drops list and a cleared search start from an earlier place; and the search history stores the number of all Drops for every search from the own Drops page and for a navbar search from the public profile.

After this change search results have a total order and every match is shown once, a first batch never starts from an earlier place, and the search history stores the number of Drops the search finds. Lists without a search are ordered and paged as before. A search within the public profile is still not recorded, and the pages that record no navbar search today are not changed.

## Decisions
- Search results are ordered by rank descending, then insertion time descending, then id descending, and the next batch holds the Drops that come after the last Drop shown in that order. (decision: D1, round 1) (constraint: Lists without a search are ordered and paged as before) (evidence: lib/elixir_drops/drops.ex; quint/discovery.qnt) (source: request)
- A first batch of a search is not limited by a place reached earlier, only a further batch starts after the last Drop shown, and paging a search by rank alone is replaced with no fallback to it. (decision: D5, round 1) (evidence: lib/elixir_drops_web/live/drops_list_helper.ex) (revises: D2 because the request does not say where the place is held, so that choice is left to the Build) (source: request)
- The recorded number is counted with the query and without any place, up to 100: a search within the own Drops page counts the signed-in person's Drops of every screenshot status, as that page lists them, and a navbar search from the own Drops page or the public profile counts completed and skipped Drops, as the home page lists them. (decision: D3, round 1) (evidence: lib/elixir_drops_web/live/search_helper.ex; lib/elixir_drops_web/live/user_drop_live/index.ex; lib/elixir_drops_web/live/navbar_search_hook.ex; lib/elixir_drops_web/live/profile_live/show.ex) (source: request)
- In `drops_list_helper.ex` the heads `def load_more(socket, batch_size \\ 10)` and `defp assign_drop_cursor(socket, drops, search_query)` stay as they are, in this order, and the test suite runs every line between them. (decision: D4, round 1) (constraint: The scenario "Feed behaviour exercised" of public-profile-drops-feed-coverage keeps passing) (evidence: lib/elixir_drops_web/live/drops_list_helper.ex) (source: request)
- A first batch never uses a place from before: not after "New Drops", not after a reload of the list, not after a cleared search, not after a changed search or Back. (source: request)
- A place in the results never limits the number. (source: request)
- No comment that silences a lint rule is added and no lint configuration is changed. (source: request)
- In `test/elixir_drops_web/live/drops_list_helper_test.exs` only the last assertion of the test "a search batch advances the page and sets the relevance cursor" follows the new form of the place. The five test files that acceptance.feature pins by SHA-256 stay unchanged, new tests go into other test files, and no test is removed. (source: request)
- `spec/implementation-gaps.md` G03, `spec/discovery.md` B01 and `context/search.md` are brought up to date for search; G03 stays open for lists without a search and for notifications. (source: request)

## Proof size
The existing step files cannot drive these pages through a search, a second batch and an announcement, so one ExUnit driver uses the project's `Phoenix.LiveViewTest` tooling and fixtures with made-up Drops and people, without a browser. One step file runs it and checks the existing tests.

## Source comparison
- Fault 1 and acceptance 1 and 2 (skipped equal ranks, total order): D1; feature scenarios 1 and 2.
- Faults 2 and 3 and acceptance 3 and 4 ("New Drops", reload of the own Drops list, both announcements): D5; scenarios 3 and 4.
- Fault 4 and acceptance 5 (cleared search, then the first or another search in the same page): D5; scenario 5.
- Stored number and acceptance 6 to 8: D3; scenarios 6 and 7.
- Acceptance 9 and 10: scenario 5 runs the existing tests of lists without a search unchanged and checks that no test file declares fewer tests; the configured checks run the whole suite.
- Need 4 (lists without a search): D1. Need 5 (lint): its Decision and the configured checks.
- Earlier tests and documents made false: the one assertion in the list helper test and the three documents, as decided above. The heads named by public-profile-drops-feed-coverage: D4.

## Tests
- Search results have one total order and no match is skipped: new tests in test/elixir_drops/integration/drops_search_test.exs (regression)
- A first batch of a search never starts from an earlier place: new tests in a new test file under test/elixir_drops_web/live (regression)
- The history stores the number the search finds, from the own Drops page and the navbar: new tests in a new test file under test/elixir_drops_web/live (regression)
- The place of a search batch takes its new form: the one assertion in test/elixir_drops_web/live/drops_list_helper_test.exs (existing)
- Lists without a search keep their order and paging: drop_live_test.exs, user_drop_live_test.exs, profile_live/show_test.exs, drops_test.exs and drops_feed_query_test.exs, unchanged (existing)
- none: each batch is one query limited to the batch size and the history count is one query limited to 100, each with its preload, so the work cannot grow with the number of matching Drops

## Feasibility
- In a scratch copy the driver's 14 tests all failed on the unchanged tree, all passed with a reference implementation, and each of the seven wrong implementations of controls.json failed at least one of them.
