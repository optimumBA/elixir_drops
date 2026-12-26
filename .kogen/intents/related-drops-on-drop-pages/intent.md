# Add Related Drops section to Drop detail pages

Slug: related-drops-on-drop-pages
Model: not applicable — related Drops are a read-only deterministic query and page section with no state transitions
Acceptance:
- .kogen/intents/related-drops-on-drop-pages/acceptance.feature
- features/steps/related-drops-on-drop-pages__run.js
- features/steps/related-drops-on-drop-pages__driver/related_drops_test.exs
- features/steps/related-drops-on-drop-pages__driver/browser_test.exs

Add a deterministic, server-computed Related Drops section on Drop detail pages (`/d/:short_id`) so readers can move naturally from one tip to genuinely relevant Drops without weak filler.

Baseline on `main` (`b3d0365`): `ElixirDrops.Drops` has no `list_related_drops/2` query (`function_exported?(ElixirDrops.Drops, :list_related_drops, 2)` returns `false`), `DropLive.Show` assigns no `@related_drops`, and Drop detail pages show no links to related Drops. Nothing is removed or replaced.

## Required changes

1. Related Drops query (`ElixirDrops.Drops.list_related_drops(drop, limit \\ 3)`):
   - Exclude `drop.id` itself.
   - Include only published Drops (`screenshot_status in [:completed, :skipped]`, preloading `:user`).
   - Match only genuinely related candidates: Drops sharing at least one tag (`drop.tags && candidate.tags` via array overlap) OR matching a `plainto_tsquery('english', ...)` / `websearch_to_tsquery` query built cleanly from `drop.title` + `drop.tags` against `search_vector`.
   - Order deterministically: shared tag overlap count DESC, PostgreSQL lexical relevance (`ts_rank`) DESC, `inserted_at` DESC, `id` DESC.
   - Return at most `limit` (default 3) matches. Never pad remaining slots with unrelated recent/popular Drops when 0, 1, or 2 Drops match.
   - No AI/LLM calls, no background job latency, and no unauthenticated write side effects.
2. Drop detail page (`ElixirDropsWeb.DropLive.Show` & `show.html.heex` / `DropComponents`):
   - Assign `@related_drops` in `assign_drop/3` using `Drops.list_related_drops(drop, 3)`.
   - When `@related_drops != []`, render a `<section id="related-drops">` (between the Drop body / copy prompt and the newsletter subscribe / comment sections) titled `"Related Drops"`, showing each Drop's title as a plain `<a href={~p"/d/#{related.short_id}"}>` link plus short plain-text summary (reusing existing preview text logic) and author username.
   - Omit `#related-drops` completely when `@related_drops == []`.
3. Update `spec/discovery.md` for the Related Drops query and detail-page section.

Put all new implementation tests in new test files (`test/elixir_drops/related_drops_test.exs` and `test/elixir_drops_web/live/drop_live/related_drops_test.exs`), verified by `mix test test/elixir_drops/related_drops_test.exs` and `mix test test/elixir_drops_web/live/drop_live/related_drops_test.exs`. The final tree passes `mix compile --warnings-as-errors` and `make ci`.

## Decisions
- Never pad remaining slots with unrelated recent/popular Drops when 0, 1, or 2 Drops match; return `[]` when zero Drops match. (source: request)
- No AI/LLM calls, no background job latency, and no unauthenticated write side effects. (source: request)
- Do not modify `.formatter.exs`, `.credo.exs`, `.sobelow-conf`, `.dialyzer_ignore.exs`, `.kogen/intents/*`, or existing tests in `test/elixir_drops_web/live/drop_live_test.exs`, `test/elixir_drops_web/live/user_drop_live_test.exs`, `test/elixir_drops_web/live/profile_live/show_test.exs`, `test/elixir_drops/drops_test.exs`, and `test/elixir_drops/integration/drops_feed_query_test.exs`. Put all new tests in new test files (`test/elixir_drops/related_drops_test.exs`, `test/elixir_drops_web/live/drop_live/related_drops_test.exs`). (source: request)
- Reuse DropComponents preview text extraction for related Drop summaries instead of adding a second Markdown stripper (decision: D1, round 1) (constraint: related summaries show plain text without raw Markdown syntax) (evidence: lib/elixir_drops_web/live/drop_components.ex; lib/elixir_drops_web/live/drop_live/show.html.heex) (source: request)
- Reuse the existing published definition (screenshot_status in [:completed, :skipped]) and search_vector/tags columns with no new database migration (decision: D2, round 1) (constraint: do not add a schema migration because tags and search_vector are already present and indexed) (evidence: lib/elixir_drops/drops.ex; lib/elixir_drops/drops/drop.ex; priv/repo/migrations/20261226133318_add_tags_to_drops.exs) (source: request)
- Document Related Drops behavior in spec/discovery.md alongside the implementation (decision: D3, round 1) (constraint: update spec/discovery.md without weakening existing scenarios or invariants) (evidence: spec/discovery.md) (source: request)

## Source comparison
- Need 1 (`ElixirDrops.Drops.list_related_drops(drop, limit \\ 3)`): Required change 1; acceptance scenarios covering exclusion/published filtering/preloading, deterministic ranking and limit, no-filler empty/partial results, and constant query count.
- Need 2 (`ElixirDropsWeb.DropLive.Show`, `show.html.heex`, `DropComponents`, `#related-drops`, `<a href="/d/:related_short_id">`): Required change 2; acceptance scenarios covering `GET /d/:short_id` HTML rendering/placement/omission and the Playwright reader journey from `/`.
- Guardrails: Decisions.
- Acceptance 1: verified by `mix test test/elixir_drops/related_drops_test.exs` (written by Build) and acceptance scenarios 1–3.
- Acceptance 2: verified by `mix test test/elixir_drops_web/live/drop_live/related_drops_test.exs` (written by Build) and acceptance scenarios 4–5.
- Acceptance 3: `mix compile --warnings-as-errors` and `make ci` are run by the configured checks `compile` and `make-ci`.

## Proof size
The repository has no Cucumber steps for Related Drops. The driver files are ExUnit tests (`related_drops_test.exs` and `browser_test.exs`) because only the project's own PostgreSQL database, Phoenix endpoint, telemetry instrumentation and Playwright tooling can observe `list_related_drops/2` ranking, query counts, server-rendered HTML placement and the reader navigation journey.

## Tests
- `Drops.list_related_drops/2` excludes self and unpublished Drops and preloads `:user` without write side effects: add test/elixir_drops/related_drops_test.exs (integration)
- `Drops.list_related_drops/2` ranks shared-tag and lexical matches deterministically and enforces `limit`: test/elixir_drops/related_drops_test.exs (integration)
- `Drops.list_related_drops/2` returns `[]` or partial matches without unrelated filler: test/elixir_drops/related_drops_test.exs (integration)
- `GET /d/:short_id` renders `#related-drops` with `<a href="/d/:related_short_id">` links, plain-text summaries and author usernames when matches exist, and omits `#related-drops` when none match: add test/elixir_drops_web/live/drop_live/related_drops_test.exs (scenario)
- A reader navigates from the homepage to a Drop and follows a Related Drop link via keyboard: browser acceptance scenario (scenario)
- Related Drops query count does not grow with the number of Drops: test/elixir_drops/related_drops_test.exs (integration)
- The tree compiles without warnings and passes the project gate: configured checks compile and make-ci (existing)

## Feasibility
- none
