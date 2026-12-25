# Point root Markdown canonical at the home page

Slug: root-markdown-canonical-header
Model: not applicable — the change sets a response header and has no state
Acceptance:
- .kogen/intents/root-markdown-canonical-header/acceptance.feature
- features/steps/root-markdown-canonical-header__run.js
- features/steps/root-markdown-canonical-header__driver/http_test.exs

`ElixirDropsWeb.MarkdownController.index/2` (`lib/elixir_drops_web/controllers/markdown_controller.ex:19`) sets `put_html_canonical(conn, url(~p"/archive"))`. So `GET /` with `Accept: text/markdown`, and `GET /index.md`, return `Link: <https://elixirdrops.net/archive>; rel="canonical"`. That contradicts the root HTML `<link rel="canonical" href="https://elixirdrops.net/">` (`lib/elixir_drops_web/live/drop_live/index.ex:29`).

After the change, line 19 is `put_html_canonical(conn, url(~p"/"))` and both requests name the home page. `MarkdownController.show/2` (`/d/:short_id.md`, which returns `<.../d/:short_id>; rel="canonical"`) and `ArchiveController` (`/archive`) keep their canonical headers. Response bodies, content types and caching do not change.

The interceptor currently serves Markdown for `/archive` through `index/2` too, so changing only line 19 would also move that canonical to `/`. It must stay `/archive`.

## Decisions
- `GET /` with `Accept: text/markdown` and `GET /index.md` answer with a `Link` canonical of `url(~p"/")`, the page the root HTML canonical link names, instead of `/archive`. (decision: D1, round 1) (evidence: lib/elixir_drops_web/controllers/markdown_controller.ex; lib/elixir_drops_web/live/drop_live/index.ex) (source: request)
- `GET /archive` with `Accept: text/markdown` keeps its `Link` canonical of `/archive`; the `/archive` HTML canonical link and the Drop Markdown canonical also stay as they are. (decision: D2, round 1) (evidence: lib/elixir_drops_web/plugs/markdown_interceptor.ex; lib/elixir_drops_web/controllers/archive_controller.ex; spec/http.md) (assumption: Markdown requested from /archive should keep naming /archive, not the home page) (source: request)
- The controller tests that pin the old header change with it: the index test asserts the exact root `Link` and no `/archive`, a new case covers negotiated `/`, and the archive test asserts the root canonical for `/index.md` and the `/archive` canonical for negotiated `/archive`. (decision: D4, round 1) (evidence: test/elixir_drops_web/controllers/markdown_controller_test.exs; test/elixir_drops_web/controllers/archive_controller_test.exs) (source: request)
- `spec/http.md`, `spec/delivery.md`, `docs/seo.md` and `quint/http.qnt` change to give `/index.md` the `/` canonical, and `spec/validation.json` is regenerated with `mise exec -- python3 scripts/check_quint.py --receipt spec/validation.json` without hand edits. (decision: D5, round 1) (evidence: spec/http.md; spec/delivery.md; docs/seo.md; quint/http.qnt; spec/verification.md; spec/validation.json) (source: request)
- `MarkdownController.index/2` calls `put_html_canonical(conn, url(~p"/"))` on line 19, and Markdown requested from `/archive` still answers with the `/archive` canonical; `show/2` and `ArchiveController` are not changed. (decision: D6, round 1) (evidence: lib/elixir_drops_web/plugs/markdown_interceptor.ex; lib/elixir_drops_web/controllers/markdown_controller.ex) (revises: D3 because D3 also fixed an internal mechanism that neither the request nor a tracked file asks for; only the responses and line 19 are required) (source: request)

## Source comparison
- Addressed: `ElixirDropsWeb.MarkdownController.index/2` at `lib/elixir_drops_web/controllers/markdown_controller.ex:19` replaces `put_html_canonical(conn, url(~p"/archive"))` with `put_html_canonical(conn, url(~p"/"))` (D1, D6).
- Addressed: `test/elixir_drops_web/controllers/markdown_controller_test.exs` (around line 115) asserts the canonical `Link` header points to `url(~p"/")` and does not contain `/archive` (D4).
- Addressed: `MarkdownController.show/2` and `ArchiveController` canonical headers are unchanged (D2, D6).
- Addressed: the request's `rg -n 'put_html_canonical\(conn, url\(~p"/"\)\)' lib/elixir_drops_web/controllers/markdown_controller.ex` matches line 19; it fails on `main` `f0c88500`. The acceptance checks the same line.
- Addressed: the request's `mix test test/elixir_drops_web/controllers/markdown_controller_test.exs` passes; the acceptance runs that file.
- Added: `test/elixir_drops_web/controllers/archive_controller_test.exs` also expects `/archive` on `/index.md`, so it changes too (D4).
- Added: the behaviour specification, its model and the SEO page state the old header (D5).

## Proof size
The existing tests request neither `/` nor `/archive` as Markdown, so a small ConnCase driver observes those responses. It also guards the Drop and HTML canonicals that stay.

## Tests
- `GET /index.md` names the home page as canonical: update "returns markdown index of all drops" in `test/elixir_drops_web/controllers/markdown_controller_test.exs` and the Markdown header assertion in `test/elixir_drops_web/controllers/archive_controller_test.exs` (regression)
- `GET /` as Markdown names the home page as canonical: add a case under `describe "index/2"` in `test/elixir_drops_web/controllers/markdown_controller_test.exs` (regression)
- `GET /archive` as Markdown still names `/archive`: add an assertion to the test in `test/elixir_drops_web/controllers/archive_controller_test.exs` (integration)
- The `/archive` HTML canonical link stays: `test/elixir_drops_web/controllers/archive_controller_test.exs` (existing)
- Drop Markdown keeps naming the Drop page: "returns markdown for existing drop" in `test/elixir_drops_web/controllers/markdown_controller_test.exs` (existing)
- The HTTP model gives `/index.md` the home canonical: update `markdownCanonicalTest` and the `indexMd` response in `quint/http.qnt` (unit)

## Feasibility
- A `make ci` run on the shaped files, which add nothing that `make ci` compiles or tests, failed under heavy host load in the existing timing-sensitive test "a dropped queued query returns the connection-error result" of `test/elixir_drops/drops_test.exs`; this Intent does not change that test.
