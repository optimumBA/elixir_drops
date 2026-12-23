# Make mobile search work on every page

Slug: search-works-on-every-page-that-shows-it
Model: not applicable — the change adds event handlers over existing per-page assigns and no new state
Acceptance:
- .kogen/intents/search-works-on-every-page-that-shows-it/acceptance.feature
- features/steps/search-works-on-every-page-that-shows-it__run.js
- features/steps/search-works-on-every-page-that-shows-it__driver/search_test.exs

The page of a single Drop (`ElixirDropsWeb.DropLive.Show`) shows the mobile search but has no clause for most of its events, so tapping the field ends the page's process with a `FunctionClauseError`. Escape and the clear button of the desktop search send `close_search_overlay` and `clear_search` and end it too. Bookmarks and the public profile ignore the events.

On the Drop page, bookmarks and the public profile the mobile search then works as on the home page: focus and typing show the suggestions, blur and close hide them, deleting a history entry removes it. Submit, also by choosing a suggestion, goes to the home page with the trimmed query, or to the home page without a query when it is blank. Clear empties the search field and hides the suggestions, and the visitor stays on the page; on the public profile it does not change the profile's own Drops search. A nonblank submitted mobile search is recorded as spec/discovery.md S02 says.

The events to serve are `focus_search_input`, `load_suggestions`, `load_navbar_suggestions` (already served on every page), `blur_search_input`, `clear_search`, `close_search_overlay`, `delete_search_history` and `search_submit`.

The home page and the own Drops page keep their present behaviour. The desktop search is otherwise unchanged. The Build leaves `test/elixir_drops_web/live/drop_live_test.exs` and `test/elixir_drops_web/live/user_drop_live_test.exs` unchanged and puts its new tests in the test files of the three pages.

## Decisions
- The behaviour the three pages share is written once in `ElixirDropsWeb.NavbarSearchHook`, next to the desktop search, and takes the mobile search events only when the page is `DropLive.Show`, `BookmarkLive.Index` or `ProfileLive.Show`. (decision: D1, round 1) (constraint: The hook runs before the page's own handlers, so it does not take these events away from the home page or the own Drops page) (constraint: The behaviour is not copied into each page) (evidence: lib/elixir_drops_web/live/navbar_search_hook.ex; lib/elixir_drops_web/router.ex; lib/elixir_drops_web/live/user_drop_live/index.ex) (source: request)
- A nonblank mobile submit from the three pages is recorded through `SearchHelper.track_search` with the filters the home page searches with (completed or skipped screenshot, and the trimmed query), so the stored number is the home page's number of results up to the present limit of 100. (decision: D2, round 1) (constraint: A blank submit records nothing; a signed-out submit counts toward popularity only) (evidence: lib/elixir_drops_web/live/search_helper.ex; lib/elixir_drops_web/live/drop_live/index.ex; spec/discovery.md) (source: request)
- `ProfileLive.Show` loses its own `search_submit` clause, which the hook would leave unreachable; its `profile_search_submit` handler and the comment that starts "The hook saves stream dom ids" both stay, in this order. (decision: D3, round 1) (constraint: The scenario "Feed behaviour exercised" of public-profile-drops-feed-coverage needs every line between the two to be run by the test suite) (evidence: lib/elixir_drops_web/live/profile_live/show.ex; features/steps/public-profile-drops-feed-coverage__coverage.js) (source: request)
- On the three pages `clear_search` only empties the navbar search field and its suggestions and hides them, without navigating and without touching `search_query`; Escape (`close_search_overlay`) hides the suggestions, for the mobile and the desktop control alike. (decision: D4, round 1) (constraint: No desktop submit handler changes) (evidence: lib/elixir_drops_web/live/drop_components.ex; lib/elixir_drops_web/live/drop_live/show.html.heex; assets/js/hooks/search_suggestions.js) (source: request)
- A signed-in person who submits a query from each of the three pages has it in their history once per submit. (source: request)
- Open limit: history is written by an asynchronous task, as today, and a failed write does not stop the navigation. (evidence: spec/discovery.md) (source: request)
- No comment that silences a lint rule is added and no lint configuration is changed. (source: request)
- The existing tests of the search on the home page and on the own Drops page pass unchanged, and the project's checks pass with no test removed. (source: request)

## Proof size
The existing step files cannot drive a LiveView, so one ExUnit driver uses the project's `Phoenix.LiveViewTest` tooling and fixtures with made-up Drops and people, without a browser. One step file runs it and checks the existing tests.

## Source comparison
- Crash on the Drop page, including the desktop Escape and clear button: addressed, feature scenarios 1 and 4.
- Bookmarks and public profile ignoring the events, and the profile submit not being recorded: addressed, feature scenarios 2 to 5.
- Request table row "home, own Drops": unchanged, feature scenarios 2 and 3.
- `ElixirDropsWeb.NavbarSearchHook` as the single place of the shared behaviour: Decision D1.
- Submits of the desktop search, including what they record: omitted on purpose, the desktop search is otherwise unchanged.
- Request item 7: the configured checks, and the test count step of scenario 3.
- Earlier tests and scenarios made false: none. "navbar and mobile search navigate to the home search" in test/elixir_drops_web/live/profile_live/show_test.exs passes unchanged.

## Tests
- The Drop page handles every search event and stays up, signed out and signed in: new test in test/elixir_drops_web/live/drop_live/show_test.exs (regression)
- Suggestions, deletion and clear work on the Drop page, bookmarks and the public profile: new tests in drop_live/show_test.exs, bookmark_live_test.exs and profile_live/show_test.exs under test/elixir_drops_web/live (integration)
- A mobile submit goes to the home search and is recorded once with the home page's result count: new tests in the same three files (integration)
- The home page and the own Drops page keep their search: test/elixir_drops_web/live/drop_live_test.exs and test/elixir_drops_web/live/user_drop_live_test.exs (existing)
- none: no operation added here works once per record; suggestions and the result count are the existing queries, reused unchanged, and the count is limited to 100

## Feasibility
- none
