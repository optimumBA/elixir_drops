Feature: Track outbound link clicks in Plausible
  This feature verifies that the root layout loads the Plausible outbound-links
  script and that rendered homepage HTML includes it with the configured domain.

  Scenario: Root layout loads the Plausible outbound-links script
    Given track-outbound-link-clicks-in-plausible: the root layout file "lib/elixir_drops_web/components/layouts/root.html.heex" exists
    When track-outbound-link-clicks-in-plausible: I check the root layout with grep for "https://plausible.io/js/script.outbound-links.js"
    Then track-outbound-link-clicks-in-plausible: the grep command exits with status 0
    And track-outbound-link-clicks-in-plausible: the root layout does not reference "https://plausible.io/js/script.js"

  Scenario: Rendered homepage HTML includes the Plausible outbound-links script for elixirdrops.net
    Given track-outbound-link-clicks-in-plausible: the endpoint host is configured as "elixirdrops.net"
    When track-outbound-link-clicks-in-plausible: I render the homepage HTML
    Then track-outbound-link-clicks-in-plausible: the rendered HTML head includes a deferred script with src "https://plausible.io/js/script.outbound-links.js" and data-domain "elixirdrops.net"
    And track-outbound-link-clicks-in-plausible: the rendered HTML head does not include a script with src "https://plausible.io/js/script.js"
