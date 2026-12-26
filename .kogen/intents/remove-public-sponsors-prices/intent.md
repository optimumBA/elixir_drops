# Remove public prices from the sponsors page

Slug: remove-public-sponsors-prices
Model: not applicable — the change removes static price copy from one template and updates its controller test, with no state
Acceptance:
- .kogen/intents/remove-public-sponsors-prices/acceptance.feature
- features/steps/remove-public-sponsors-prices__run.js
- features/steps/remove-public-sponsors-prices__driver/page_test.exs
- features/steps/remove-public-sponsors-prices__driver/coverage.exs

Earlier Intent `fix-sponsors-page-cta-and-analytics` landed as `bb5b3779` on `optimumBA/elixir_drops` `main` and published private pricing on `/sponsors`: `lib/elixir_drops_web/controllers/sponsors_html/index.html.heex` renders a `Placement tiers` list with `$200 for 30 days` and `$500 for 3 months`, and `test/elixir_drops_web/controllers/sponsors_controller_test.exs` asserts those two price strings. Sponsor prices must stay private.

After this change:

- `lib/elixir_drops_web/controllers/sponsors_html/index.html.heex` removes the `$200 for 30 days` and `$500 for 3 months` list items and renames the `Placement tiers` heading cleanly so it does not imply public pricing tiers, ensuring `GET /sponsors` contains neither `$200` nor `$500` nor `$`.
- `GET /sponsors` keeps the statement that the rotating desktop sidebar is shared by `up to 4 sponsors`, keeps the `mailto:almir@optimum.ba` link and visible plain-text `almir@optimum.ba`, keeps analytics enabled (does not re-add `skip_analytics` and still renders the analytics `<script>` tag), keeps the canonical `/sponsors` URL, sitemap entry, and footer `Sponsorship` link unchanged, and still excludes `Sponsor Link`, `x.com/optimumBA`, and `Start an inquiry on X`.
- `test/elixir_drops_web/controllers/sponsors_controller_test.exs` replaces the `$200 for 30 days` and `$500 for 3 months` assertions with assertions that `/sponsors` contains neither `$200` nor `$500` nor `$`, while still checking `mailto:almir@optimum.ba`, analytics `<script>` presence, removed `Sponsor Link` and X inquiry, canonical URL, footer `Sponsorship` link, and `up to 4 sponsors` on the rotating desktop sidebar, so `mix test test/elixir_drops_web/controllers/sponsors_controller_test.exs` passes.
- `.formatter.exs`, `.credo.exs`, `.sobelow-conf`, and `.dialyzer_ignore.exs` are not modified.

## Decisions

- Remove the "$200 for 30 days" and "$500 for 3 months" list items from lib/elixir_drops_web/controllers/sponsors_html/index.html.heex and rename the "Placement tiers" heading so GET /sponsors renders no prices or "$" currency figures while keeping the rotating Drop sidebar statement with "up to 4 sponsors". (decision: D1, round 1) (constraint: GET /sponsors contains neither "$200" nor "$500" nor "$") (evidence: lib/elixir_drops_web/controllers/sponsors_html/index.html.heex; lib/elixir_drops_web/components/layouts/root.html.heex) (source: request)
- Keep the mailto:almir@optimum.ba link with visible almir@optimum.ba, the analytics <script> tag with skip_analytics unset, the canonical /sponsors URL, the sitemap entry, and the footer Sponsorship link, and keep Sponsor Link, x.com/optimumBA, and Start an inquiry on X absent. (decision: D2, round 1) (evidence: lib/elixir_drops_web/controllers/sponsors_controller.ex; lib/elixir_drops_web/controllers/sponsors_html/index.html.heex; lib/elixir_drops_web/components/layouts/root.html.heex) (source: request)
- Update test/elixir_drops_web/controllers/sponsors_controller_test.exs to replace the price assertions with assertions that /sponsors contains neither "$200" nor "$500" nor "$", while keeping all existing assertions on email inquiry, analytics, removed copy, canonical URL, footer link, and the rotating sidebar limit. (decision: D3, round 1) (evidence: test/elixir_drops_web/controllers/sponsors_controller_test.exs) (source: request)
- Update the price assertions in earlier Intent fix-sponsors-page-cta-and-analytics while keeping all of its non-price assertions strictly intact. (decision: D4, round 1) (evidence: .kogen/intents/fix-sponsors-page-cta-and-analytics/acceptance.feature; features/steps/fix-sponsors-page-cta-and-analytics__run.js) (source: request)

## Source comparison

- Addressed: remove `$200 for 30 days` and `$500 for 3 months` from `lib/elixir_drops_web/controllers/sponsors_html/index.html.heex` and rename `Placement tiers` so `GET /sponsors` contains neither `$200` nor `$500` nor `$` (D1; first scenario).
- Addressed: keep `up to 4 sponsors` rotating sidebar copy, `mailto:almir@optimum.ba` and visible `almir@optimum.ba`, analytics `<script>` with `skip_analytics` unset, canonical `/sponsors` URL, sitemap entry, footer `Sponsorship` link, and exclusion of `Sponsor Link`, `x.com/optimumBA`, and `Start an inquiry on X` (D1, D2; first scenario).
- Addressed: update `test/elixir_drops_web/controllers/sponsors_controller_test.exs` so `mix test test/elixir_drops_web/controllers/sponsors_controller_test.exs` passes and rejects `$200`, `$500`, `$` and regressions on all kept points (D3; second scenario).
- Preserved: `.formatter.exs`, `.credo.exs`, `.sobelow-conf`, and `.dialyzer_ignore.exs` remain untouched (protection contract).
- Superseded: the public price assertions in earlier Intent `fix-sponsors-page-cta-and-analytics` (`bb5b3779` on `optimumBA/elixir_drops` `main`) are updated via `protected-changes.json` while keeping all non-price assertions intact (D4).

## Proof size

Each Intent defines its own step bindings, so one small `ConnCase` driver (`page_test.exs`) observes `GET /sponsors`, `/archive`, and the generated sitemap, while `coverage.exs` runs `test/elixir_drops_web/controllers/sponsors_controller_test.exs` against the real and fault-injected responses in memory without writing files.

## Tests

- `GET /sponsors` omits `$200`, `$500` and `$` while keeping the rotating sidebar limit of `up to 4 sponsors`: `test/elixir_drops_web/controllers/sponsors_controller_test.exs` (integration)
- `GET /sponsors` keeps `mailto:almir@optimum.ba`, visible `almir@optimum.ba`, analytics `<script>` with `skip_analytics` unset, canonical URL, footer `Sponsorship` link, and excludes `Sponsor Link`, `x.com/optimumBA` and `Start an inquiry on X`: `test/elixir_drops_web/controllers/sponsors_controller_test.exs` (integration)
- Sitemap entry for `/sponsors` stays unchanged: this Intent's acceptance scenario (scenario)

## One-time proofs

- Public price list items gone from the sponsors template: `! grep -qF -e '$200 for 30 days' -e '$500 for 3 months' -e '$' lib/elixir_drops_web/controllers/sponsors_html/index.html.heex`

## Feasibility

- none
