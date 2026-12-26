# Add topic tags and topic pages to Drops

Slug: drop-tags-and-topic-pages
Model: not applicable — tags are plain stored values and read-only pages with no state transitions
Acceptance:
- .kogen/intents/drop-tags-and-topic-pages/acceptance.feature
- features/steps/drop-tags-and-topic-pages__run.js
- features/steps/drop-tags-and-topic-pages__driver/normalize_test.exs
- features/steps/drop-tags-and-topic-pages__driver/storage_test.exs
- features/steps/drop-tags-and-topic-pages__driver/topic_test.exs
- features/steps/drop-tags-and-topic-pages__driver/browser_test.exs

Deliver author-controlled topic tags and public topic browsing: readers discover Drops by Elixir/Phoenix/OTP topic, authors organize Drops with existing or inline tags, full-text search matches tags, and crawlers discover active topics via `/sitemap.xml`.

Baseline on `main` (`b3d0365`): `:tags in ElixirDrops.Drops.Drop.__schema__(:fields)` is `false`, `Enum.any?(ElixirDropsWeb.Router.__routes__(), &(&1.path == "/tags/:tag"))` is `false`, `ElixirDropsWeb.Router` has no `/tags/:tag` route, `UserDropLive.FormComponent` has no tag editing, Drop pages have no topic links, `drops_search_vector_trigger` (the trigger running `update_drops_search_vector()`) indexes only `title` and `body`, and `ElixirDrops.Sitemap` lists no topic pages. Nothing is removed or replaced.

## Required changes

1. Schema and search migration. Add `tags` (`{:array, :string}`, default `[]`, NOT NULL, GIN index) to `drops`, so that `Drop.__schema__(:fields)` includes `:tags`. A new migration updates the `update_drops_search_vector()` trigger function to include `array_to_string(coalesce(new.tags, '{}'), ' ')` in `search_vector` with weight `'B'` and backfills `search_vector` on existing rows. `Drops.list_drops(%{search: "<tag>"}, 10)` finds Drops by tag.
2. `Drop.changeset/2` normalizes tags: trim whitespace, lowercase, replace spaces/underscores with `-`, reject invalid characters outside `[a-z0-9-]`, deduplicate preserving order, and enforce at most 5 tags per Drop (up to 40 chars each). Empty/whitespace tag entries are ignored. A rejection is a changeset error on `:tags`.
3. Author editor (`UserDropLive.FormComponent` on `/drops/new` and `/drops/:short_id/edit`): a manual tag editor (comma/Enter-separated or chip input + remove control) showing suggestions from existing published Drop tags while allowing inline new tags.
   - pressing Enter or typing a comma separates the typed tag and does not save the Drop;
   - each entered or already stored tag has a remove control;
   - removing every tag and saving stores `[]`;
   - the `Drop.changeset/2` error for `:tags` is shown in the form (translated as other form errors are) and nothing is saved; an invalid or sixth entry is not silently dropped.

   The wording and markup of the editor are the Build's choice. The acceptance finds them at run time in the existing editor form: the tags field is the visible text control that says it is about tags or topics (label, accessible name, placeholder, name or id), and a tag's remove control is the control that belongs to that tag and reads as removing it.
4. Drop pages (`DropComponents.drop/1`): when `drop.tags` is non-empty, render `<a href="/tags/#{tag}">` topic chips (on `/d/:short_id` this is `<a href="/tags/:tag">`), showing the tag name, with a normal link `rel` (no `nofollow`, `sponsored` or `ugc`) and keyboard-focusable, below the Drop header or body. Omit when empty.
5. Topic archive: `GET /tags/:tag` in `ElixirDropsWeb.TopicController` renders server-side HTML with `Layouts.app` listing published Drops (`screenshot_status in [:completed, :skipped]`, newest-first `inserted_at DESC, id DESC`) carrying `:tag`, a self-canonical `<link rel="canonical" href={url(~p"/tags/#{tag}")}>`, a clean title and meta description naming the tag, and links to `/d/:short_id`. It answers HTTP `200`, or `404` when no published Drop has that tag.
6. Sitemap (`ElixirDrops.Sitemap`): `Sitemap.generate_full/0` includes `<url><loc>...</loc></url>` for `/tags/:tag` once for each distinct tag present on published Drops and omits tags with zero published Drops.

Update `spec/http.md` (route table), `spec/domain.md`, `spec/discovery.md` and `docs/seo.md` for the new field, route, search input and sitemap entries.

The final tree passes `mix compile --warnings-as-errors` and `make ci`.

## Decisions
- No automatic AI/Jev classification or external API calls. (source: request)
- Do not modify `.formatter.exs`, `.credo.exs`, `.sobelow-conf`, `.dialyzer_ignore.exs`, `.kogen/intents/*`, or the existing tests `test/elixir_drops_web/live/drop_live_test.exs`, `test/elixir_drops_web/live/user_drop_live_test.exs`, `test/elixir_drops_web/live/profile_live/show_test.exs`, `test/elixir_drops/drops_test.exs` and `test/elixir_drops/integration/drops_feed_query_test.exs`; put all new tests in new test files. (source: request)
- Return HTTP `404` when no published Drop has that normalized tag; do not expose empty or pending/failed-only tag pages. (source: request)
- Enforce at most 5 tags per Drop, up to 40 chars each; empty/whitespace tag entries are ignored. (source: request)
- When `drop.tags` is empty the Drop page omits the topic chips. (source: request)
- Ship the column, GIN index, trigger function change and backfill in one new reversible migration; do not edit the earlier search migration. (decision: D1, round 1) (constraint: the migration rolls back cleanly because make ci runs ecto.rollback --all) (evidence: priv/repo/migrations/20250719101229_add_search_to_drops.exs; Makefile) (source: request)
- Suggestions, topic pages and sitemap topic entries all derive from the same published definition, screenshot status completed or skipped. (decision: D2, round 1) (evidence: lib/elixir_drops/drops.ex; lib/elixir_drops/drops/screenshot.ex) (source: request)
- Publication through screenshot completion keeps refreshing the sitemap through the existing sitemap worker, so no new job is added for topic entries. (decision: D3, round 1) (evidence: lib/elixir_drops/workers/screenshot_completion_worker.ex; lib/elixir_drops/workers/sitemap_generator_worker.ex) (source: request)

## Source comparison
- Need 1 (schema, normalization, search migration): Required changes 1 and 2; scenarios on tag lists, storage and search. Backfill on existing rows has no scenario: existing rows gain an empty tag list, so their search vector does not change observably.
- Need 2 (author editor, no AI classification): Required change 3; editor scenarios.
- Need 3 (Drop page chips): Required change 4; journey and edit scenarios.
- Need 4 (topic archive and 404): Required change 5; topic page and 404 scenarios.
- Need 5 (sitemap): Required change 6; sitemap scenario.
- Guardrails: Decisions.
- Acceptance 1: verified by `mix test test/elixir_drops/drop_tags_test.exs`. Acceptance 3: verified by `mix test test/elixir_drops_web/controllers/topic_controller_test.exs`. Both files are written by the Build.
- Acceptance 5: `mix compile --warnings-as-errors` and `make ci` are run by the configured checks.

## Proof size
The repository has no Cucumber steps for tags, topic pages or the sitemap. The driver files are ExUnit tests because only the project's own database, endpoint and Playwright tooling can observe stored tags, rendered pages and the editor journey. They run in a throwaway test database (`MIX_TEST_PARTITION`) so that the new migration is always applied from scratch.

## Tests
- Tags are normalized, deduplicated, limited, rejected and persisted on create and update: add test/elixir_drops/drop_tags_test.exs (integration)
- Full-text search matches tags: test/elixir_drops/drop_tags_test.exs (integration)
- Authors add, pick, keep, remove and clear tags and see tag errors: add test/elixir_drops_web/live/user_drop_live/tags_test.exs (scenario)
- Drop pages link each tag and omit the chips when there are none: test/elixir_drops_web/live/user_drop_live/tags_test.exs (scenario)
- Topic pages list published Drops newest first with self-canonical metadata and answer 404 otherwise: add test/elixir_drops_web/controllers/topic_controller_test.exs (integration)
- The sitemap lists each active topic and no other: add test/elixir_drops/sitemap_tags_test.exs (integration)
- Topic page and sitemap queries do not grow with the number of Drops: test/elixir_drops_web/controllers/topic_controller_test.exs (integration)
- The tree compiles without warnings and passes the project gate: configured checks compile and make-ci (existing)

## Feasibility
- none
