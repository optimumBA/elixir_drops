Feature: Root Markdown canonical header

  This feature makes the Markdown of the home page name the home page as its canonical page.

  Scenario: Root Markdown names the home page and other canonicals stay
    Then root-markdown-canonical-header: the driver test "GET / as Markdown names the home page" passes
    And root-markdown-canonical-header: the driver test "GET /index.md names the home page" passes
    And root-markdown-canonical-header: the driver test "GET /archive keeps naming the archive" passes
    And root-markdown-canonical-header: the driver test "Drop Markdown keeps naming the Drop page" passes
    And root-markdown-canonical-header: the driver test "the root HTML page keeps its canonical link" passes
    And root-markdown-canonical-header: line 19 of "lib/elixir_drops_web/controllers/markdown_controller.ex" contains 'put_html_canonical(conn, url(~p"/"))'
    And root-markdown-canonical-header: the test file "test/elixir_drops_web/controllers/markdown_controller_test.exs" passes
    And root-markdown-canonical-header: the test file "test/elixir_drops_web/controllers/archive_controller_test.exs" passes
