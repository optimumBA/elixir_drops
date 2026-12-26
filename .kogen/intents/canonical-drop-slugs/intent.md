# Add canonical slugs to Drop URLs

Slug: canonical-drop-slugs
Model: not applicable — redirects depend only on the stored short_id and slug and the request URL; no meaningful state.
Acceptance:
- .kogen/intents/canonical-drop-slugs/acceptance.feature
- features/steps/canonical-drop-slugs__run.js
- features/steps/canonical-drop-slugs__driver/drops_test.exs
- features/steps/canonical-drop-slugs__driver/migration_seed.exs
- features/steps/canonical-drop-slugs__driver/migration_check.exs

On `main` (`b3d0365aba001398f19d64a5449b576e314ecef6`, `b3d0365`) Drop URLs are bare `/d/:short_id`. Probes run as `MIX_ENV=test mix run --no-compile --no-start -e ...` showed `:slug in ElixirDrops.Drops.Drop.__schema__(:fields)` => `false` and `Enum.any?(ElixirDropsWeb.Router.__routes__(), &(&1.path == "/d/:short_id/:slug"))` => `false`; `/d/:short_id` went straight to `Phoenix.LiveView.Plug` (`:show`).

Canonical Drop URLs move to `/d/:short_id/:slug`, with HTTP `301` from `/d/:short_id`. This supersedes earlier expectations (`shorten-public-profile-urls`, `drop-crawlability-metadata-and-markdown`, `root-markdown-canonical-header`) that `/d/:short_id` returns `200` or is canonical; those suites are not a blocker.

## Schema and migration

- `lib/elixir_drops/drops/drop.ex`, `priv/repo/migrations/`: add a non-null `slug` (`:string`) to `drops`, with no unique index; lookup stays on the unique immutable `:short_id`.
- A pure deterministic slug helper on `Drop`: NFD decompose and strip combining marks, lowercase ASCII `[a-z0-9]`, replace other runs with `-`, trim `-`, fallback `"drop"` if empty.
- `Drop.changeset/2` sets `slug` on create and whenever `title` changes or `slug` is blank.
- A reversible migration (like `20261219000000_add_short_id_to_users.exs`) adds nullable `slug`, backfills existing rows (about 200 Drops in production) with the same logic, then sets `null: false`.

## Routing and 301

- `lib/elixir_drops_web/router.ex`, a redirect controller or plug, `drop_live/show.ex`.
- Declare `get "/d/:id/code_snippet", CodeSnippetController, :index` BEFORE `live "/d/:short_id/:slug", DropLive.Show, :show` so snippet URLs never match as slugs.
- `GET /d/:short_id` returns `301` to `/d/:short_id/:slug`, preserving a non-empty query string, or `404` without redirect if unknown.
- `GET /d/:short_id/:slug` looks up strictly by `:short_id`: unknown returns `404`; a mismatched `:slug` returns `301` before LiveView mounts (a true `301`, not `302`, preserving the query string); a matching `:slug` renders `DropLive.Show` (`200`).
- In `DropLive.Show.handle_params/3`, live-session navigation to a stale `:slug` normalizes via `push_navigate(..., replace: true)`.

## Markdown

- `markdown_interceptor.ex`, `markdown_controller.ex`, `markdown_formatter.ex`.
- `GET /d/:short_id.md` keeps returning `200 text/markdown`, with `Link: <.../d/:short_id/:slug>; rel="canonical"`.
- `MarkdownController.show/2` stays DB-free on cache hits (cache `{slug, content}`) without breaking the `MarkdownCache.get_or_generate/3` tests.
- `Accept: text/markdown` negotiation moves from `["d", short_id]` to `["d", short_id, slug]`: `["d", short_id]` and mismatched slugs redirect with `301` (`404` if unknown); a matching slug returns `200 text/markdown` with the canonical `Link` header.
- `MarkdownFormatter.format_drop/1` emits `/d/:short_id/:slug` on its `URL:` line; `format_index/1` keeps linking to `.md`.

## Callers

Emit `/d/:short_id/:slug` instead of `/d/:short_id` from:
- `drop_live/show.ex` (`canonical_url`, `url`) and `drop_live/show.html.heex` (`current_url`)
- `structured_data.ex` (`url`, `mainEntityOfPage["@id"]`, also written `mainEntityOfPage.@id`)
- `sitemap.ex` (`<loc>`) and `feed_controller.ex` (`<link>`, `<guid>`)
- `newsletter.ex` and `newsletter/email.ex` (`weekly_digest_email` Drop URLs)
- `archive_html/index.html.heex`, `drop_components.ex` (card, copy and notification links), `profile_live/show.ex` and `.html.heex`, `user_drop_live/form_component.ex` (post-save redirect)
- the related-Drops list and the topic pages

`layouts/root.html.heex` keeps its alternate Markdown link at `/d/:short_id.md`.

## Unchanged

The `.kogen/project.yaml` protected files, `.kogen/intents/*`, `/d/:id/code_snippet`, `/drops/:short_id/edit`, `/u/:short_id`, `/archive`, `/feed.xml`, `/rss.xml`, `/d/:short_id.md`, and the immutable `short_id` lookup.

Completion also needs `:slug in ElixirDrops.Drops.Drop.__schema__(:fields)` to be `true`, `mix compile --warnings-as-errors` and `make ci` to pass on the final tree. The acceptance cases include `GET /d/:short_id/wrong-slug`, the HTML `<link rel="canonical">`, `CodeSnippetController` and `/sitemap.xml`.

## Decisions
- A Drop's canonical address is /d/:short_id/:slug; there is no unique index and lookup stays on unique immutable :short_id; GET /d/:short_id and a mismatched slug answer a true 301, not 302, preserving a non-empty query string, and an unknown :short_id answers 404 without redirect. (decision: D1, round 1) (evidence: lib/elixir_drops_web/router.ex; lib/elixir_drops/drops.ex) (source: request)
- Declare get "/d/:id/code_snippet", CodeSnippetController, :index BEFORE live "/d/:short_id/:slug", DropLive.Show, :show so snippet URLs never match as slugs, in Markdown negotiation too. (decision: D2, round 1) (evidence: lib/elixir_drops_web/router.ex; lib/elixir_drops_web/plugs/markdown_interceptor.ex) (source: request)
- The migration has explicit up and down, a version later than every existing migration, and backfills through the same slug helper before setting null: false. (decision: D3, round 1) (constraint: version greater than 20261226133318) (evidence: priv/repo/migrations/20261219000000_add_short_id_to_users.exs; priv/repo/migrations/20261226133318_add_tags_to_drops.exs) (source: request)
- The related-Drops list and topic pages are internal links too and emit /d/:short_id/:slug. (decision: D4, round 1) (evidence: lib/elixir_drops_web/live/drop_live/related_drops.ex; lib/elixir_drops_web/controllers/topic_html/show.html.heex) (source: request)
- Live navigation that normalizes a stale slug keeps the query string, so comment links still open their comment. (decision: D5, round 1) (evidence: lib/elixir_drops_web/live/drop_live/show.ex) (assumption: the query string is kept on live navigation as it is on HTTP redirects) (source: request)
- Current prose that names the Drop page address is updated in spec/http.md, spec/discovery.md, docs/seo.md and priv/static/llms.txt, where the Markdown short_id is the segment after /d/ and no longer the last part of the page address. (decision: D7, round 1) (evidence: spec/http.md; spec/discovery.md; docs/seo.md; priv/static/llms.txt) (source: request)
- Earlier acceptance drivers under features/steps that expect the bare Drop URL move to the slug URL with every other assertion unchanged, and nothing under .kogen/intents changes. (decision: D8, round 1) (evidence: features/steps/root-markdown-canonical-header__run.js; lib/elixir_drops_web/controllers/markdown_controller.ex) (assumption: earlier drivers already failing for unrelated reasons, such as older Markdown index canonicals or UUID profile URLs, stay so) (revises: D6 because the request calls that earlier suite no blocker, so no source line position is a requirement) (source: request)
- Listing work stays independent of the number of Drops: the sitemap and feed run no more queries for 100 Drops than for 10, since existing sitemap and feed checks already forbid query counts that grow with the number of Drops. (decision: D9, round 1) (evidence: features/steps/drop-tags-and-topic-pages__driver/topic_test.exs; features/steps/add-rss-feed-endpoint__steps.js) (source: request)

## Source comparison
- Schema, slug rule, changeset triggers and reversible backfill: request Need 1 and item 1; covered by the sections above and the first two scenarios.
- Redirects, 404, route order, live normalization, canonical and JSON-LD: Need 2 and items 2 and 3; covered by the third and fourth scenarios.
- Markdown: Need 3 and item 4; covered by the fifth scenario and, for `URL:` and `format_index/1`, the sixth.
- Callers: Need 4 and item 5; the related-Drops and topic links are added (D4).
- Superseded: `/d/:short_id` as a `200` canonical page.
- Item 6 is held by the configured checks.

## Tests
- Slug generation on create, title change and blank slug: features/steps/canonical-drop-slugs__driver/drops_test.exs (integration)
- Reversible migration with backfill and not-null: features/steps/canonical-drop-slugs__run.js (integration)
- 301, 404, canonical page, live normalization and snippet route: features/steps/canonical-drop-slugs__driver/drops_test.exs (scenario)
- Markdown canonical header, cache hit and negotiation: drops_test.exs, markdown_controller_test and markdown_formatter_test updated (integration)
- Sitemap, feed, structured data and digest URLs: sitemap_test, feed_controller_test, structured_data_test and the newsletter tests updated (integration)
- Page, profile, notification and redirect links: archive_controller_test, drop_components_test, drop_live/show_test, drop_live_test, user_drop_live_test, bookmark_live_test and every other test under test/ (including features/*) that visits or expects the bare URL, updated to the slug URL (scenario)
- Listing work does not grow with the number of Drops: drops_test.exs query counts for 10 and 100 Drops (integration)

## Proof size
The change crosses schema, migration, HTTP routing, LiveView navigation, Markdown and about ten link emitters, and each needs its own observation. A driver is needed because redirects with query strings, live redirects, cache-hit query counts, rendered links and the digest text are observable only through the application's own test tooling, and no binding of this Intent exists for them. The two migration scripts seed and read a private database, since a backfill can only be seen on rows that existed before the column.

## Feasibility
- none
