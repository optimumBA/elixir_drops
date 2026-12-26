# Add RSS feed endpoint and autodiscovery link

Slug: add-rss-feed-endpoint
Model: not applicable — stateless read-only RSS endpoint, permanent redirect, and static autodiscovery link with no state transitions
Acceptance:
- .kogen/intents/add-rss-feed-endpoint/acceptance.feature
- features/steps/add-rss-feed-endpoint__steps.js
- features/steps/add-rss-feed-endpoint__driver/check.exs

On `main` (`fed963a`), ElixirDrops has no RSS feed endpoint (`GET /feed.xml`), no redirect from `GET /rss.xml`, and no RSS autodiscovery link in `lib/elixir_drops_web/components/layouts/root.html.heex`.

Add `GET /feed.xml` in `lib/elixir_drops_web/router.ex` serving HTTP `200` with `content-type` `application/rss+xml` (charset UTF-8) and valid RSS 2.0 XML (`<rss version="2.0"><channel>...</channel></rss>`) for up to the latest 50 Drops fetched via `Drops.list_drops(%{}, 50)`. Set the channel `<title>` to `ElixirDrops` and the channel `<description>` to `Short, focused tips for Elixir, Phoenix and OTP, with code examples and explanations.` Each `<item>` includes `<title>`, absolute `<link>` (`/d/:short_id`), absolute `<guid>`, Markdown-stripped `<description>` excerpt of the body with no author email or other account data, and RFC 822 UTC `<pubDate>` derived from `inserted_at`, with XML special characters (`&`, `<`, `>`, `"`, `'`) properly escaped. With zero Drops in the database, `GET /feed.xml` returns HTTP `200` with a valid `<channel>` and zero `<item>` elements.

Add `GET /rss.xml` returning an HTTP `301` permanent redirect with `location` redirecting to `/feed.xml`. Route `/feed.xml` and `/rss.xml` outside the `:browser` pipeline so neither sets a session cookie and both answer any `Accept` header (including `Accept: application/rss+xml`).

Add `<link rel="alternate" type="application/rss+xml" title="ElixirDrops" href={url(~p"/feed.xml")} />` inside `<head>` in `lib/elixir_drops_web/components/layouts/root.html.heex` so the HTML of `GET /` contains `<link rel="alternate" type="application/rss+xml" title="ElixirDrops"` with the absolute `/feed.xml` URL.

Add both routes to the table in `spec/http.md` and mention the feed in the discovery text of `spec/delivery.md` and `docs/seo.md`. Add controller tests in `test/elixir_drops_web/controllers/feed_controller_test.exs` so `mix test test/elixir_drops_web/controllers/feed_controller_test.exs` passes, covering a populated feed, XML escaping, an empty feed, the 301 redirect, `Accept: application/rss+xml`, and autodiscovery link presence. Leave existing HTML, Markdown, sitemap, and auth routes unchanged.

## Decisions
- Route GET /feed.xml and GET /rss.xml in lib/elixir_drops_web/router.ex outside the :browser pipeline so neither route sets a session cookie or rejects non-HTML Accept headers (decision: D1, round 1) (constraint: Do not pipe /feed.xml or /rss.xml through :browser) (constraint: Leave existing HTML, Markdown, sitemap, and auth routes unchanged) (evidence: lib/elixir_drops_web/router.ex; lib/elixir_drops_web/endpoint.ex) (source: request)
- Serve valid RSS 2.0 XML from GET /feed.xml using Drops.list_drops(%{}, 50) with absolute /d/:short_id links and guids, Markdown-stripped body excerpts, RFC 822 UTC pubDate from inserted_at, and XML entity escaping (decision: D2, round 1) (constraint: Escape &, <, >, ", and ' in XML text) (constraint: Never include author email or account data in RSS items) (constraint: Return HTTP 200 with content-type application/rss+xml (charset UTF-8) and a valid empty <channel> when no Drops exist) (evidence: lib/elixir_drops/drops.ex; lib/elixir_drops/drops/drop.ex; lib/elixir_drops/sitemap.ex; lib/elixir_drops_web/live/drop_live/show.ex) (source: request)
- Add the RSS autodiscovery link inside <head> in lib/elixir_drops_web/components/layouts/root.html.heex and update spec/http.md, spec/delivery.md, and docs/seo.md (decision: D3, round 1) (constraint: Emit <link rel="alternate" type="application/rss+xml" title="ElixirDrops" href={url(~p"/feed.xml")} /> inside <head>) (constraint: Document both routes in spec/http.md and feed discovery in spec/delivery.md and docs/seo.md) (evidence: lib/elixir_drops_web/components/layouts/root.html.heex; spec/http.md; spec/delivery.md; docs/seo.md) (source: request)
- Add controller tests in test/elixir_drops_web/controllers/feed_controller_test.exs using ElixirDropsWeb.ConnCase and existing fixtures to cover populated feed, XML escaping, empty feed, 301 redirect, Accept: application/rss+xml, and autodiscovery link presence (decision: D4, round 1) (constraint: Keep test/elixir_drops_web/controllers/feed_controller_test.exs passing under mix test and make ci) (evidence: test/support/conn_case.ex; test/support/fixtures/drops_fixtures.ex; test/support/fixtures/accounts_fixtures.ex; .credo.exs) (source: request)

## Source comparison
- `GET /feed.xml` HTTP `200`, `content-type` `application/rss+xml` (charset UTF-8), RSS 2.0 `<rss version="2.0"><channel>...</channel></rss>`, channel `<title>` `ElixirDrops`, channel `<description>` `Short, focused tips for Elixir, Phoenix and OTP, with code examples and explanations.`, latest 50 Drops via `Drops.list_drops(%{}, 50)`, `<item>` fields (`<title>`, absolute `<link>` `/d/:short_id`, absolute `<guid>`, Markdown-stripped `<description>` without author email/account data, RFC 822 UTC `<pubDate>` from `inserted_at`), non-`:browser` pipeline (no session cookie, any `Accept` including `Accept: application/rss+xml`): addressed in prose, D1, D2, and acceptance scenario 1.
- XML escaping of `&`, `<`, `>`, `"`, `'` in Drop titles and bodies: addressed in prose, D2, and acceptance scenario 2.
- Empty database returning HTTP `200` with valid `<channel>` and zero `<item>` elements: addressed in prose, D2, and acceptance scenario 3.
- `GET /rss.xml` HTTP `301` permanent redirect with `location` redirecting to `/feed.xml` outside `:browser`: addressed in prose, D1, and acceptance scenario 4.
- `<link rel="alternate" type="application/rss+xml" title="ElixirDrops" href={url(~p"/feed.xml")} />` inside `<head>` of `lib/elixir_drops_web/components/layouts/root.html.heex` and presence in `GET /` HTML: addressed in prose, D3, and acceptance scenario 5.
- Documentation updates in `spec/http.md`, `spec/delivery.md`, and `docs/seo.md`: addressed in prose, D3, and acceptance scenario 6.
- Controller tests in `test/elixir_drops_web/controllers/feed_controller_test.exs` and `mix test test/elixir_drops_web/controllers/feed_controller_test.exs`: addressed in prose, D4, and acceptance scenario 7.
- Unchanged existing HTML, Markdown, sitemap, and auth routes: addressed in prose, D1, and existing test suites under `make ci`.

## Tests
- Populated RSS feed serves HTTP 200 RSS 2.0 XML with channel metadata, latest 50 Drops, required item fields, no author email, no session cookie, any Accept header, and bounded DB queries: `test/elixir_drops_web/controllers/feed_controller_test.exs` and acceptance scenario 1 (integration)
- XML special characters in Drop titles and bodies are escaped so the feed parses cleanly as XML: `test/elixir_drops_web/controllers/feed_controller_test.exs` and acceptance scenario 2 (integration)
- Empty database returns HTTP 200 with a valid RSS 2.0 channel and zero item elements: `test/elixir_drops_web/controllers/feed_controller_test.exs` and acceptance scenario 3 (integration)
- Permanent redirect from `/rss.xml` returns HTTP 301 to `/feed.xml` without a session cookie: `test/elixir_drops_web/controllers/feed_controller_test.exs` and acceptance scenario 4 (integration)
- Root HTML layout includes the RSS autodiscovery link in `<head>` with the absolute `/feed.xml` URL: `test/elixir_drops_web/controllers/feed_controller_test.exs` and acceptance scenario 5 (integration)
- Specification and SEO docs document `/feed.xml` and `/rss.xml`: acceptance scenario 6 inspecting `spec/http.md`, `spec/delivery.md`, and `docs/seo.md` (scenario)
- Existing HTML, Markdown, sitemap, and auth routes remain unchanged: existing controller and LiveView test suites run by `make ci` (existing)

## Proof size
Cucumber steps execute in Node, and no existing step or fixture dispatches `ElixirDropsWeb.Endpoint` requests inside an isolated `Ecto.Adapters.SQL.Sandbox` transaction, counts `:telemetry` Repo queries, or parses RSS XML with `:xmerl_scan` and HTML `<head>` with `Floki`. A small Elixir driver script (`features/steps/add-rss-feed-endpoint__driver/check.exs`) observes those behaviors directly against the real Phoenix endpoint without leaving database state behind.

## Feasibility
- none
