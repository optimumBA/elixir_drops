Feature: Cover the public profile Drops feed with tests
  This feature reads the output of the project's configured coverage command, as the last stage of the project gate does, and checks that the suite earns the configured minimum through behavior tests of the public contributor profile Drops feed instead of the gate being relaxed.

  Scenario: Coverage gate met
    When public-profile-drops-feed-coverage: the ExUnit suite runs with coverage in the test environment
    Then public-profile-drops-feed-coverage: the run exits with status 0 and reports 0 failures, 210 excluded and none skipped
    And public-profile-drops-feed-coverage: the total coverage is at least 93.3 percent
    And public-profile-drops-feed-coverage: only files under test were added or changed, coveralls.json and test_helper.exs are unchanged and no existing test was removed

  Scenario: Feed behaviour exercised
    When public-profile-drops-feed-coverage: the ExUnit suite runs with coverage and the feed line report in the test environment
    Then public-profile-drops-feed-coverage: the run exits with status 0 and reports 0 failures, 210 excluded and none skipped
    And public-profile-drops-feed-coverage: the contributor-listing connection-error branch of the Drops feed query is exercised
    And public-profile-drops-feed-coverage: the synchronous load_more path of the shared Drops list helper is exercised
    And public-profile-drops-feed-coverage: the profile LiveView search, navbar and notification-loading handlers are exercised
    And public-profile-drops-feed-coverage: the profile LiveView new-notification and unknown-message handlers are exercised
