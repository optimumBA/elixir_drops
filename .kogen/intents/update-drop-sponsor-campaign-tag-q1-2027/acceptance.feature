# model: none — a fixed redirect destination changes; the request has no new state, order or concurrency
# Must not change: "Keep `utm_source=elixirdrops`, `utm_medium=native`, `utm_content=drop-banner` and `utm_content=drop-sidebar`, the sponsor copy, placements, and click/impression tracking unchanged."
Feature: Drop sponsor destinations carry the Q1 2027 campaign tag

  Scenario: The banner redirect is tagged for Q1 2027
    When drop-campaign: a visitor requests "/go/appsignal/drop-banner"
    Then drop-campaign: the response status is 302
    And drop-campaign: the Location header is "https://www.appsignal.com/?utm_source=elixirdrops&utm_medium=native&utm_campaign=appsignal_q1_2027&utm_content=drop-banner"

  Scenario: The sidebar redirect is tagged for Q1 2027
    When drop-campaign: a visitor requests "/go/appsignal/drop-sidebar"
    Then drop-campaign: the response status is 302
    And drop-campaign: the Location header is "https://www.appsignal.com/?utm_source=elixirdrops&utm_medium=native&utm_campaign=appsignal_q1_2027&utm_content=drop-sidebar"

  Scenario: No Drop page placement emits the Q3 2026 tag and tracking still records
    When drop-campaign: a visitor opens a Drop page, its placements are seen and clicked
    Then drop-campaign: no link on the page or redirect it leads to contains "appsignal_q3_2026"
    And drop-campaign: the placement "#appsignal-drop-banner" links to "/go/appsignal/drop-banner" and reads "Slow Ecto Query? See The Exact Line."
    And drop-campaign: the placement "#appsignal-drop-sidebar" links to "/go/appsignal/drop-sidebar" and reads "Phoenix Monitoring With BEAM Metrics No One Else Has"
    And drop-campaign: one "impression" event is recorded for each of "drop-banner" and "drop-sidebar"
    And drop-campaign: one "click" event is recorded for each of "drop-banner" and "drop-sidebar"
