# Add WebSite JSON-LD structured data to homepage

Slug: describe-the-homepage-as-a-website
Model: not applicable — rendering static JSON-LD metadata on the homepage has no state transitions
Acceptance:
- .kogen/intents/describe-the-homepage-as-a-website/acceptance.feature
- features/steps/describe-the-homepage-as-a-website__steps.js
- features/steps/describe-the-homepage-as-a-website__helper/fetch_html.exs

Add a valid `<script type="application/ld+json">` block describing the `elixirdrops.net` homepage as a schema.org `WebSite` with `"@type": "WebSite"`, `"name": "ElixirDrops"`, and `"url": "https://elixirdrops.net/"` (along with `"@context": "https://schema.org"`). Render this structured data only on the homepage (`GET /`) so non-homepage routes such as `/archive` and Drop detail pages do not inherit it.

## Decisions
- Render the homepage WebSite JSON-LD block in DropLive.Index rather than the shared root layout so only the homepage emits it (decision: D1, round 1) (constraint: Other routes such as /archive and /d/:short_id/:slug must not inherit the homepage WebSite JSON-LD block) (evidence: lib/elixir_drops_web/router.ex; lib/elixir_drops_web/live/drop_live/index.html.heex; lib/elixir_drops_web/live/drop_live/show.html.heex; lib/elixir_drops_web/components/layouts/root.html.heex) (source: request)
- Generate the homepage WebSite JSON-LD payload in ElixirDrops.StructuredData with "@context": "https://schema.org", "@type": "WebSite", "name": "ElixirDrops", and "url": "https://elixirdrops.net/" (decision: D2, round 1) (constraint: Use the fixed canonical URL https://elixirdrops.net/ with trailing slash and @context https://schema.org matching existing StructuredData output) (evidence: lib/elixir_drops/structured_data.ex; test/elixir_drops/structured_data_test.exs) (source: request)

## Source comparison
- Addressed: rendered homepage HTML for `elixirdrops.net` includes `<script type="application/ld+json">` with valid JSON containing `"@type": "WebSite"`, `"name": "ElixirDrops"`, and `"url": "https://elixirdrops.net/"`, addressing the missing `application/ld+json` (`WebSite`) structured data observed by `curl -sL https://elixirdrops.net/ | grep -i 'application/ld+json'`.
- Omitted, conflicting, or superseded: none.

## Tests
- Homepage WebSite JSON-LD payload contains valid schema.org WebSite fields: add unit test in `test/elixir_drops/structured_data_test.exs` (unit)
- Rendered homepage HTML includes the WebSite `application/ld+json` script block: add LiveView test in `test/elixir_drops_web/live/drop_live_test.exs` under `describe "/"` (integration)
- Existing Drop Article JSON-LD and homepage rendering remain intact: existing tests in `test/elixir_drops/structured_data_test.exs` and `test/elixir_drops_web/live/drop_live_test.exs` (existing)

## Proof size
The acceptance runner is Node Cucumber (`@cucumber/cucumber`) and has no existing Elixir step to render a Phoenix route, so a small Elixir helper (`features/steps/describe-the-homepage-as-a-website__helper/fetch_html.exs`) dispatches HTTP GET requests through `ElixirDropsWeb.Endpoint` and parses `<script>` elements with `Floki`.

## Feasibility
- none
