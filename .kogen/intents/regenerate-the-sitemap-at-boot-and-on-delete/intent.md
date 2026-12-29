# Regenerate the sitemap at boot and on delete

Slug: regenerate-the-sitemap-at-boot-and-on-delete
Model: not applicable — the request is the whole contract
Acceptance:

## Feasibility

- none

## Source comparison

- addressed: the request below is the whole contract, quoted unchanged.

## Request

### regenerate-the-sitemap-at-boot-and-on-delete

Problem
`ElixirDrops.Application.start/2` (`lib/elixir_drops/application.ex`) does not trigger sitemap regeneration on app boot, so a release deploy with URL/slug format changes does not automatically refresh `priv/static/sitemap.xml`. Currently `SitemapGeneratorWorker` is only enqueued on drop form save (`lib/elixir_drops_web/live/user_drop_live/form_component.ex:246-250`), screenshot completion (`lib/elixir_drops/workers/screenshot_completion_worker.ex:65-69`), and the manual release task `ElixirDrops.Release.generate_sitemap/0` (`lib/elixir_drops/release.ex:60-66`).

Need
Regenerate `priv/static/sitemap.xml` (via `ElixirDrops.Sitemap.generate_full/0` / `SitemapGeneratorWorker`) on:
1. **App boot**: non-blocking startup task/GenServer/worker under `ElixirDrops.Application` (parent node) so boot is not slowed or crashed if the DB is briefly busy, regenerating all canonical drop URLs cleanly.
2. **Drop submission/change**: create, update, and delete — preserving existing form/screenshot triggers and ensuring delete also triggers sitemap regeneration.

Acceptance
- `mix test test/elixir_drops/sitemap_test.exs test/elixir_drops/workers/sitemap_generator_worker_test.exs` passes.
- `ElixirDrops.Application` starts a non-blocking boot sitemap trigger (verified by unit/integration test) that regenerates `priv/static/sitemap.xml` without crashing boot if DB/Repo is temporarily unavailable.
- Drop create, update, and delete all enqueue `ElixirDrops.Workers.SitemapGeneratorWorker` (or regenerate the sitemap).
