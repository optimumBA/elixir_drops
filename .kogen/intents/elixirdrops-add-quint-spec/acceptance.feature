Feature: Living spec state model
  This feature runs the spec check in a disposable copy of the checkout.

  Scenario: The spec check passes with feature files present
    Given elixirdrops-add-quint-spec: a disposable copy of the checkout
    When elixirdrops-add-quint-spec: I run "sh spec/check.sh" in the copy
    Then elixirdrops-add-quint-spec: the command succeeds
    And elixirdrops-add-quint-spec: "spec/features/" holds a feature with a scenario

  Scenario: The state model names the subscription and screenshot states
    Given elixirdrops-add-quint-spec: a disposable copy of the checkout
    Then elixirdrops-add-quint-spec: the models under "spec/quint/" use the state "pending"
    And elixirdrops-add-quint-spec: the models under "spec/quint/" use the state "active"
    And elixirdrops-add-quint-spec: the models under "spec/quint/" use the state "unsubscribed"
    And elixirdrops-add-quint-spec: the models under "spec/quint/" use the state "completed"
    And elixirdrops-add-quint-spec: the models under "spec/quint/" use the state "failed"

  Scenario: A violated invariant fails the spec check
    Given elixirdrops-add-quint-spec: a disposable copy of the checkout
    When elixirdrops-add-quint-spec: I run "sh spec/check.sh" in the copy
    Then elixirdrops-add-quint-spec: the command succeeds
    When elixirdrops-add-quint-spec: I break the invariant of the models under "spec/quint/"
    And elixirdrops-add-quint-spec: I run "sh spec/check.sh" in the copy
    Then elixirdrops-add-quint-spec: the command fails

  Scenario: Every build verifies the living spec
    Given elixirdrops-add-quint-spec: a disposable copy of the checkout
    And elixirdrops-add-quint-spec: the root model gate is replaced by a passing stand-in
    When elixirdrops-add-quint-spec: I run "make spec" in the copy
    Then elixirdrops-add-quint-spec: the command succeeds
    And elixirdrops-add-quint-spec: there is a state model under "spec/quint/"
    When elixirdrops-add-quint-spec: I break the invariant of the models under "spec/quint/"
    And elixirdrops-add-quint-spec: I run "make spec" in the copy
    Then elixirdrops-add-quint-spec: the command fails
