Feature: Canonical Drop slugs

  This feature moves each Drop to the address /d/:short_id/:slug.

  Background:
    Given canonical-drop-slugs: these titles and slugs:
      | title                                 | slug                           |
      | "Hello, World!"                       | hello-world                    |
      | "Crème Brûlée à la Elixir"            | creme-brulee-a-la-elixir       |
      | "  --Phoenix 1.8: LiveView & OTP--  " | phoenix-1-8-liveview-otp       |
      | "Avoid File.cd!/2 in async tests"     | avoid-file-cd-2-in-async-tests |
      | "Łódź ⚡ tips"                         | odz-tips                       |
      | "!!!"                                 | drop                           |
      | "日本語"                              | drop                           |

  Scenario: A Drop stores the slug of its title
    Then canonical-drop-slugs: the driver test "create and title change store the expected slugs" passes
    And canonical-drop-slugs: the driver test "a blank slug is filled on the next changeset" passes

  Scenario: The reversible migration backfills existing Drops
    Then canonical-drop-slugs: rolling the slug migration back and running it again fills the slug of every existing Drop, 200 more included, and forbids a missing slug

  Scenario: Bare and wrong addresses move permanently to the slug URL
    Then canonical-drop-slugs: the driver test "the bare URL and a wrong slug answer 301 to the slug URL with the query string" passes
    And canonical-drop-slugs: the driver test "an unknown short ID answers 404 with no redirect" passes

  Scenario: The slug URL is the canonical Drop page
    Then canonical-drop-slugs: the driver test "the slug URL renders the Drop with its canonical link and JSON-LD" passes
    And canonical-drop-slugs: the driver test "live navigation to a stale slug replaces it with the current slug" passes
    And canonical-drop-slugs: the driver test "the code snippet URL still reaches the snippet page" passes

  Scenario: Markdown names the slug URL
    Then canonical-drop-slugs: the driver test "the .md URL names the slug URL as canonical and cache hits skip the database" passes
    And canonical-drop-slugs: the driver test "the slug URL asked for as Markdown answers the Drop Markdown" passes

  Scenario: Feeds, email and pages link to the slug URL
    Then canonical-drop-slugs: the driver test "the sitemap, feed, digest email and Markdown link to the slug URL" passes
    And canonical-drop-slugs: the driver test "home, Drop, related, topic and archive pages link to the slug URL" passes
    And canonical-drop-slugs: the driver test "profile and notification links use the slug URL and keep the comment" passes
    And canonical-drop-slugs: the driver test "saving a Drop redirects to its slug URL" passes
    And canonical-drop-slugs: the driver test "sitemap and feed queries do not grow with the number of Drops" passes
