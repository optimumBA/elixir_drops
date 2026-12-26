Feature: Clean Drop JSON-LD description and canonical home SEO defaults
  This feature verifies that Drop JSON-LD descriptions strip Markdown while
  preserving script escaping, length bounds, and articleBody compatibility, and
  that SeoMetaTagsComponent renders canonical ElixirDrops defaults.

  Scenario: Drop JSON-LD description strips Markdown and preserves articleBody
    Given clean-drop-json-ld-and-home-seo: a Drop with a Markdown body containing a heading, inline code, link, image, and fenced code block
    When clean-drop-json-ld-and-home-seo: Drop JSON-LD is generated
    Then clean-drop-json-ld-and-home-seo: the JSON-LD description is plain text "Heading Use Enum.chunk_by/2 with docs." without Markdown syntax or URLs
    And clean-drop-json-ld-and-home-seo: the JSON-LD articleBody preserves the drop body

  Scenario: Drop JSON-LD description escapes script tags and stays within 160 characters
    Given clean-drop-json-ld-and-home-seo: a Drop with a long Markdown body containing script tags
    When clean-drop-json-ld-and-home-seo: Drop JSON-LD is generated
    Then clean-drop-json-ld-and-home-seo: the JSON-LD description is at most 160 characters long and contains no unescaped script or scheme tokens

  Scenario: SeoMetaTagsComponent renders canonical ElixirDrops defaults
    Given clean-drop-json-ld-and-home-seo: SeoMetaTagsComponent attributes without title or description
    When clean-drop-json-ld-and-home-seo: SeoMetaTagsComponent is rendered
    Then clean-drop-json-ld-and-home-seo: og:title and twitter:title default to "ElixirDrops"
    And clean-drop-json-ld-and-home-seo: description, og:description, and twitter:description default to "Short, focused tips for Elixir, Phoenix and OTP, with code examples and explanations."
