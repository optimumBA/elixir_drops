Feature: Weekly digest Oban cron worker
  This feature verifies Oban cron scheduling for WeeklyDigestWorker, isolated
  active-only weekly digest delivery, per-ISO-week idempotency and migration
  reversibility, empty-week and disabled-mode no-op behavior, and delivery
  specification documentation.

  Scenario: Oban cron schedules WeeklyDigestWorker Mondays at 09:00 UTC
    Given add-weekly-digest-cron-worker: the application configuration is available
    When add-weekly-digest-cron-worker: the Oban cron configuration is inspected
    Then add-weekly-digest-cron-worker: Oban.Plugins.Cron schedules ElixirDrops.Workers.WeeklyDigestWorker at 0 9 * * 1 UTC

  Scenario: Weekly digest sends isolated emails only to active subscribers
    Given add-weekly-digest-cron-worker: the test database is ready
    When add-weekly-digest-cron-worker: the weekly digest runs with active, pending, and unsubscribed subscribers and recent and older Drops
    Then add-weekly-digest-cron-worker: only active subscribers receive one isolated email each with recent Drops, fixed copy, their own unsubscribe link, and a List-Unsubscribe header

  Scenario: Re-running or retrying WeeklyDigestWorker for the same ISO week sends no duplicates
    Given add-weekly-digest-cron-worker: the test database is ready
    When add-weekly-digest-cron-worker: the weekly digest runs, a new active subscriber joins, and the worker runs again for the same ISO week
    Then add-weekly-digest-cron-worker: already-mailed subscribers receive zero duplicates, the unmailed active subscriber receives one email, and the delivery state migration rolls back cleanly

  Scenario: Empty week or disabled newsletter sending sends nothing and returns ok
    Given add-weekly-digest-cron-worker: the test database is ready
    When add-weekly-digest-cron-worker: the weekly digest runs with zero recent Drops and with newsletter sending disabled
    Then add-weekly-digest-cron-worker: zero emails are sent in both cases and the worker returns ok

  Scenario: Behavioral delivery specification documents the weekly digest schedule, rules, and idempotency
    Given add-weekly-digest-cron-worker: the delivery specification file exists
    When add-weekly-digest-cron-worker: the delivery specification is inspected
    Then add-weekly-digest-cron-worker: the delivery specification documents the weekly digest schedule, delivery rules, and per-week idempotency guarantee
