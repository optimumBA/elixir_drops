Feature: The mark-as-read notification test decides the same way every run

  This feature forces the order of events in a throwaway copy of the repository.
  The committed application code stays untouched.

  Scenario: The test passes when the submitted comment is handled late
    Given notification-read-test-decides-reliably: a copy of the repository in which DropLive.Show delays the new_comment handling by 2 s before the comment is created
    Then notification-read-test-decides-reliably: in that copy mix test runs the test "user can mark notifications as read" of "test/elixir_drops_web/live/drop_live/show_test.exs" and it passes

  Scenario: The test still fails when the click leaves the count unchanged
    Given notification-read-test-decides-reliably: a copy of the repository in which handling the mark-all-as-read click leaves the shown count unchanged
    Then notification-read-test-decides-reliably: in that copy mix test runs the test "user can mark notifications as read" of "test/elixir_drops_web/live/drop_live/show_test.exs" and it still fails after the click is handled
