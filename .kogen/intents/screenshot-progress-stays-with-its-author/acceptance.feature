Feature: Screenshot progress stays with its author
  This feature drives the real pages for one's own Drops with two made-up users. The messages are sent by the tests; no browser runs and no real screenshot is taken.

  Scenario: New Drop form ignores another author
    Then screenshot-progress-stays-with-its-author: the page test "new form ignores another author's screenshot" passes

  Scenario: Edit form ignores another author
    Then screenshot-progress-stays-with-its-author: the page test "edit form ignores another author's screenshot" passes

  Scenario: Own list keeps its place
    Then screenshot-progress-stays-with-its-author: the page test "list keeps its place when another author's screenshot starts" passes

  Scenario: Saving form follows its Drop
    Then screenshot-progress-stays-with-its-author: the page test "new form shows the progress and the screenshot of the Drop saved from it" passes
    And screenshot-progress-stays-with-its-author: the page test "edit form shows the progress and the screenshot of the Drop saved from it" passes

  Scenario: Forms follow only the Drop saved from them
    Then screenshot-progress-stays-with-its-author: the page test "forms in other windows of the author stay without progress" passes
    And screenshot-progress-stays-with-its-author: the page test "form that saved two Drops follows the last one" passes

  Scenario: Own list follows own screenshots
    Then screenshot-progress-stays-with-its-author: the page test "list reloads when a screenshot of an own Drop starts" passes
    And screenshot-progress-stays-with-its-author: the page test "list shows an own Drop as finished after its completion" passes

  Scenario: Existing page tests stay and pass
    Then screenshot-progress-stays-with-its-author: "test/elixir_drops_web/live/user_drop_live_test.exs" still runs at least 55 tests without a failure, among them:
      | /profile updates UI when screenshot generation is completed |
      | /profile handles progress animation complete event |
      | /drop/new drop needing a screenshot that gets enqueued |
      | /profile screenshot generation broadcasts handles screenshot generation failure |
      | /profile screenshot generation broadcasts handles screenshot generation started when not in edit mode |
    And screenshot-progress-stays-with-its-author: "test/elixir_drops_web/live/drop_live_test.exs" still runs at least 82 tests without a failure, among them:
      | / screenshot generation started broadcast doesn't change page state |
      | / drop card text processing screenshot generation completion with non-new action is ignored |
