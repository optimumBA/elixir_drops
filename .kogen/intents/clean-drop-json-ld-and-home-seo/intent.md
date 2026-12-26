# Strip Markdown in JSON-LD and fix SEO defaults

Slug: clean-drop-json-ld-and-home-seo
Model: not applicable — pure string formatting and static default metadata with no state transitions
Acceptance:
- .kogen/intents/clean-drop-json-ld-and-home-seo/acceptance.feature
- features/steps/clean-drop-json-ld-and-home-seo__seo.js
- features/steps/clean-drop-json-ld-and-home-seo__driver/probe.exs

Clean up Drop JSON-LD `"description"` generation in `lib/elixir_drops/structured_data.ex` so `ElixirDrops.StructuredData.generate_drop_json_ld/1` strips Markdown syntax (headings such as `## Heading`, fenced code blocks, inline code backticks, images, and link URLs) via a cleanly shared plain-text Markdown stripping helper (reusing the same rules as `DropLive.Show.plain_text/1` and `FeedController.strip_markdown/1` rather than duplicating them), escapes script tags, and bounds `decoded["description"]` to at most 160 characters while keeping `"articleBody"` compatible with `test/elixir_drops/structured_data_test.exs` (`decoded["articleBody"] == drop.body` on short bodies).

Replace the placeholder defaults in `lib/elixir_drops_web/components/seo_meta_tags_component.ex` (`@default_title "Elixir Drops"` and `@default_description` `"Share Elixir tips and tricks with the community..."` with its `"..."` placeholder) with `"ElixirDrops"` and `"Short, focused tips for Elixir, Phoenix and OTP, with code examples and explanations."` (matching `FeedController` and `llms.txt`), so `ElixirDropsWeb.SeoMetaTagsComponent.seo_meta_tags/1` without `:title` or `:description` — including the homepage where `DropLive.Index` passes only `:canonical_url` — renders canonical `og:title="ElixirDrops"` and canonical `description`, `og:description`, and `twitter:description` instead of `content="Elixir Drops"` and `content="Share Elixir tips and tricks with the community..."`.

Do not modify `.formatter.exs`, `.credo.exs`, `.sobelow-conf`, `.dialyzer_ignore.exs`, `.kogen/intents/*`, `test/elixir_drops_web/live/drop_live_test.exs`, `test/elixir_drops_web/live/user_drop_live_test.exs`, `test/elixir_drops_web/live/profile_live/show_test.exs`, `test/elixir_drops/drops_test.exs`, or `test/elixir_drops/integration/drops_feed_query_test.exs`. Place the new JSON-LD description regression test in `test/elixir_drops/structured_data_description_test.exs`.

## Decisions
- Strip Markdown to plain text for Drop JSON-LD "description" using a shared plain-text Markdown helper reused across StructuredData and existing strip_markdown/plain_text callers, then escape script tags and bound to at most 160 characters. (decision: D1, round 1) (constraint: Keep "articleBody" behavior compatible with existing structured_data_test.exs and drop_live_test.exs assertions) (constraint: Bound decoded["description"] to <= 160 characters after script-tag escaping) (evidence: lib/elixir_drops/structured_data.ex; lib/elixir_drops_web/controllers/feed_controller.ex; lib/elixir_drops_web/live/drop_live/show.ex; test/elixir_drops/structured_data_test.exs; test/elixir_drops_web/live/drop_live_test.exs) (source: request)
- Update SeoMetaTagsComponent @default_title to "ElixirDrops" and @default_description to "Short, focused tips for Elixir, Phoenix and OTP, with code examples and explanations." so pages omitting :title and :description such as DropLive.Index render canonical copy. (decision: D2, round 1) (constraint: Do not modify protected config files or the guarded existing LiveView and context test files) (evidence: lib/elixir_drops_web/components/seo_meta_tags_component.ex; lib/elixir_drops_web/live/drop_live/index.ex; lib/elixir_drops_web/controllers/feed_controller.ex; priv/static/llms.txt; test/elixir_drops_web/components/seo_meta_tags_component_test.exs) (source: request)

## Source comparison
- Baseline problem on `main` (`b3d0365`): `StructuredData.generate_drop_json_ld/1` slices raw `drop.body` directly into `"description"` (emitting `"## Heading\n\nUse \`Enum.chunk_by/2\` with [docs](https://hexdocs.pm/elixir)..."`); addressed by Decision D1 and Scenario 1–2.
- Plain-text Markdown stripping shared with `DropLive.Show.plain_text/1` and `FeedController.strip_markdown/1`, preserving script escaping, <= 160 char length, and `"articleBody"` compatibility (`decoded["articleBody"] == drop.body`): addressed by Decision D1, Scenarios 1–2, and `mix test test/elixir_drops/structured_data_test.exs test/elixir_drops/structured_data_description_test.exs`.
- Canonical `ElixirDropsWeb.SeoMetaTagsComponent` defaults (`@default_title` -> `"ElixirDrops"`, `@default_description` -> `"Short, focused tips for Elixir, Phoenix and OTP, with code examples and explanations."` matching `FeedController` and `llms.txt`): addressed by Decision D2, Scenario 3, and `mix test test/elixir_drops_web/components/seo_meta_tags_component_test.exs`.
- Guardrails excluding `.formatter.exs`, `.credo.exs`, `.sobelow-conf`, `.dialyzer_ignore.exs`, `.kogen/intents/*`, and the five named existing test files, plus final `mix compile --warnings-as-errors` and `make ci` gates: preserved in Decision D2, prose, and configured project checks.

## Proof size
The acceptance runner is Node.js Cucumber and cannot invoke Elixir modules in-process. A single minimal Elixir helper (`features/steps/clean-drop-json-ld-and-home-seo__driver/probe.exs`) run via `mix run` calls `ElixirDrops.StructuredData.generate_drop_json_ld/1` and renders `ElixirDropsWeb.SeoMetaTagsComponent.seo_meta_tags/1` directly, parsing the rendered HTML meta tags with `Floki`.

## Tests
- Drop JSON-LD description strips Markdown headings, code fences, inline code, images, and link URLs while escaping script tags and staying within 160 characters: add `test/elixir_drops/structured_data_description_test.exs` (regression)
- Drop JSON-LD preserves `"articleBody"` and existing schema fields: keep `test/elixir_drops/structured_data_test.exs` passing (existing)
- Default SEO meta tags render canonical `og:title`, `description`, `og:description`, and `twitter:description` values: update `test/elixir_drops_web/components/seo_meta_tags_component_test.exs` (unit)

## Feasibility
- none
