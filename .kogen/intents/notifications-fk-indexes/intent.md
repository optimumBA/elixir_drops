# Index the notifications foreign keys

Slug: notifications-fk-indexes
Model: not applicable — adding database indexes has no state to model; the result is checked against PostgreSQL itself
Acceptance:
- .kogen/intents/notifications-fk-indexes/acceptance.feature
- features/steps/notifications-fk-indexes__run.js
- features/steps/notifications-fk-indexes__driver/indexes.exs

The `notifications` table has three foreign keys (`actor_id`, `comment_id`, `recipient_id`) and no index. Notification lists and unread counts filter by `recipient_id`, and deleting a user or a comment cascades through all three columns, so each of these scans the whole table. Add one new migration under `priv/repo/migrations/` that creates an index on `notifications.recipient_id`, one on `notifications.actor_id` and one on `notifications.comment_id`. The migration is reversible: rolling it back removes the three indexes again. The existing migration `priv/repo/migrations/20251201092341_add_notifications.exs` has already run in production and stays byte-for-byte as at the base commit. Nothing else changes: no schema fields, queries or behaviour, and nothing is removed or replaced.

## Decisions
- Add exactly one new migration file for the indexes and leave `priv/repo/migrations/20251201092341_add_notifications.exs` byte-for-byte as at the base commit (evidence: priv/repo/migrations/20251201092341_add_notifications.exs) (source: request)
- Create three separate single-column, non-unique indexes, one each on `recipient_id`, `actor_id` and `comment_id`, with Ecto's default index names, written as a reversible `change` so `mix ecto.rollback` drops them (evidence: priv/repo/migrations/20251201092341_add_notifications.exs) (assumption: single-column indexes, not a composite index, are what the request means by an index on each of the three columns) (source: request)
- Change no schema, query or behaviour: the existing notification tests in `test/elixir_drops/notifications_test.exs` run unchanged and pass (evidence: test/elixir_drops/notifications_test.exs) (source: request)
- Acceptance runs against a dedicated test database selected through `MIX_TEST_PARTITION` (which config/test.exs appends to the database name), dropped, recreated and migrated by the step, so rollback and wrong-implementation controls never depend on leftover database state or touch the shared test database (evidence: config/test.exs; mix.exs) (source: request)
- Acceptance finds the added migration at run time as the one file in `priv/repo/migrations/` that is not present at the base commit, and rolls back to its version, so it asserts no invented file name or version (evidence: priv/repo/migrations/20251201092341_add_notifications.exs) (source: request)
- Add exactly one new migration file for the indexes and leave the existing add_notifications migration byte-for-byte as at the base commit (decision: D1, round 1) (evidence: priv/repo/migrations/20251201092341_add_notifications.exs) (assumption: none) (source: request)
- Create three separate single-column non-unique indexes on recipient_id, actor_id and comment_id with default names, as a reversible change (decision: D2, round 1) (evidence: priv/repo/migrations/20251201092341_add_notifications.exs) (assumption: single-column indexes rather than a composite index are what the request means by an index on each of the three columns) (source: request)
- Change no schema, query or behaviour; existing notification tests run unchanged and pass (decision: D3, round 1) (evidence: test/elixir_drops/notifications_test.exs) (assumption: none) (source: request)
- Acceptance uses a dedicated test database selected through MIX_TEST_PARTITION, dropped, recreated and migrated by the step (decision: D4, round 1) (evidence: config/test.exs; mix.exs) (assumption: none) (source: request)
- Acceptance finds the added migration at run time as the one file not present at the base commit and rolls back to its version (decision: D5, round 1) (evidence: priv/repo/migrations/20251201092341_add_notifications.exs) (assumption: none) (source: request)

## Source comparison
- Index on `notifications.recipient_id`, `notifications.actor_id`, `notifications.comment_id` after `mix ecto.migrate` on the test database: addressed by scenario "The three notification foreign keys are indexed".
- Reversible migration, three indexes removed by `mix ecto.rollback`, old migration byte-for-byte unchanged: addressed by scenario "The migration is reversible and the old one is untouched".
- Existing notification tests pass unchanged: addressed by scenario "Notification behaviour is unchanged", which runs `test/elixir_drops/notifications_test.exs`.
- Editing the existing migration, schema fields, queries or behaviour: omitted by request.

## Tests
- The three foreign keys are indexed after migrating: scenario "The three notification foreign keys are indexed" lists the PostgreSQL indexes of `notifications` (scenario)
- The migration is reversible and the old migration is untouched: scenario "The migration is reversible and the old one is untouched" rolls back the added migration and compares the old file to the base commit (scenario)
- Notification behaviour is unchanged: scenario "Notification behaviour is unchanged" runs `test/elixir_drops/notifications_test.exs` unchanged on the migrated database (existing)

## Feasibility
- none
