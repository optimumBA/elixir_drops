Feature: Remove public sponsor prices from the sponsors page
  This feature requests /sponsors from the real application and runs the sponsors controller tests against the real and deliberately broken responses.

  Scenario: The sponsors page hides public prices while keeping inquiry, sidebar limit, analytics and links
    Then remove-public-sponsors-prices: GET /sponsors contains none of "$200", "$500" and "$"
    And remove-public-sponsors-prices: GET /sponsors links "mailto:almir@optimum.ba" with visible text "almir@optimum.ba"
    And remove-public-sponsors-prices: GET /sponsors mentions a rotating sidebar shared by "up to 4 sponsors"
    And remove-public-sponsors-prices: GET /sponsors leaves skip_analytics unset and includes the analytics script tag
    And remove-public-sponsors-prices: GET /sponsors keeps the canonical URL, sitemap entry and footer "Sponsorship" link
    And remove-public-sponsors-prices: GET /sponsors excludes "Sponsor Link", "x.com/optimumBA" and "Start an inquiry on X"

  Scenario: Sponsors controller tests pass and reject public prices or regressions
    Then remove-public-sponsors-prices: the controller tests in "test/elixir_drops_web/controllers/sponsors_controller_test.exs" pass and fail when the served page is broken in any of these ways
      | public $200 price       | </main>                           | <p>$200 for 30 days</p></main>                                     |
      | public $500 price       | </main>                           | <p>$500 for 3 months</p></main>                                    |
      | currency symbol         | </main>                           | <p>$99</p></main>                                                  |
      | email inquiry link      | almir@optimum.ba                  | someone@example.com                                                |
      | sidebar limit           | up to 4 sponsors                  | unlimited sponsors                                                 |
      | X DM copy returns       | </main>                           | <a href="https://x.com/optimumBA">Start an inquiry on X</a></main> |
      | Sponsor Link returns    | </main>                           | <p>Sponsor Link</p></main>                                         |
      | analytics script        | https://plausible.io/js/script.js | https://example.com/other.js                                       |
      | canonical link          | rel="canonical"                   | rel="alternate"                                                    |
      | footer Sponsorship link | href="/sponsors"                  | href="/elsewhere"                                                  |
