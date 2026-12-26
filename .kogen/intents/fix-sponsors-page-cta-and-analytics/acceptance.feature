Feature: Sponsorship page email inquiry, placement tiers and analytics
  This feature reads /sponsors from the real application, walks to it from a Drop page in a real browser and runs the new controller tests on the real and on deliberately broken pages.

  Scenario: The sponsors page offers email inquiry and lists the placement tiers
    Then fix-sponsors-page-cta-and-analytics: GET /sponsors links "mailto:almir@optimum.ba" and shows the plain text "almir@optimum.ba" on that link
    And fix-sponsors-page-cta-and-analytics: the page prices "$200" for "30 days" or "$500" for "3 months"
    And fix-sponsors-page-cta-and-analytics: the page offers a rotating Drop sidebar with up to 4 sponsors
    And fix-sponsors-page-cta-and-analytics: the response contains none of "x.com/optimumBA", "Start an inquiry on X" and "Sponsor Link"
    And fix-sponsors-page-cta-and-analytics: the figures left are captioned "Detail banner" and "Desktop sidebar", each with a labelled diagram
    And fix-sponsors-page-cta-and-analytics: the page lists these visitor protections
      | Sponsored units are labelled "Sponsored".                                  |
      | Editorial content is independent: sponsors do not write, edit or rank Drops. |
      | Sponsor links are marked as sponsored.                                     |
      | Delivery measurement is anonymous and aggregate; no visitor profile is stored. |

  Scenario: The sponsors page runs analytics like other public pages
    Then fix-sponsors-page-cta-and-analytics: GET /sponsors leaves skip_analytics unset and carries the script "https://plausible.io/js/script.js" exactly as /archive does

  Scenario: A visitor reaches the inquiry email and prices on the same canonical page from a Drop page
    Then fix-sponsors-page-cta-and-analytics: GET /sponsors keeps the title "Sponsorship | ElixirDrops" and its canonical URL, also with a trailing slash
    And fix-sponsors-page-cta-and-analytics: the sitemap lists /sponsors once and the footer has one "Sponsorship" link to it
    And fix-sponsors-page-cta-and-analytics: at 390 by 844 and 1280 by 800 a visitor on a Drop page opens the footer Sponsorship link by keyboard and sees "almir@optimum.ba" linking "mailto:almir@optimum.ba" with "$200", "30 days", "$500" and "3 months"

  Scenario: Controller tests cover the sponsors page
    Then fix-sponsors-page-cta-and-analytics: the controller tests in "test/elixir_drops_web/controllers/sponsors_controller_test.exs" pass and fail when the served page is broken in any of these ways
      | email inquiry link      | almir@optimum.ba                  | someone@example.com                                                |
      | first tier              | $200                              | $999                                                               |
      | first tier              | 30 days                           | 99 days                                                            |
      | second tier             | $500                              | $888                                                               |
      | second tier             | 3 months                          | 8 months                                                           |
      | X DM copy returns       | </main>                           | <a href="https://x.com/optimumBA">Start an inquiry on X</a></main> |
      | Sponsor Link returns    | </main>                           | <p>Sponsor Link</p></main>                                         |
      | analytics script        | https://plausible.io/js/script.js | https://example.com/other.js                                       |
      | analytics script        | data-domain                       | data-other                                                         |
      | canonical link          | rel="canonical"                   | rel="alternate"                                                    |
      | footer Sponsorship link | href="/sponsors"                  | href="/elsewhere"                                                  |
