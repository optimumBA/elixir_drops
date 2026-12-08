Feature: The ci alias runs the format checks before the slow analyzers
  This feature covers the mix ci alias of mix.exs, which the project gate make ci runs.

  Scenario: A badly formatted Elixir file makes the ci run stop at the format check
    When ed-ci-run-format-checks-first: a new file "lib/ed_ci_order_fixture.ex" that is not formatted is added and mix ci is run
    Then ed-ci-run-format-checks-first: mix ci exits non-zero with the formatter error and no Hex audit or sobelow has started

  Scenario: A prettier violation in a front-end file stops the ci run before any security step
    When ed-ci-run-format-checks-first: a new file "assets/js/ed_ci_order_fixture.js" that is not formatted is added and mix ci is run
    Then ed-ci-run-format-checks-first: mix ci exits non-zero with the prettier complaint and no Hex audit or sobelow has started

  Scenario: A clean tree still passes every step in the new order
    When ed-ci-run-format-checks-first: the steps of the mix ci alias are listed
    Then ed-ci-run-format-checks-first: the steps are exactly, in this order:
      | deps.unlock --check-unused                       |
      | format --check-formatted                         |
      | cmd make prettier-check                          |
      | cmd mix hex.audit                                |
      | sobelow --config .sobelow-conf --compact --quiet |
      | credo --strict --format oneline                  |
      | dialyzer --quiet-with-result                     |
      | test --cover --warnings-as-errors                |
    Then ed-ci-run-format-checks-first: mix ci on the clean tree exits zero and runs each of these steps once, in this order:
      | deps.unlock --check-unused                       |
      | format --check-formatted                         |
      | cmd make prettier-check                          |
      | cmd mix hex.audit                                |
      | sobelow --config .sobelow-conf --compact --quiet |
      | credo --strict --format oneline                  |
      | dialyzer --quiet-with-result                     |
      | test --cover --warnings-as-errors                |
