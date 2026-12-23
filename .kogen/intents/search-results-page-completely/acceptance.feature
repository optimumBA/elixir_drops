Feature: Search results page completely
  This feature runs LiveView tests with made-up Drops and people against the
  test database, without a browser. The batch is 15.

  Scenario: Drops of equal rank are not skipped on any page
    Then search-results-page-completely: the driver test "home page: 20 Drops of equal rank all show once after one further batch" passes
    And search-results-page-completely: the driver test "own Drops page: 20 Drops of equal rank all show once after one further batch" passes
    And search-results-page-completely: the driver test "public profile: 20 Drops of equal rank all show once after one further batch" passes

  Scenario: Search results have one order across batches
    Then search-results-page-completely: the driver test "40 Drops of three ranks show once each, by rank, newest first and id descending" passes

  Scenario: New Drops starts a search at its first batch
    Then search-results-page-completely: the driver test "home page: New Drops shows the first batch of a fresh search" passes

  Scenario: A reload of the own Drops page starts a search at its first batch
    Then search-results-page-completely: the driver test "own Drops page: an announced new Drop shows the first batch of a fresh search" passes
    And search-results-page-completely: the driver test "own Drops page: an announced screenshot start shows the first batch of a fresh search" passes

  Scenario: A cleared or changed search keeps no place, and lists without a search stay as they are
    Then search-results-page-completely: the driver test "own Drops page: a cleared search lists what a fresh page lists" passes
    And search-results-page-completely: the driver test "own Drops page: after a clear the first search and another one start at their first batch" passes
    And search-results-page-completely: the driver test "own Drops page: a changed search starts at its first batch" passes
    And search-results-page-completely: the existing tests in "test/elixir_drops_web/live/drop_live_test.exs" pass, the file unchanged at SHA-256 "5cc8479fba583fac760f1a54419349a2ac95901b821a92cda3c7bb5c382a24b5"
    And search-results-page-completely: the existing tests in "test/elixir_drops_web/live/user_drop_live_test.exs" pass, the file unchanged at SHA-256 "ebb47d063af2c52c9380d93089e35fe05dd011c6d3a99fa13520db5bef5b9e56"
    And search-results-page-completely: the existing tests in "test/elixir_drops_web/live/profile_live/show_test.exs" pass, the file unchanged at SHA-256 "d13ef78dc11ff2eedd7f1a59ab88bafe928162b926fc70c8204d6c80e775ee50"
    And search-results-page-completely: the existing tests in "test/elixir_drops/drops_test.exs" pass, the file unchanged at SHA-256 "3a34ba74b8b88fbaa1a1c2a7fc737903a4c9840b6ec53ba1cc8fbbb1d8723042"
    And search-results-page-completely: the existing tests in "test/elixir_drops/integration/drops_feed_query_test.exs" pass, the file unchanged at SHA-256 "0436d71a2379ce5b05eba5ee07598cbf9c260428d4147377c16d6ac11a684015"
    And search-results-page-completely: no ExUnit test file declares fewer tests than at approval

  Scenario: A search within the own Drops page records how many own Drops it finds
    Then search-results-page-completely: the driver test "own Drops page: a search within it stores 0, and 3 of one's own Drops" passes

  Scenario: A search that leads to the home page records how many Drops the home page finds
    Then search-results-page-completely: the driver test "navbar search from the own Drops page stores 0, and the home page's 3" passes
    And search-results-page-completely: the driver test "navbar search from a public profile stores 0, and the home page's 3" passes
    And search-results-page-completely: the driver test "home page: a search after a second batch stores all it finds" passes
