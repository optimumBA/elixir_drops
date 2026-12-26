Feature: Newsletter subscription and Resend mailer
  This feature verifies the newsletter_subscribers migration, double-opt-in
  subscription flow, rate limits, GET-vs-POST safety, Drop and archive forms,
  production Resend runtime configuration, sanitization, and behavioral specs.

  Scenario: Migration creates and rolls back newsletter_subscribers cleanly
    Given add-newsletter-subscription-and-resend: the test database is ready
    When add-newsletter-subscription-and-resend: the newsletter migration check runs
    Then add-newsletter-subscription-and-resend: the newsletter_subscribers table has all required columns, unique lowercased email index, and clean rollback

  Scenario: Subscribe endpoint handles new, pending, active, unsubscribed, invalid emails and rate limits
    Given add-newsletter-subscription-and-resend: newsletter subscriptions are enabled
    When add-newsletter-subscription-and-resend: a visitor submits subscribe requests across new, pending, active, unsubscribed, invalid, and rate-limited cases
    Then add-newsletter-subscription-and-resend: subscribe enforces CSRF, uniform valid responses, active suppression, invalid rejection, and hourly address and IP limits

  Scenario: Confirm and unsubscribe routes keep GET read-only and mutate only on POST
    Given add-newsletter-subscription-and-resend: a pending newsletter subscriber exists
    When add-newsletter-subscription-and-resend: a visitor exercises confirm and unsubscribe routes with GET, POST, expired, and unknown tokens
    Then add-newsletter-subscription-and-resend: GET changes nothing, POST confirms only non-expired pending tokens within 7 days, POST unsubscribes and clears tokens, and invalid tokens return non-500

  Scenario: Drop and archive pages show the subscribe form when enabled and disable cleanly without RESEND_API_KEY
    Given add-newsletter-subscription-and-resend: a published Drop exists
    When add-newsletter-subscription-and-resend: the Drop page, archive page, and production runtime configuration are checked with and without RESEND_API_KEY
    Then add-newsletter-subscription-and-resend: enabled pages render the subscribe form, auth routes stay unchanged, privacy is absent, and missing RESEND_API_KEY disables forms and returns 404

  Scenario: Sanitization script, env sample, and behavioral specs reflect newsletter subscriptions
    Given add-newsletter-subscription-and-resend: the repository housekeeping and specification files exist
    When add-newsletter-subscription-and-resend: the sanitization script, env sample, and spec files are checked
    Then add-newsletter-subscription-and-resend: sanitization deletes newsletter_subscribers rows, env sample includes RESEND_API_KEY, and domain, http, and coverage specs are updated
