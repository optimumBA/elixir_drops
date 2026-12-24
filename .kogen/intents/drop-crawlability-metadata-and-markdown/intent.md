# Fix Drop crawlability, metadata and Markdown

Slug: drop-crawlability-metadata-and-markdown
Model: not applicable — only HTTP responses and page markup change; no stored state or transitions
Acceptance:
- .kogen/intents/drop-crawlability-metadata-and-markdown/acceptance.feature
- features/steps/drop-crawlability-metadata-and-markdown__run.js
- features/steps/drop-crawlability-metadata-and-markdown__driver/http_test.exs

Fix four crawlability and agent-readability defects with the simplest implementation, without altering visible UI layout or styling.

1. `GET /d/<unknown short id>` returns HTTP 404 with no redirect, instead of HTTP 302 to `/`.
2. A Drop page renders the Drop's actual title in `<title>`, `<meta property="og:title">` and `<meta name="twitter:title">` with single HTML escaping. Today `assign_drop/3` in `lib/elixir_drops_web/live/drop_live/show.ex` escapes the title by hand, so HEEx escapes it twice, and `assign_seo_attributes/1` omits `:title`, so og:title and twitter:title say `Elixir Drops`.
3. `GET /llms.txt` returns HTTP 200 as `text/plain` or `text/markdown`, describes ElixirDrops and links to `/`, `/archive`, `/index.md`, `/sitemap.xml` and the `/d/<short_id>.md` pattern.
4. `GET /`, `GET /archive` and `GET /d/:short_id` with `Accept: text/markdown` return HTTP 200 `text/markdown` with `Vary: Accept` and `Link: <canonical HTML URL>; rel="canonical"`. The canonical URL is `/archive` for `/` and `/archive`, and `/d/<short_id>` for a Drop. An unknown Drop returns HTTP 404. `Accept: text/html` requests on those routes keep answering HTML, now with `Vary: Accept`. `/index.md` and `/d/<short_id>.md` keep working as they do.
5. Every rendered `<a href="/auth/github...">` sign-in link carries `rel="nofollow"`. The three links are in `lib/elixir_drops_web/live/drop_components.ex` (two) and `lib/elixir_drops_web/live/comment_components.ex` (one).

Replaced: the home redirect for a missing Drop, the hand escaping of the title, and the generic social title on Drop pages. Remove them completely, with no fallback.

Tests that pin the old behavior are rewritten in place, keeping the same number of tests in each file:

- `test/elixir_drops_web/live/drop_live_test.exs`: the og:title assertion that expects `Elixir Drops` on a Drop page expects the Drop's title, and `user redirected to home page when drop does not exist` expects HTTP 404.
- `test/elixir_drops_web/features/error_handling_test.exs`: `invalid drop URLs redirect gracefully` and `navigation works after encountering errors` expect the not-found page instead of the home page.

Boundaries: do not modify `.formatter.exs`, `.credo.exs`, `.sobelow-conf`, `.dialyzer_ignore.exs` or any file under `.kogen/intents/`. The retired UUID profile URLs keep returning 404. No new visible UI sections. The SHA-256 values that the search-results-page-completely and search-works-on-every-page-that-shows-it Intents record for `test/elixir_drops_web/live/drop_live_test.exs` are historical; editing that test is intended.

Checks: `mix compile --warnings-as-errors`, `make ci` and `make spec` pass.

## Decisions
- An unknown Drop raises Ecto.NoResultsError from DropLive.Show, the same 404 pattern as ProfileLive.Show, and the push_patch to the home page is removed (decision: D1, round 1) (evidence: lib/elixir_drops_web/live/drop_live/show.ex; lib/elixir_drops_web/live/profile_live/show.ex) (source: request)
- The behavior contract follows the change: quint/http.qnt answers 404 for a missing Drop, and spec/http.md, spec/implementation-gaps.md G11 and docs/seo.md describe the 404, llms.txt and Accept negotiation in place of the superseded statements (decision: D4, round 1) (evidence: quint/http.qnt; spec/http.md; spec/implementation-gaps.md; docs/seo.md; Makefile) (source: request)
- Render the Drop's actual title in <title>, og:title and twitter:title with single HTML escaping, never double-escaped (source: request)
- Add rel="nofollow" to every rendered /auth/github sign-in link (source: request)
- The page and social title of a Drop is the Drop's title alone, with no site-name suffix (assumption: no suffix is wanted) (source: request)
- GET / asking for Markdown answers the full Markdown index, also when the URL carries a search query (assumption: search results need no Markdown form) (source: request)
- A Markdown request for an unknown Drop gets the same 404 answer that /d/<short_id>.md gives today (evidence: lib/elixir_drops_web/controllers/markdown_controller.ex) (source: request)
- The negotiated Markdown index does not query once per Drop: it runs no more database queries for 100 Drops than for 10, as the existing listing loads authors together (evidence: lib/elixir_drops/drops.ex) (assumption: a Markdown listing whose database work grows with the number of Drops is not acceptable) (source: request)
- Markdown negotiation lives in MarkdownInterceptor for exactly GET /, /archive and /d/:short_id, chooses with Phoenix.Controller.accepts/2 over html then markdown, sets Vary: Accept on both answers and serves Markdown through the existing MarkdownController index and show (decision: D2, round 1) (evidence: lib/elixir_drops_web/plugs/markdown_interceptor.ex; lib/elixir_drops_web/controllers/markdown_controller.ex; lib/elixir_drops_web/router.ex) (source: request)
- llms.txt is a static file at priv/static/llms.txt, listed in static_paths, with root-relative links (decision: D3, round 1) (evidence: lib/elixir_drops_web.ex; lib/elixir_drops_web/endpoint.ex; priv/static/robots.txt) (source: request)

## Source comparison
- Need 1 and acceptance 1, unknown Drop 404 without redirect: outcome 1 and the scenario "An unknown Drop is not found".
- Need 2 and acceptance 2, title `Oban.insert_all/1 doesn't enforce unique`, no `&amp;#39;`, social titles not `Elixir Drops`, stale test assertion: outcome 2, the rewritten tests and the scenario "A Drop page carries its own title escaped once".
- Need 3 and acceptance 3, `/llms.txt`: outcome 3 and the scenario "Agents find the site through llms.txt".
- Need 3 and acceptance 4, negotiation, Vary, Link, unknown Drop 404, HTML preserved, `.md` routes kept: outcome 4 and the scenarios for Markdown and HTML requests.
- Need 4 and acceptance 5, nofollow: outcome 5 and the sign-in links scenario.
- Acceptance 6 and boundaries: the Checks and Boundaries paragraphs.

## Tests
- An unknown Drop answers 404 with no redirect: scenario driver, and the rewritten redirect tests in drop_live_test.exs and error_handling_test.exs (integration)
- The Drop title is escaped once in the page and social titles: scenario driver and the rewritten og:title assertion in drop_live_test.exs (integration)
- llms.txt is served and references the entry points: scenario driver (integration)
- Markdown requests on /, /archive and a Drop get Markdown with Vary and canonical Link, and 404 for an unknown Drop: scenario driver (integration)
- HTML requests on those routes get HTML with Vary: scenario driver (integration)
- /index.md and /d/<short_id>.md keep working: scenario driver and markdown_controller_test.exs (existing)
- Sign-in links carry nofollow: scenario driver (integration)
- The negotiated index does not query once per Drop: scenario driver with 10 and 100 Drops (integration)
- Retired UUID profile URLs keep returning 404: the profile tests (existing)

## Proof size
No existing step binding can send requests with an Accept header against synthetic data. One ExUnit driver, run once by one step file as other Intents here do, covers all scenarios.

## Feasibility
- The installed Phoenix tells an `Accept: text/markdown` request apart from `text/html`, `*/*` and a browser Accept header. (probe 1: exit 0)
- In a scratch copy the driver failed 9 of 10 tests on the unchanged tree, the tenth being the kept `.md` behavior, and passed all 10 with the reference implementation. (probe 2: exit 0)
- The HTML parser leaves `<title>` text undecoded, so the driver decodes it once before comparing. (probe 3: exit 0)
