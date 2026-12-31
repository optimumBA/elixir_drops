Feature: Account, subscription and Drop lifecycle
  Readable examples of spec/quint/lifecycle.qnt. They are not executed against the application.

  Scenario: Logging out ends the account session
    Given a user has logged in
    When the user logs out
    Then the user can no longer publish a Drop

  Scenario: A subscription is confirmed and later unsubscribed
    Given a visitor has subscribed and the subscription is "pending"
    When the visitor confirms within 7 days
    Then the subscription is "active"
    When the visitor unsubscribes
    Then the subscription is "unsubscribed"

  Scenario: An expired confirmation is rejected
    Given a subscription has been "pending" for more than 7 days
    When the visitor tries to confirm it
    Then the subscription stays "pending"

  Scenario: Confirmation is resent only after 1 hour
    Given a subscription is "pending"
    When the visitor subscribes again within 1 hour
    Then no new confirmation is sent
    When the visitor subscribes again after 1 hour
    Then a new confirmation is sent

  Scenario: Only the author edits a Drop
    Given a signed-in user has published a Drop
    When another signed-in user tries to edit it
    Then the Drop stays unchanged

  Scenario: A Drop without code needs no screenshot
    Given a signed-in user
    When the user publishes a Drop without a code block
    Then the screenshot is "skipped"

  Scenario: A failed screenshot completes on retry
    Given a signed-in user has published a Drop with a code block
    And the screenshot is "pending"
    When screenshot generation fails
    Then the screenshot is "failed"
    When the retry succeeds
    Then the screenshot is "completed"
