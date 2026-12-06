Feature: Drop card footer metadata and options button
  This feature opens the home page as a signed-out visitor in a real browser, with one Drop whose author has a long GitHub username and whose comment count has several digits. It measures the rendered boxes in the card footer, clicks the options button and reads the metadata text and accessible names.

  Scenario: No overlap at any width
    Then separate-card-metadata-controls: at 320 by 640, 390 by 844 and 1280 by 800 the footer metadata of a Drop card by "contributor_with_an_unusually_long_github_login" with 23 comments never intersects its options button, which stays visible and opens its menu

  Scenario: Full meaning kept
    Then separate-card-metadata-controls: at 320 by 640 the metadata of that Drop card by "contributor_with_an_unusually_long_github_login" with 23 comments still holds the full author name and the comment count in its text or accessible name while its options button stays clear of it
