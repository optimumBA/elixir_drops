Feature: RSS feed endpoint, permanent redirect, and autodiscovery link
  This feature verifies that ElixirDrops serves a valid RSS 2.0 feed at /feed.xml,
  permanently redirects /rss.xml to /feed.xml without browser session cookies,
  publishes an RSS autodiscovery link in the root HTML head, updates the HTTP and
  discovery documentation, and passes its controller test suite.

  Scenario: Populated RSS 2.0 feed returns latest 50 Drops without session cookie or N+1 queries
    Given add-rss-feed-endpoint: a database with 55 Drops including Markdown formatting and an author with an email address
    When add-rss-feed-endpoint: I request GET "/feed.xml" with Accept "application/rss+xml"
    Then add-rss-feed-endpoint: the feed responds with HTTP 200, content-type starting with "application/rss+xml", and no session cookie
    And add-rss-feed-endpoint: the response is valid RSS 2.0 XML with channel title "ElixirDrops", channel description "Short, focused tips for Elixir, Phoenix and OTP, with code examples and explanations.", and the latest 50 Drops
    And add-rss-feed-endpoint: each item has its title, absolute drop link and guid, Markdown-stripped description without author email, and RFC 822 UTC pubDate from inserted_at
    And add-rss-feed-endpoint: the number of database queries for 55 Drops does not exceed the number of database queries for 5 Drops

  Scenario: XML special characters in Drop titles and bodies are properly escaped
    Given add-rss-feed-endpoint: a Drop whose title and body contain XML special characters
    When add-rss-feed-endpoint: I request GET "/feed.xml" with Accept "*/*"
    Then add-rss-feed-endpoint: the feed responds with HTTP 200, content-type starting with "application/rss+xml", and no session cookie
    And add-rss-feed-endpoint: the XML parses cleanly and decodes the Drop title and body text containing special characters

  Scenario: Empty database returns valid RSS 2.0 channel with zero items
    Given add-rss-feed-endpoint: a database with zero Drops
    When add-rss-feed-endpoint: I request GET "/feed.xml" with Accept "application/rss+xml"
    Then add-rss-feed-endpoint: the feed responds with HTTP 200, content-type starting with "application/rss+xml", and no session cookie
    And add-rss-feed-endpoint: the response is valid RSS 2.0 XML with a valid channel and zero item elements

  Scenario: GET /rss.xml permanently redirects to /feed.xml without a session cookie
    Given add-rss-feed-endpoint: the application router
    When add-rss-feed-endpoint: I request GET "/rss.xml" with Accept "application/rss+xml"
    Then add-rss-feed-endpoint: the response is HTTP 301 redirecting to "/feed.xml" with no session cookie

  Scenario: Root HTML page includes RSS autodiscovery link in head
    Given add-rss-feed-endpoint: the application router
    When add-rss-feed-endpoint: I request GET "/" with Accept "text/html"
    Then add-rss-feed-endpoint: the HTML head contains an alternate "application/rss+xml" link titled "ElixirDrops" pointing to the absolute "/feed.xml" URL

  Scenario: Specification and SEO documentation describe the RSS feed and redirect
    Given add-rss-feed-endpoint: the repository specification and SEO documentation
    When add-rss-feed-endpoint: I inspect the specification and SEO documentation files
    Then add-rss-feed-endpoint: "spec/http.md" documents both "/feed.xml" and "/rss.xml", and "spec/delivery.md" and "docs/seo.md" mention "/feed.xml"

  Scenario: RSS controller test suite passes
    Given add-rss-feed-endpoint: the RSS controller test file path
    When add-rss-feed-endpoint: I run "mix test test/elixir_drops_web/controllers/feed_controller_test.exs"
    Then add-rss-feed-endpoint: ExUnit exits 0 with at least 1 passing test and 0 failures
