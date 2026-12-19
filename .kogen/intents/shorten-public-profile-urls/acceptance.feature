Feature: Short IDs in public profile URLs
  This feature replaces UUID public profile URLs with stable Drop-format short IDs
  under the /u/ prefix while retiring former UUID profile and tab URLs with HTTP 404.

  Scenario: As a guest, follow a contributor link from an existing Drop
    Given shorten-public-profile-urls: the test environment is ready
    Then shorten-public-profile-urls: following the contributor link from the Drop opens that contributor's short profile URL, and Drops and Comments links, comment and reply attribution, and the signed-in account menu all open each contributor's short URL

  Scenario: Open an existing contributor's profile and a newly created contributor's profile
    Given shorten-public-profile-urls: a pre-cutover contributor exists in the database before the latest migrations run
    Then shorten-public-profile-urls: both contributors have distinct stable short IDs in the Drop ID format and reloading either profile or opening either tab shows the correct contributor's profile visibility and content

  Scenario: Request the former UUID profile URL and both UUID tab URLs over HTTP
    Given shorten-public-profile-urls: the test environment is ready
    Then shorten-public-profile-urls: the UUID profile URL, both UUID tab URLs, and an unknown short ID each return 404 without redirecting while an existing Drop short URL still resolves
