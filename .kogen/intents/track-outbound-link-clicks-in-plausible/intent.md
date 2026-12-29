# Track outbound link clicks in Plausible

Slug: track-outbound-link-clicks-in-plausible
Model: not applicable — static script URL change in the root layout with no state transitions
Acceptance:
- .kogen/intents/track-outbound-link-clicks-in-plausible/acceptance.feature
- features/steps/track-outbound-link-clicks-in-plausible__plausible.js

Switch the Plausible analytics script in `lib/elixir_drops_web/components/layouts/root.html.heex` from `https://plausible.io/js/script.js` to `https://plausible.io/js/script.outbound-links.js` so Plausible's Outbound Links feature tracks sponsor clicks. Keep `defer` and `data-domain={ElixirDropsWeb.Endpoint.host()}` so `grep -q 'https://plausible.io/js/script.outbound-links.js' lib/elixir_drops_web/components/layouts/root.html.heex` passes and the rendered homepage HTML includes `https://plausible.io/js/script.outbound-links.js` with `data-domain="elixirdrops.net"` when the endpoint host is `elixirdrops.net`. Remove the old `https://plausible.io/js/script.js` reference completely and update the existing analytics assertion in `test/elixir_drops_web/controllers/sponsors_controller_test.exs`.

## Decisions
- Replace the Plausible script URL https://plausible.io/js/script.js with https://plausible.io/js/script.outbound-links.js in lib/elixir_drops_web/components/layouts/root.html.heex while keeping defer and data-domain={ElixirDropsWeb.Endpoint.host()} so production renders data-domain="elixirdrops.net" when PHX_HOST is elixirdrops.net (decision: D1, round 1) (constraint: lib/elixir_drops_web/components/layouts/root.html.heex loads https://plausible.io/js/script.outbound-links.js and no longer references https://plausible.io/js/script.js) (constraint: Keep data-domain={ElixirDropsWeb.Endpoint.host()} so rendered homepage HTML emits data-domain="elixirdrops.net" when the endpoint host is elixirdrops.net) (evidence: lib/elixir_drops_web/components/layouts/root.html.heex; config/runtime.exs; config/test.exs) (source: request)
- Update the existing analytics script selector in test/elixir_drops_web/controllers/sponsors_controller_test.exs to https://plausible.io/js/script.outbound-links.js and add a homepage layout test asserting the script URL and data-domain (decision: D2, round 1) (constraint: Update @analytics_script in test/elixir_drops_web/controllers/sponsors_controller_test.exs to match https://plausible.io/js/script.outbound-links.js) (evidence: test/elixir_drops_web/controllers/sponsors_controller_test.exs) (source: request)

## Source comparison
- Addressed: `lib/elixir_drops_web/components/layouts/root.html.heex` switches `https://plausible.io/js/script.js` to `https://plausible.io/js/script.outbound-links.js` (Decision D1; both scenarios in `acceptance.feature`).
- Addressed: `grep -q 'https://plausible.io/js/script.outbound-links.js' lib/elixir_drops_web/components/layouts/root.html.heex` passes and the old `https://plausible.io/js/script.js` URL is absent (Scenario `Root layout loads the Plausible outbound-links script`).
- Addressed: Rendered homepage HTML includes `https://plausible.io/js/script.outbound-links.js` with `data-domain="elixirdrops.net"` when the endpoint host is `elixirdrops.net` (Scenario `Rendered homepage HTML includes the Plausible outbound-links script for elixirdrops.net`).
- Addressed: Existing analytics test in `test/elixir_drops_web/controllers/sponsors_controller_test.exs` is updated from `https://plausible.io/js/script.js` to `https://plausible.io/js/script.outbound-links.js` (Decision D2; `## Tests`).

## Tests
- Root layout loads the Plausible outbound-links script with the configured endpoint host on public pages: update `@analytics_script` in `test/elixir_drops_web/controllers/sponsors_controller_test.exs` to assert the outbound-links script URL and `data-domain` (integration)
- Rendered homepage HTML includes the Plausible outbound-links script with `data-domain` matching the configured host: add a homepage test in `test/elixir_drops_web/live/drop_live/index_test.exs` asserting the rendered HTML head includes the outbound-links script and `data-domain` while excluding the old script URL (integration)

## Feasibility
- none
