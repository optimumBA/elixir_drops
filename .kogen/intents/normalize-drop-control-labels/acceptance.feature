Feature: Normalize named Drop control labels
  This feature renders the real Drop controls through LiveView tests and runs the existing ownership and permission tests in the project's pinned test tooling. Search labels are checked per control kind, and the Edit Drop labels per rendered branch, so that a partial change fails.

  Scenario: Owner edit actions read Edit Drop in every rendered branch
    Then normalize-drop-control-labels: the driver test "owner edit action on the home card reads Edit Drop" passes
    And normalize-drop-control-labels: the driver test "owner edit action in the Drop page menu reads Edit Drop" passes
    And normalize-drop-control-labels: the driver test "owner edit action in the completed screenshot popup reads Edit Drop" passes

  Scenario: Search controls read Search Drops in every rendered branch
    Then normalize-drop-control-labels: the driver test "search placeholders read Search Drops in the navbar, mobile overlay and profile header" passes
    And normalize-drop-control-labels: the driver test "search screenreader labels read Search Drops in the navbar and profile header" passes
    And normalize-drop-control-labels: the driver test "search aria names read Search Drops on the mobile trigger and overlay input" passes

  Scenario: The ownership test opens the options menu before asserting Edit Drop
    Then normalize-drop-control-labels: the existing test "only drop owner sees edit button" in "test/elixir_drops_web/features/visitor_authentication_test.exs" opens the options menu before asserting Edit Drop for the owner and refuting it for the non-owner, and passes

  Scenario: Direct edit URL authorization and guest edit actions stay unchanged
    Then normalize-drop-control-labels: the existing test "non-owners cannot access edit URLs directly" in "test/elixir_drops_web/features/visitor_authentication_test.exs" passes
    And normalize-drop-control-labels: the existing test "a user cannot edit another user's drop" in "test/elixir_drops_web/live/user_drop_live_test.exs" passes
    And normalize-drop-control-labels: the existing test "a drop not requiring screenshot regeneration" in "test/elixir_drops_web/live/user_drop_live_test.exs" passes
    And normalize-drop-control-labels: the driver test "guests and non-owners are offered no edit action" passes
