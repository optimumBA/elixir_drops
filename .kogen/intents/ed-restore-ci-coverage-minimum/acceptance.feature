Feature: Restore the ElixirDrops coverage minimum
  This feature runs the existing ExUnit suite once with coverage, as the last stage of the project gate does, and checks that the suite earns the configured minimum instead of the gate being relaxed.

  Scenario: Coverage meets the minimum
    When ed-restore-ci-coverage-minimum: the ExUnit suite runs once with coverage in the test environment
    Then ed-restore-ci-coverage-minimum: the run exits with status 0 and reports 0 failures, at least 734 tests and exactly 210 excluded
    And ed-restore-ci-coverage-minimum: the total coverage is at least 93.3 percent
    And ed-restore-ci-coverage-minimum: only files under test were added or changed, coveralls.json and test_helper.exs are unchanged and no existing test was removed
