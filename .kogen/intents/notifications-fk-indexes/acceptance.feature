Feature: Index the notifications foreign keys

  This feature checks that a new migration indexes the three foreign keys of the notifications table, that it can be rolled back, and that notification behaviour is unchanged.

  Scenario: The three notification foreign keys are indexed
    Given notifications-fk-indexes: a fresh test database is migrated
    When notifications-fk-indexes: the indexes of the notifications table are listed
    Then notifications-fk-indexes: PostgreSQL lists an index on "notifications.recipient_id"
    And notifications-fk-indexes: PostgreSQL lists an index on "notifications.actor_id"
    And notifications-fk-indexes: PostgreSQL lists an index on "notifications.comment_id"

  Scenario: The migration is reversible and the old one is untouched
    Given notifications-fk-indexes: a fresh test database is migrated
    When notifications-fk-indexes: the migration added after the base commit is rolled back
    Then notifications-fk-indexes: exactly one migration file was added after the base commit
    And notifications-fk-indexes: the three foreign key columns were indexed before the rollback
    And notifications-fk-indexes: the rollback succeeded
    And notifications-fk-indexes: no foreign key column of notifications is indexed after the rollback
    And notifications-fk-indexes: the file "priv/repo/migrations/20251201092341_add_notifications.exs" is byte-for-byte as at the base commit

  Scenario: Notification behaviour is unchanged
    Given notifications-fk-indexes: a fresh test database is migrated
    When notifications-fk-indexes: the existing notifications tests are run
    And notifications-fk-indexes: the indexes of the notifications table are listed
    Then notifications-fk-indexes: the existing notifications tests passed
    And notifications-fk-indexes: the file "test/elixir_drops/notifications_test.exs" is byte-for-byte as at the base commit
    And notifications-fk-indexes: PostgreSQL lists an index on "notifications.recipient_id"
    And notifications-fk-indexes: PostgreSQL lists an index on "notifications.actor_id"
    And notifications-fk-indexes: PostgreSQL lists an index on "notifications.comment_id"
