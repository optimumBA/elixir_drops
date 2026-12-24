Feature: Drop crawlability, metadata and Markdown

  Scenario: An unknown Drop is not found
    Then drop-crawlability-metadata-and-markdown: the driver test "GET /d/zzzzzzzz answers HTTP 404 with no redirect" passes

  Scenario: A Drop page carries its own title escaped once
    Then drop-crawlability-metadata-and-markdown: the driver test "the title Oban.insert_all/1 doesn't enforce unique is escaped once in title, og:title and twitter:title" passes

  Scenario: Agents find the site through llms.txt
    Then drop-crawlability-metadata-and-markdown: the driver test "GET /llms.txt answers 200 as text and references the public entry points" passes

  Scenario: Agents read the public pages as Markdown
    Then drop-crawlability-metadata-and-markdown: the driver test "GET / and GET /archive asking for text/markdown answer the Markdown index" passes
    And drop-crawlability-metadata-and-markdown: the driver test "GET of a Drop asking for text/markdown answers the Drop Markdown" passes
    And drop-crawlability-metadata-and-markdown: the driver test "GET /d/zzzzzzzz asking for text/markdown answers HTTP 404" passes
    And drop-crawlability-metadata-and-markdown: the driver test "GET /index.md and GET of a Drop .md keep answering Markdown with a canonical link" passes

  Scenario: HTML requests are still answered with HTML
    Then drop-crawlability-metadata-and-markdown: the driver test "GET /, /archive and a Drop asking for text/html answer HTML that varies on Accept" passes

  Scenario: Crawlers are told not to follow sign-in links
    Then drop-crawlability-metadata-and-markdown: the driver test "every GitHub sign-in link on GET / and on a Drop page has rel nofollow" passes

  Scenario: The negotiated index does not query once per Drop
    Then drop-crawlability-metadata-and-markdown: the driver test "GET / asking for text/markdown runs no more queries for 100 Drops than for 10" passes
