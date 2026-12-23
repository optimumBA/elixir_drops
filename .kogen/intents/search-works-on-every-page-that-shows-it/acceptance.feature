Feature: Search works on every page that shows it
  This feature runs LiveView tests with made-up Drops and people, without a
  browser, on the Drop page, bookmarks and the public profile. The home page and
  the own Drops page keep their own search, their existing search tests pass
  unchanged and no test is removed.

  Scenario: The Drop page stays up whatever the search sends
    Then search-works-on-every-page-that-shows-it: the driver test "signed out: the Drop page survives every search event" passes
    And search-works-on-every-page-that-shows-it: the driver test "signed in: the Drop page survives every search event" passes

  Scenario: A search submitted on the Drop page, bookmarks or a public profile opens the home search
    Then search-works-on-every-page-that-shows-it: the driver test "submit from the Drop page, bookmarks and the public profile goes to the home search" passes
    And search-works-on-every-page-that-shows-it: the driver test "choosing a suggestion goes to the home search" passes
    And search-works-on-every-page-that-shows-it: the driver test "the own Drops page keeps its search within the profile" passes

  Scenario: The mobile suggestions work as on the home page
    Then search-works-on-every-page-that-shows-it: the existing tests in "test/elixir_drops_web/live/drop_live_test.exs" pass, the file unchanged at SHA-256 "5cc8479fba583fac760f1a54419349a2ac95901b821a92cda3c7bb5c382a24b5"
    And search-works-on-every-page-that-shows-it: the existing tests in "test/elixir_drops_web/live/user_drop_live_test.exs" pass, the file unchanged at SHA-256 "ebb47d063af2c52c9380d93089e35fe05dd011c6d3a99fa13520db5bef5b9e56"
    And search-works-on-every-page-that-shows-it: no ExUnit test file declares fewer tests than at approval
    And search-works-on-every-page-that-shows-it: the driver test "signed in: focus and typing show history, blur and close hide it" passes
    And search-works-on-every-page-that-shows-it: the driver test "signed out: focus and typing show popular searches, blur and close hide them" passes
    And search-works-on-every-page-that-shows-it: the driver test "deleting a history entry removes it from the mobile suggestions" passes

  Scenario: Clear empties the search field and the visitor stays on the page
    Then search-works-on-every-page-that-shows-it: the driver test "clear empties the field on the Drop page and bookmarks and stays there" passes
    And search-works-on-every-page-that-shows-it: the driver test "clear on a public profile leaves its Drops search alone" passes

  Scenario: A submitted mobile search is recorded with the home page's result count
    Then search-works-on-every-page-that-shows-it: the driver test "a submitted search is recorded once with the home page's result count of 3 or 0" passes
    And search-works-on-every-page-that-shows-it: the driver test "an anonymous submitted search counts toward popularity only" passes
    And search-works-on-every-page-that-shows-it: the driver test "the recorded result count stops at 100" passes
