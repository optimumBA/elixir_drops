Feature: Homepage WebSite JSON-LD structured data

  This feature verifies that the homepage renders a valid application/ld+json WebSite block for ElixirDrops and that non-homepage routes do not inherit it.

  Scenario: Homepage renders WebSite JSON-LD structured data
    Given describe-the-homepage-as-a-website: the application is ready to handle requests
    When describe-the-homepage-as-a-website: an HTTP GET request is sent to "/"
    Then describe-the-homepage-as-a-website: the response status is 200
    And describe-the-homepage-as-a-website: the rendered HTML contains a script tag with type "application/ld+json"
    And describe-the-homepage-as-a-website: the JSON-LD block is valid JSON with "@context" equal to "https://schema.org"
    And describe-the-homepage-as-a-website: the JSON-LD block has "@type" equal to "WebSite"
    And describe-the-homepage-as-a-website: the JSON-LD block has "name" equal to "ElixirDrops"
    And describe-the-homepage-as-a-website: the JSON-LD block has "url" equal to "https://elixirdrops.net/"

  Scenario: Non-homepage routes do not inherit the homepage WebSite JSON-LD
    Given describe-the-homepage-as-a-website: the application is ready to handle requests
    When describe-the-homepage-as-a-website: an HTTP GET request is sent to "/archive"
    Then describe-the-homepage-as-a-website: the response status is 200
    And describe-the-homepage-as-a-website: the rendered HTML does not contain a "WebSite" JSON-LD block
