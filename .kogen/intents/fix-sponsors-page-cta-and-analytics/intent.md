# Offer email inquiries and pricing to sponsors

Slug: fix-sponsors-page-cta-and-analytics
Model: not applicable — the change edits static page copy and removes one controller assign, with no state
Acceptance:
- .kogen/intents/fix-sponsors-page-cta-and-analytics/acceptance.feature
- features/steps/fix-sponsors-page-cta-and-analytics__run.js
- features/steps/fix-sponsors-page-cta-and-analytics__driver/page_test.exs
- features/steps/fix-sponsors-page-cta-and-analytics__driver/journey_test.exs
- features/steps/fix-sponsors-page-cta-and-analytics__driver/coverage.exs

On `main` (`fed963a`), `lib/elixir_drops_web/controllers/sponsors_html/index.html.heex` sends sponsor inquiries to `https://x.com/optimumBA` (`Start an inquiry on X`), leaves pricing to that conversation and still shows the retired homepage `Sponsor Link` diagram. `lib/elixir_drops_web/controllers/sponsors_controller.ex` sets `assign(:skip_analytics, true)`, so `/sponsors` has no analytics script.

After the change `GET /sponsors`:

- offers a `mailto:almir@optimum.ba` link whose visible plain text is `almir@optimum.ba`, in place of the X DM link;
- lists the active placement tiers for the rotating Drop sidebar with up to `4` sponsors: `$200` for `30 days` or `$500` for `3 months`;
- no longer shows the `Sponsor Link` diagram, and keeps the detail banner diagram, the desktop sidebar diagram and the visitor protections;
- carries the analytics `<script>` tag from `lib/elixir_drops_web/components/layouts/root.html.heex` like other public pages.

The canonical `/sponsors` route and URL, the trailing-slash route behavior, the page title, the `lib/elixir_drops/sitemap.ex` entry and the single footer `Sponsorship` link in `lib/elixir_drops_web/components/layouts.ex` stay unchanged. Controller tests are added in `test/elixir_drops_web/controllers/sponsors_controller_test.exs`.

This change retires Intent elixirdrops-sponsors-page-20261121. Its checks asserted no digits or currency symbols (`features/steps/elixirdrops-sponsors-page-20261121__driver/page_test.exs`), no analytics, the `Sponsor Link` diagram and the X DM link (that file and `journey_test.exs` beside it).

This change retires .kogen/intents/elixirdrops-sponsors-page-20261121/intent.md.

This change retires .kogen/intents/elixirdrops-sponsors-page-20261121/acceptance.feature.

This change retires .kogen/intents/elixirdrops-sponsors-page-20261121/controls.json.

This change retires features/steps/elixirdrops-sponsors-page-20261121__run.js.

This change retires features/steps/elixirdrops-sponsors-page-20261121__driver/page_test.exs.

This change retires features/steps/elixirdrops-sponsors-page-20261121__driver/journey_test.exs.

## Decisions

- The whole earlier Intent elixirdrops-sponsors-page-20261121 is retired, file by file. Its behaviors that stay (footer link, canonical URL, trailing slash, sitemap entry, reaching the page from a Drop page) are checked again by this Intent. (decision: D1, round 1) (evidence: .kogen/intents/elixirdrops-sponsors-page-20261121/intent.md; features/steps/elixirdrops-sponsors-page-20261121__driver/page_test.exs; features/steps/elixirdrops-sponsors-page-20261121__driver/journey_test.exs) (source: request)
- The template drops the `Sponsor Link` figure, adds the tiers as page text (each price beside its period) with the rotating Drop sidebar and its limit of up to 4 sponsors, and replaces the sentences that send pricing and questions to an inquiry conversation with the email link. The two other figures, their captions and the four visitor protections keep their text. (decision: D3, round 1) (constraint: The words "rotating", "Drop sidebar" and "up to 4" appear in the page text) (evidence: lib/elixir_drops_web/controllers/sponsors_html/index.html.heex; lib/elixir_drops_web/live/drop_live/show.ex) (source: request)
- Prices are listed for the rotating Drop sidebar only; the detail banner keeps its diagram and gets no price. (decision: D4, round 1) (assumption: the two tiers in the request price the sidebar placement and no detail banner price is to be published) (source: request)
- Remove `assign(:skip_analytics, true)` from the controller so that analytics runs on `/sponsors` as on other public pages. The root layout's condition on that assign is then unread and may be deleted as unused; no check depends on it. (evidence: lib/elixir_drops_web/components/layouts/root.html.heex) (revises: D2 because D2 required deleting the layout condition, which the request does not ask for) (source: request)
- Coverage by the controller tests is judged by behavior: the test file passes on the real page and fails when a listed point of the served `/sponsors` page is broken. (decision: D7, round 2) (evidence: lib/elixir_drops_web/endpoint.ex) (revises: D5 because D5 required fixed strings in the test source, which the request does not ask for) (source: request)
- Remove `assign(:skip_analytics, true)` from the controller and also the `:if={!assigns[:skip_analytics]}` condition on the analytics script in the root layout, which nothing else sets. The script tag's other attributes do not change. (decision: D2, round 1) (evidence: lib/elixir_drops_web/controllers/sponsors_controller.ex; lib/elixir_drops_web/components/layouts/root.html.heex) (source: request)
- Coverage by the controller tests is judged by behavior: the test file passes on the real page and fails when a listed point of the served `/sponsors` page is broken. (decision: D6, round 1) (evidence: lib/elixir_drops_web/endpoint.ex) (revises: D5 because D5 required fixed strings in the test source, which the request does not ask for) (source: request)

## Source comparison

- Addressed: `mailto:almir@optimum.ba` link with visible `almir@optimum.ba`, replacing `https://x.com/optimumBA` and `Start an inquiry on X` (D3; first and third scenarios).
- Addressed: `$200` / `30 days`, `$500` / `3 months`, rotating Drop sidebar with up to `4` sponsors (D3, D4; first scenario).
- Addressed: `Sponsor Link` diagram removed; detail banner diagram, desktop sidebar diagram and visitor protections kept (first scenario).
- Addressed: `assign(:skip_analytics, true)` removed; `GET /sponsors` does not set `skip_analytics` and has the analytics `<script>` tag (D6; second scenario).
- Addressed: page title, canonical URL `url(~p"/sponsors")`, trailing slash, sitemap entry and single footer `Sponsorship` link unchanged (third scenario).
- Addressed: `mix test test/elixir_drops_web/controllers/sponsors_controller_test.exs` passes and covers the listed points (D7; fourth scenario).
- Superseded: every expectation of elixirdrops-sponsors-page-20261121 that forbids figures, currency symbols or analytics, or requires the `Sponsor Link` diagram or the X link (D1).

## Proof size

No existing step can request `/sponsors` or walk to it (each Intent has its own bindings), so one small ConnCase driver prints what the page serves and one browser driver walks from a Drop page; the expected values are in the feature. Whether the new controller tests cover the listed points can only be seen by breaking each point and running them, which `coverage.exs` does in memory, without writing a file.

## Tests

- The email link replaces the X DM link: `test/elixir_drops_web/controllers/sponsors_controller_test.exs` (integration)
- The placement tiers and the sidebar limit are listed: `test/elixir_drops_web/controllers/sponsors_controller_test.exs` (integration)
- The `Sponsor Link` and X copy is gone: `test/elixir_drops_web/controllers/sponsors_controller_test.exs` (integration)
- `/sponsors` carries the analytics script and does not set `skip_analytics`: `test/elixir_drops_web/controllers/sponsors_controller_test.exs` (integration)
- The canonical link and footer `Sponsorship` link stay: `test/elixir_drops_web/controllers/sponsors_controller_test.exs` (integration)
- Title, trailing slash, sitemap entry and the journey from a Drop page at narrow and wide widths: this Intent's acceptance scenario (scenario)

## One-time proofs

- X DM link and Sponsor Link copy gone from the template: `! grep -qF -e 'x.com/optimumBA' -e 'Start an inquiry on X' -e 'Sponsor Link' lib/elixir_drops_web/controllers/sponsors_html/index.html.heex`
- Analytics opt-out gone: `! grep -qF 'assign(:skip_analytics' lib/elixir_drops_web/controllers/sponsors_controller.ex`

## Feasibility

- none
