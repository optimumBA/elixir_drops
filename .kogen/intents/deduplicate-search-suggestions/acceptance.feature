Feature: Deduplicate search suggestions

  This feature lists a repeated search once in prefix suggestions and ranks a
  visitor's focus suggestions by popularity.

  Scenario: a repeated search is suggested once beside another match
    Given deduplicate-search-suggestions: a signed-in user searched these queries, oldest first:
      | phoenix liveview |
      | phoenix channels |
      | phoenix liveview |
      | phoenix liveview |
    And deduplicate-search-suggestions: the popular searches were recorded with these counts:
      | phoenix plugs    | 20  |
      | phoenix router   | 30  |
      | phoenix liveview | 100 |
      | phoenix presence | 40  |
      | phoenix channels | 90  |
      | phoenix pubsub   | 50  |
    Then deduplicate-search-suggestions: the user's suggestions for "phoe" are exactly these, history entries being the newest search of their query:
      | history | phoenix liveview |
      | history | phoenix channels |
      | popular | phoenix pubsub   |
      | popular | phoenix presence |
      | popular | phoenix router   |

  Scenario: many repeats neither crowd out another match nor add queries
    Then deduplicate-search-suggestions: with 10 and then 100 searches of "phoenix liveview" after one of "phoenix channels", suggestions for "phoe" list each once and the larger history uses no more search queries than the smaller

  Scenario: a visitor's focus suggestions are the five most popular searches in order
    Given deduplicate-search-suggestions: the popular searches were recorded with these counts:
      | ecto      | 2  |
      | oban      | 5  |
      | liveview  | 9  |
      | genserver | 14 |
      | telemetry | 21 |
      | streams   | 33 |
      | tasks     | 47 |
    Then deduplicate-search-suggestions: focusing the search for a visitor assigns and shows exactly these popular searches:
      | tasks     |
      | streams   |
      | telemetry |
      | genserver |
      | liveview  |

  Scenario: a visitor focusing the homepage search box sees the most popular searches first
    Given deduplicate-search-suggestions: the popular searches were recorded with these counts:
      | ecto      | 2  |
      | oban      | 5  |
      | liveview  | 9  |
      | genserver | 14 |
      | telemetry | 21 |
      | streams   | 33 |
      | tasks     | 47 |
    Then deduplicate-search-suggestions: a visitor who opens the homepage and focuses the search box sees exactly these suggestions:
      | tasks     |
      | streams   |
      | telemetry |
      | genserver |
      | liveview  |

  Scenario: the regression tests for search suggestions pass
    Then deduplicate-search-suggestions: "mix test test/elixir_drops/search_suggestions_dedup_test.exs" runs at least one test with no failures
