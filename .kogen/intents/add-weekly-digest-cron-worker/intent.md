# Add weekly digest Oban cron worker

Slug: add-weekly-digest-cron-worker
Model: .kogen/intents/add-weekly-digest-cron-worker/model.qnt invariants=InvNoDuplicatePerWeek,InvOnlyActiveReceive,InvNoSendWhenEmptyOrDisabled,InvSingleRecipientIsolation seed=42 samples=200 steps=50
Acceptance:
- .kogen/intents/add-weekly-digest-cron-worker/acceptance.feature
- features/steps/add-weekly-digest-cron-worker__digest.js
- features/steps/add-weekly-digest-cron-worker__driver/check.exs

Building on `add-newsletter-subscription-and-resend`, add `ElixirDrops.Workers.WeeklyDigestWorker` (Oban worker) scheduled via `Oban.Plugins.Cron` in `config/config.exs` to run Mondays at `09:00` UTC (`0 9 * * 1`) and deliver a weekly digest of recent Drops to `active` newsletter subscribers.

- Register `ElixirDrops.Workers.WeeklyDigestWorker` with `Oban.Plugins.Cron` in `config/config.exs` at `0 9 * * 1` UTC.
- Query Drops inserted in the past 7 days. If zero Drops exist in the past 7 days, send nothing and return `:ok` without error.
- If newsletter sending is disabled (no `RESEND_API_KEY` in `:prod`), send nothing and return `:ok` without error.
- Send one separate message per `active` subscriber (never `pending` or `unsubscribed`), from `ElixirDrops <drops@elixirdrops.net>`. Each message contains only that subscriber's address in `to`, never any other recipient, includes their `/unsubscribe/:token` link in the body, and sets a `List-Unsubscribe` header pointing to their `/unsubscribe/:token` URL.
- Guarantee idempotency per week: a retried or repeated run for the same ISO week does not mail any subscriber twice (track per-subscriber or per-week delivery state via a reversible migration/column or unique delivery log table; ensure `priv/repo/sanitize_prod_data.exs` deletion of `newsletter_subscribers` continues to work cleanly).
- Fixed copy:
  - Subject: `ElixirDrops weekly digest`
  - Intro: `Here are the ElixirDrops published in the past 7 days:`
  - Footer: `Unsubscribe: <unsubscribe_url>`
- Update `spec/delivery.md` with the weekly digest schedule, delivery rules, and idempotency guarantee.
- Add `mix test` coverage for `WeeklyDigestWorker` (including partial/retry idempotency, single-recipient isolation, disabled mode, and empty week).
- Zero secrets committed to this public repository. Do not modify `.formatter.exs`, `.credo.exs`, `.sobelow-conf`, or `.dialyzer_ignore.exs`.

## Decisions
- Schedule ElixirDrops.Workers.WeeklyDigestWorker in config/config.exs via Oban.Plugins.Cron to run Mondays at 09:00 UTC (0 9 * * 1) (decision: D1, round 1) (constraint: Oban.Plugins.Cron uses UTC (Etc/UTC) with crontab entry 0 9 * * 1 for ElixirDrops.Workers.WeeklyDigestWorker) (constraint: Do not modify .formatter.exs, .credo.exs, .sobelow-conf, or .dialyzer_ignore.exs) (evidence: config/config.exs; config/test.exs; lib/elixir_drops/workers/sitemap_generator_worker.ex) (source: request)
- Send one separate weekly digest email per active subscriber only (never pending or unsubscribed), from ElixirDrops <drops@elixirdrops.net>, where each message contains only that subscriber's address in to, never any other recipient, includes Drops inserted in the past 7 days, fixed copy, that subscriber's /unsubscribe/:token link in the body, and a List-Unsubscribe header pointing to their /unsubscribe/:token URL (decision: D2, round 1) (constraint: Fixed copy uses Subject: ElixirDrops weekly digest, Intro: Here are the ElixirDrops published in the past 7 days:, and Footer: Unsubscribe: <unsubscribe_url>) (constraint: Never send to pending or unsubscribed subscribers and never include any other recipient in to, cc, or bcc) (evidence: lib/elixir_drops/newsletter.ex; lib/elixir_drops/newsletter/email.ex; lib/elixir_drops/newsletter/newsletter_subscriber.ex; lib/elixir_drops/drops/drop.ex; lib/elixir_drops/sitemap.ex) (source: request)
- Guarantee idempotency per week so that a retried or repeated run for the same ISO week does not mail any subscriber twice, tracking per-subscriber or per-week delivery state via a reversible migration/column or unique delivery log table (decision: D3, round 1) (constraint: A retried or repeated run for the same ISO week sends zero duplicate emails to already-mailed subscribers while still delivering to unmailed active subscribers) (constraint: The schema change is reversible via mix ecto.rollback and does not break priv/repo/sanitize_prod_data.exs deletion of newsletter_subscribers) (evidence: priv/repo/migrations/20261226084533_create_newsletter_subscribers.exs; priv/repo/sanitize_prod_data.exs) (source: request)
- Return :ok and send zero emails when zero Drops were inserted in the past 7 days or when newsletter sending is disabled (no RESEND_API_KEY in :prod), without error and with zero secrets committed (decision: D4, round 1) (constraint: Zero secrets committed to the repository) (evidence: config/runtime.exs; lib/elixir_drops/newsletter.ex) (source: request)
- Update spec/delivery.md with the weekly digest schedule, delivery rules, and idempotency guarantee, and add mix test coverage for WeeklyDigestWorker (decision: D5, round 1) (constraint: WeeklyDigestWorker tests cover partial/retry idempotency, single-recipient isolation, disabled mode, and empty week) (evidence: spec/delivery.md; test/elixir_drops/workers/sitemap_generator_worker_test.exs; test/support/data_case.ex) (source: request)

## Source comparison
- `ElixirDrops.Workers.WeeklyDigestWorker` registered via `Oban.Plugins.Cron` in `config/config.exs` at `0 9 * * 1` (`09:00` UTC): addressed in D1, `acceptance.feature` scenario 1, and `## Tests`.
- Past-7-days Drop query, one isolated email per `active` subscriber only (never `pending` or `unsubscribed`), sender `ElixirDrops <drops@elixirdrops.net>`, single `to` recipient, `/unsubscribe/:token` link in body, `List-Unsubscribe` header, and fixed copy (`ElixirDrops weekly digest`, `Here are the ElixirDrops published in the past 7 days:`, `Unsubscribe: <unsubscribe_url>`): addressed in D2, `model.qnt`, `acceptance.feature` scenario 2, and `## Tests`.
- Per-ISO-week idempotency for repeated or retried runs via a reversible migration/column or unique delivery log table: addressed in D3, `model.qnt`, `acceptance.feature` scenario 3, and `## Tests`.
- Empty 7-day window and disabled sending (no `RESEND_API_KEY` in `:prod`) returning `:ok` with zero emails sent, and zero secrets committed: addressed in D4, `model.qnt`, `acceptance.feature` scenario 4, and `## Tests`.
- `spec/delivery.md` update, `mix test` coverage for `WeeklyDigestWorker`, and untouched `.formatter.exs`, `.credo.exs`, `.sobelow-conf`, `.dialyzer_ignore.exs`: addressed in D1, D5, `acceptance.feature` scenario 5, and `## Tests`.

## Tests
- Oban.Plugins.Cron schedules ElixirDrops.Workers.WeeklyDigestWorker at 0 9 * * 1 UTC in config/config.exs: config assertion in WeeklyDigestWorkerTest and acceptance scenario 1 (integration)
- Weekly digest sends isolated emails with fixed copy, recent Drops, /unsubscribe/:token link, and List-Unsubscribe header only to active subscribers: WeeklyDigestWorkerTest delivery and single-recipient isolation tests (integration)
- Retried or repeated runs for the same ISO week send zero duplicate emails and deliver to remaining unmailed active subscribers, with reversible migration: WeeklyDigestWorkerTest partial and retry idempotency tests (integration)
- Empty 7-day window and disabled newsletter mode (no RESEND_API_KEY) send zero emails and return :ok: WeeklyDigestWorkerTest empty week and disabled mode tests (integration)
- Behavioral delivery spec documents weekly digest schedule, delivery rules, and idempotency guarantee: acceptance scenario 5 inspecting spec/delivery.md (scenario)

## Proof size
Acceptance runs in Node.js Cucumber while `Config.Reader` evaluation of `config/config.exs`, Ecto migrations and rollback, Oban worker execution, and Swoosh test-adapter email capture execute inside the Elixir BEAM VM; no existing step library covers these surfaces, so one focused Elixir driver (`features/steps/add-weekly-digest-cron-worker__driver/check.exs`) executes the BEAM checks for scenarios 1 through 4 while the Node step file directly inspects `spec/delivery.md` for scenario 5.

## Feasibility
- none
