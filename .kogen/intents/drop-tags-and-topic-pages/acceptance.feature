Feature: Drop tags and topic pages

  This feature lets authors tag Drops and lets readers browse Drops by topic.
  The final tree also passes `mix compile --warnings-as-errors` and `make ci`,
  which the configured checks run.

  Scenario: Tags are normalized and checked when a Drop is created or updated
    Then drop-tags-and-topic-pages: creating and updating a Drop stores or rejects these tags
      | typed                                                    | stored                                    |
      | ["  Elixir  "]                                           | ["elixir"]                                |
      | ["Phoenix LiveView", "ecto_sql"]                         | ["phoenix-liveview", "ecto-sql"]          |
      | ["oban", "Oban", " OBAN ", "ecto"]                       | ["oban", "ecto"]                          |
      | ["", "   ", "otp-27"]                                    | ["otp-27"]                                |
      | ["zeta", "alpha", "mid"]                                 | ["zeta", "alpha", "mid"]                  |
      | ["a1", "b2", "c3", "d4", "e5"]                           | ["a1", "b2", "c3", "d4", "e5"]            |
      | ["a1", "b2", "c3", "d4", "e5", "A1", "  "]               | ["a1", "b2", "c3", "d4", "e5"]            |
      | ["a1", "b2", "c3", "d4", "e5", "f6"]                     | rejected                                  |
      | ["abcdefghijabcdefghijabcdefghijabcdefghij"]             | ["abcdefghijabcdefghijabcdefghijabcdefghij"] |
      | ["abcdefghijabcdefghijabcdefghijabcdefghijk"]            | rejected                                  |
      | ["c++"]                                                  | rejected                                  |
      | ["ok", "node.js"]                                        | rejected                                  |
      | ["café"]                                                 | rejected                                  |

  Scenario: Tags are a non-null indexed column of drops
    Then drop-tags-and-topic-pages: the drops table keeps tags as a non-null array that defaults to empty and has a GIN index

  Scenario: Search matches tags
    Then drop-tags-and-topic-pages: full-text search finds a Drop by its tag at weight B

  Scenario: An author tags a new Drop and a reader browses the topic
    Then drop-tags-and-topic-pages: an author tags a new Drop with suggestions and inline tags, and a reader follows a chip to the topic page

  Scenario: An author changes and removes tags
    Then drop-tags-and-topic-pages: an author changes and then removes all tags of a Drop

  Scenario: The editor refuses tags that break the rules
    Then drop-tags-and-topic-pages: the editor shows an error and saves nothing for an invalid tag or a sixth tag

  Scenario: A topic page lists published Drops
    Then drop-tags-and-topic-pages: the topic page lists only published Drops of the topic, newest first, with a self-canonical link

  Scenario: Topics without published Drops are not found
    Then drop-tags-and-topic-pages: an unknown, unused or unpublished-only topic answers 404

  Scenario: The sitemap lists active topics
    Then drop-tags-and-topic-pages: the sitemap lists each topic of published Drops once and no other topic

  Scenario: Topic listing work does not grow with the number of Drops
    Then drop-tags-and-topic-pages: the work of the topic page and the sitemap does not grow with the number of Drops
