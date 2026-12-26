# Add newsletter subscription and Resend mailer

Slug: add-newsletter-subscription-and-resend
Model: .kogen/intents/add-newsletter-subscription-and-resend/model.qnt invariants=InvValidStatus,InvUnsubscribedClearsTokens,InvRateLimits,InvDisabledStaysEmpty seed=42 samples=200 steps=50
Acceptance:
- .kogen/intents/add-newsletter-subscription-and-resend/acceptance.feature
- features/steps/add-newsletter-subscription-and-resend__newsletter.js
- features/steps/add-newsletter-subscription-and-resend__driver/check.exs

Add double-opt-in newsletter subscriptions and production Resend mailer configuration to `optimumBA/elixir_drops` (`main`, baseline `fed963a`) without committing any secrets.

- Create a reversible migration and schema for `newsletter_subscribers` with `email` (trimmed, lowercased, unique index), `status` (`"pending" | "active" | "unsubscribed"`, default `"pending"`), `confirm_token`, `confirm_token_expires_at`, `confirmation_sent_at`, `unsubscribe_token`, `confirmed_at`, `unsubscribed_at`, and timestamps. Both `mix ecto.migrate` and rollback must succeed cleanly.
- Add CSRF-protected `POST /subscribe` that returns the same response for new, `pending`, active, and `unsubscribed` addresses. Invalid emails are not persisted and return a validation error. An active subscriber stays active and receives zero emails. An `unsubscribed` address may re-request confirmation as `pending` with a fresh token. Rate-limit to at most 1 confirmation email per address per hour and 10 accepted requests per client IP per hour.
- Add `GET /subscribe/confirm/:token` and `GET /unsubscribe/:token` that render a page with one button and perform zero state changes (safe against link scanners). Only `POST /subscribe/confirm/:token` and `POST /unsubscribe/:token` mutate state. Only a `pending` subscriber with a non-expired confirmation token (<= 7 days) can be confirmed. Unsubscribing sets `unsubscribed` and clears `confirm_token` and `unsubscribe_token`. Unknown or expired tokens return a non-500 response without crashing.
- Render a compact zero-login `POST /subscribe` form on Drop pages (`/d/:short_id`) and `/archive` only when newsletter subscriptions are enabled. Keep GitHub OAuth (`/auth/*`) unchanged. Do not add a `/privacy` route.
- In `config/runtime.exs` inside `if config_env() == :prod`, configure `Swoosh.Adapters.Resend` (using the existing `Swoosh.ApiClient.Req` in `config/prod.exs`) when `RESEND_API_KEY` is set and non-empty, and mark subscriptions enabled. When `RESEND_API_KEY` is unset or empty, the app boots with no subscribe form rendered, `POST /subscribe` returns `404`, and nothing is sent. Leave `:dev` (`Swoosh.Adapters.Local` in `config/config.exs`) and `:test` (`Swoosh.Adapters.Test`) adapters untouched. Never commit any API key or secret.
- Sender: `ElixirDrops <drops@elixirdrops.net>`. Fixed copy:
  - Form label: `Email address`
  - Form button: `Subscribe`
  - Subscribe response: `If that email can be subscribed, check your inbox for a confirmation link.`
  - Confirmation subject: `Confirm your ElixirDrops weekly digest`
  - Confirmation body: `Click the link below to confirm your weekly ElixirDrops digest subscription: <confirm_url>`
  - Confirm page button: `Confirm subscription`
  - Confirm success: `Your ElixirDrops weekly digest subscription is confirmed.`
  - Unsubscribe page button: `Unsubscribe`
  - Unsubscribe success: `You have been unsubscribed from the ElixirDrops weekly digest.`
  - Invalid or expired token: `This link is invalid or has expired.`
- Update `priv/repo/sanitize_prod_data.exs` to delete all rows of `newsletter_subscribers`.
- Add `RESEND_API_KEY=` placeholder to `.env.prod.sample`.
- Update `spec/domain.md`, `spec/http.md`, and `spec/coverage.md` with the new table, rules, and routes.
- Do not modify `.formatter.exs`, `.credo.exs`, `.sobelow-conf`, or `.dialyzer_ignore.exs`.

## Decisions
- Store newsletter subscribers in newsletter_subscribers with binary_id primary key, trimmed lowercased unique email, status defaulting to pending, confirmation and unsubscribe token fields, confirmation_sent_at, confirmed_at, unsubscribed_at, and UTC timestamps, with a reversible migration (decision: D1, round 1) (constraint: Unique index enforces lowercased email uniqueness) (constraint: Migration supports clean mix ecto.migrate and rollback) (evidence: config/config.exs; priv/repo/migrations/20261123120000_create_bookmarks.exs; lib/elixir_drops/bookmarks/bookmark.ex) (source: request)
- Configure Swoosh.Adapters.Resend with existing Swoosh.ApiClient.Req inside if config_env() == :prod in config/runtime.exs only when RESEND_API_KEY is set and non-empty, leaving :dev (Swoosh.Adapters.Local) and :test (Swoosh.Adapters.Test) adapters untouched and committing zero secrets (decision: D2, round 1) (constraint: When RESEND_API_KEY is unset or empty in prod, the app boots with subscriptions disabled, renders no subscribe form, returns 404 on POST /subscribe, and sends nothing) (constraint: Never commit any API key or secret) (evidence: config/config.exs; config/prod.exs; config/runtime.exs; config/test.exs; config/dev.exs) (source: request)
- Enforce CSRF protection on POST /subscribe, return the same response for new, pending, active, and unsubscribed addresses, keep active subscribers active with zero emails sent, allow unsubscribed addresses to re-request confirmation as pending with a fresh token, reject invalid emails without persisting, and rate-limit to at most 1 confirmation email per address per hour and 10 accepted requests per client IP per hour (decision: D3, round 1) (constraint: Per-address limit is at most 1 confirmation email per hour) (constraint: Per-IP limit is at most 10 accepted requests per client IP per hour) (evidence: lib/elixir_drops_web/router.ex; lib/elixir_drops/application.ex) (source: request)
- Keep GET /subscribe/confirm/:token and GET /unsubscribe/:token strictly read-only with a single confirmation button, mutate state only on POST, confirm only pending subscribers within 7 days, clear confirm_token and unsubscribe_token on unsubscribe, and return a non-500 response for unknown or expired tokens (decision: D4, round 1) (constraint: GET requests never mutate subscriber state) (constraint: Unsubscribing clears both confirm_token and unsubscribe_token) (evidence: lib/elixir_drops_web/router.ex) (source: request)
- Render the compact zero-login POST /subscribe form on /d/:short_id and /archive only when newsletter subscriptions are enabled, keep /auth/* unchanged, and do not add a /privacy route (decision: D5, round 1) (constraint: Do not modify .formatter.exs, .credo.exs, .sobelow-conf, or .dialyzer_ignore.exs) (constraint: Subscriptions are enabled by default in :dev and :test so local development and test suites exercise the form and routes) (evidence: lib/elixir_drops_web/controllers/archive_html/index.html.heex; lib/elixir_drops_web/live/drop_live/show.html.heex; lib/elixir_drops_web/router.ex) (assumption: In :dev and :test, newsletter subscriptions default to enabled while :prod enables them only when RESEND_API_KEY is set and non-empty) (source: request)
- Delete all rows of newsletter_subscribers in priv/repo/sanitize_prod_data.exs, add RESEND_API_KEY= to .env.prod.sample, and document the new table, rules, and routes in spec/domain.md, spec/http.md, and spec/coverage.md (decision: D6, round 1) (evidence: priv/repo/sanitize_prod_data.exs; .env.prod.sample; spec/domain.md; spec/http.md; spec/coverage.md) (source: request)

## Source comparison
- Reversible `newsletter_subscribers` migration, schema fields (`email`, `status` with `"pending" | "active" | "unsubscribed"` default `"pending"`, `confirm_token`, `confirm_token_expires_at`, `confirmation_sent_at`, `unsubscribe_token`, `confirmed_at`, `unsubscribed_at`, timestamps), and `mix ecto.migrate`/rollback: addressed in D1, `acceptance.feature` scenario 1, and `## Tests`.
- `POST /subscribe` CSRF protection, uniform response across new/pending/active/unsubscribed, invalid email rejection, active zero-email rule, unsubscribed re-subscribe, and hourly per-address (1) and per-IP (10) rate limits: addressed in D3, `model.qnt`, `acceptance.feature` scenario 2, and `## Tests`.
- `GET`/`POST` `/subscribe/confirm/:token` and `/unsubscribe/:token` read-only GET safety, POST-only mutation, 7-day expiry, token clearing on unsubscribe, and non-500 unknown/expired handling: addressed in D4, `model.qnt`, `acceptance.feature` scenario 3, and `## Tests`.
- Enabled-only zero-login form on `/d/:short_id` and `/archive`, `config/runtime.exs` `if config_env() == :prod` `Swoosh.Adapters.Resend` with `Swoosh.ApiClient.Req` from `RESEND_API_KEY`, disabled boot/404/no-form/no-send behavior, `:dev` (`Swoosh.Adapters.Local`) and `:test` untouched, `/auth/*` unchanged, no `/privacy` route, sender `ElixirDrops <drops@elixirdrops.net>`, and all 10 fixed copy strings: addressed in D2, D5, `acceptance.feature` scenario 4, and `## Tests`.
- `priv/repo/sanitize_prod_data.exs` deletion of `newsletter_subscribers`, `RESEND_API_KEY=` in `.env.prod.sample`, updates to `spec/domain.md`, `spec/http.md`, `spec/coverage.md`, and untouched `.formatter.exs`, `.credo.exs`, `.sobelow-conf`, `.dialyzer_ignore.exs`: addressed in D5, D6, `acceptance.feature` scenario 5, and `## Tests`.
- Targeted `mix test` suites covering schema, rate limiting, GET-vs-POST safety, token expiry, disabled-key behavior, and `/auth/*` staying unchanged: addressed in `## Tests`.

## Tests
- Subscriber schema normalization, status validation, and unique lowercased email index: ElixirDrops.Newsletter.Subscriber schema unit and migration tests (unit)
- Subscribe lifecycle, active suppression, unsubscribed re-request, per-address and per-IP rate limits: ElixirDrops.Newsletter context and rate-limiter tests (integration)
- POST /subscribe CSRF protection, uniform response, invalid email rejection, GET-vs-POST confirm and unsubscribe safety, 7-day token expiry, token clearing on unsubscribe, and unknown or expired non-500 handling: ElixirDropsWeb.NewsletterController tests (integration)
- Drop page and archive page subscribe form rendering when enabled and hidden plus 404 on POST /subscribe when disabled: ArchiveControllerTest and DropLive.ShowTest additions plus runtime config tests (integration)
- GitHub OAuth /auth/* routes remain unchanged and /privacy is not added: existing GithubAuthControllerTest and router assertion (existing)
- Production sanitization script deletes all newsletter_subscribers rows: sanitization script integration test (integration)

## Proof size
Acceptance runs in Node.js Cucumber while Ecto migrations, Swoosh test-adapter email capture, `Config.Reader` evaluation of `config/runtime.exs`, and `Phoenix.ConnTest` CSRF/HTTP dispatch execute inside the Elixir BEAM VM; no existing step library covers these surfaces, so one focused Elixir driver (`features/steps/add-newsletter-subscription-and-resend__driver/check.exs`) executes the checks for the 5 scenarios.

## Feasibility
- none
