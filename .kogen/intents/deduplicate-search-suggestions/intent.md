# Deduplicate search suggestions

Slug: deduplicate-search-suggestions
Model: not applicable — read-only ranking and deduplication of stored rows, with no state transition
Acceptance:
- .kogen/intents/deduplicate-search-suggestions/acceptance.feature
- features/steps/deduplicate-search-suggestions__run.js
- features/steps/deduplicate-search-suggestions__driver/history_test.exs
- features/steps/deduplicate-search-suggestions__driver/count_test.exs
- features/steps/deduplicate-search-suggestions__driver/focus_test.exs
- features/steps/deduplicate-search-suggestions__driver/browser_test.exs

A repeated search appears once in prefix history suggestions, and an unauthenticated visitor who focuses the search box sees the most popular searches first.

Change `lib/elixir_drops/search.ex` and `lib/elixir_drops_web/live/search_helper.ex`, add `test/elixir_drops/search_suggestions_dedup_test.exs` with the new tests, and update the spec text named in Decisions. Signed-in focus suggestions, blank-prefix history, popular prefix matching and the typing minimum lengths stay as they are.

Do not modify `.formatter.exs`, `.credo.exs`, `.sobelow-conf`, `.dialyzer_ignore.exs`, `.kogen/intents/*`, `test/elixir_drops_web/live/drop_live_test.exs`, `test/elixir_drops_web/live/user_drop_live_test.exs`, `test/elixir_drops_web/live/profile_live/show_test.exs`, `test/elixir_drops/drops_test.exs` or `test/elixir_drops/integration/drops_feed_query_test.exs`.

On the final tree `mix test test/elixir_drops/search_suggestions_dedup_test.exs`, `make spec`, `mix compile --warnings-as-errors` and `make ci` pass.

## Decisions
- In `get_matching_history_suggestions/3`, repeated matching `SearchHistory` rows for the same `query` collapse to the newest row, preserving `inserted_at` descending order, before `limit` entries are taken, so `"phoenix liveview"` is returned once (not duplicated) and up to `limit` distinct queries are returned. (constraint: The same query means identical stored `query` text, as in blank-prefix history) (evidence: lib/elixir_drops/search.ex) (revises: D1 because the request asks only for this behavior, so the way of collapsing the rows is left to the Build) (source: request)
- When `current_user` is `nil`, `handle_focus_search_input/2` reuses `get_focus_search_suggestions(nil)`, so an unauthenticated visitor gets up to 5 popular searches ordered strictly by `search_count` descending, and `show_suggestions?` is true exactly when that list is not empty. (decision: D2, round 1) (constraint: Order among equal `search_count` values stays unspecified) (evidence: lib/elixir_drops_web/live/search_helper.ex; lib/elixir_drops/search.ex; spec/discovery.md) (source: request)
- `Search.list_popular_searches/0` stays; only its use in the anonymous focus branch is removed, because the no-results suggestions still call it. (decision: D3, round 1) (evidence: lib/elixir_drops_web/live/drops_list_helper.ex) (source: request)
- Update the G06 row of `spec/implementation-gaps.md` to record both fixes and keep the still-open navbar/home/profile minimum-prefix difference, and drop the then false words about current prefix-history duplication from S03 in `spec/discovery.md`; both files stay Prettier-formatted. (decision: D4, round 1) (evidence: spec/implementation-gaps.md; spec/discovery.md; Makefile; mix.exs) (source: request)
- Suggestion lookup over a long repeated history uses no more search queries than over a short one; the acceptance measures this with two history sizes. (decision: D6, round 3) (assumption: The request sets no query-count requirement; the user must confirm that the number of search queries should not grow with history size) (source: request)
- In `get_matching_history_suggestions/3`, repeated matching `SearchHistory` rows for the same `query` collapse to the newest row, preserving `inserted_at` descending order, before `limit` entries are taken, so `"phoenix liveview"` is returned once (not duplicated) and up to `limit` distinct queries are returned; follow the `get_recent_history/2` form, `Enum.uniq_by(& &1.query)` then take. (decision: D1, round 1) (constraint: The same query means identical stored `query` text, as in blank-prefix history) (evidence: lib/elixir_drops/search.ex) (source: request)
- Suggestion lookup over a long repeated history uses no more search queries than over a short one; the acceptance measures this with two history sizes. (decision: D5, round 1) (assumption: The request sets no query-count requirement; the user must confirm that the number of search queries should not grow with history size) (source: request)

## Source comparison
- Baseline: the request names `main` at `b3d0365`; the shaped checkout is later (`c9c30f8`) and `lib/elixir_drops/search.ex` and `lib/elixir_drops_web/live/search_helper.ex` still show both gaps. The gaps are recorded in `spec/implementation-gaps.md` G06 and `spec/discovery.md` S03. Request baseline probes: `5_SEARCH_DEDUP_IN_MATCHING=false`, `5_HELPER_CALLS_UNSORTED_POPULAR=true`.
- Prefix history: `Search.get_matching_history_suggestions/3` (`lib/elixir_drops/search.ex:424-431`) queries `SearchHistory` with `limit(^limit)` and no deduplication, while `get_recent_history/2` (`lib/elixir_drops/search.ex:400-406`) uses `Enum.uniq_by(& &1.query)`. Addressed by D5 and the first two scenarios, including `Search.get_search_suggestions(user.id, "phoe")` with `"phoenix liveview"` and `"phoenix channels"` plus up to 3 non-overlapping popular suggestions.
- Anonymous focus: `SearchHelper.handle_focus_search_input/2` (`lib/elixir_drops_web/live/search_helper.ex:98-105`) calls `Search.list_popular_searches() |> Enum.take(5)`, an unordered `Repo.all(PopularSearch)`. Addressed by D2: `SearchHelper.handle_focus_search_input(socket, :search_suggestions)` goes through `get_focus_search_suggestions(nil)` and `Search.get_search_suggestions(nil, "")`. Replaced: the inline `Search.list_popular_searches()` call in that branch.
- Route detail: the request says `Search.get_search_suggestions(nil, "")` reaches `get_popular_excluding([], 5)`; in the code it runs its own query ordered by `{:desc, ps.search_count}` with a limit of 5. The behavior is the requested one, so that query needs no change.
- Verification: the request's `mix test test/elixir_drops/search_suggestions_dedup_test.exs` is a scenario; `make spec`, `mix compile --warnings-as-errors` and `make ci` are the configured project checks.

## Proof size
The drivers are needed because this Intent may use only its own step definitions, so no existing step or fixture of it can observe search suggestions. Each driver observes one distinct requested behavior through its real boundary: the signed-in prefix call, the same call with two history sizes, the visitor's focus handler, and the visitor's homepage search box in a browser.

## Tests
- Matching-prefix history lists each query once, as its newest search, before the limit: `test/elixir_drops/search_suggestions_dedup_test.exs` (integration)
- A visitor's focus suggestions are up to five popular searches by `search_count` descending: `test/elixir_drops/search_suggestions_dedup_test.exs` (integration)
- A visitor who focuses the homepage search box sees that order: the acceptance browser journey (scenario)
- Repeated history does not add search queries: the acceptance query-count scenario with two record counts (integration)
- Blank-prefix history, popular prefix matching and signed-in focus suggestions are unchanged: `test/elixir_drops/search_test.exs` and `test/elixir_drops_web/live/search_helper_test.exs` (existing)

## Feasibility
- none
