Feature: Anonymous Sponsorship page
  This feature drives the real application as an anonymous visitor: a real-browser journey from a Drop page through the footer link to the sponsors page, and three focused ExUnit files of plain HTTP and LiveView renders for the footer link, the page copy and discovery metadata. Private commercial details must be absent from the page and the sitemap.

  Scenario: Anonymous visitor reaches the sponsors page from a Drop page at narrow and wide widths
    Then elixirdrops-sponsors-page-20261121: at 390 by 844 and 1280 by 800 an anonymous visitor on a Drop page follows the footer Sponsorship link to the sponsors page, which shows the three labelled format diagrams and the inquiry link to the product contact without horizontal overflow

  Scenario: The footer Sponsorship link is visible on public pages
    Then elixirdrops-sponsors-page-20261121: the homepage, archive, a Drop page and the sponsors page each render one visible ordinary footer link to the sponsors page with the text "Sponsorship"

  Scenario: The sponsors page explains the formats and protections without commercial details
    Then elixirdrops-sponsors-page-20261121: the sponsors page shows the Sponsor Link, detail banner and desktop sidebar as labelled diagrams, states that ads are labelled and editorial content is independent beside the single inquiry link, and contains no prices, figures, analytics vendor names or availability promises

  Scenario: The sponsors page has one canonical route and sitemap discovery
    Then elixirdrops-sponsors-page-20261121: the sponsors page has its own title, description and canonical URL, the trailing-slash path serves the same page, and the sitemap lists it once without private commercial details
