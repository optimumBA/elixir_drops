Feature: make ci names why the database cannot be reached

  Scenario: PostgreSQL refuses the connection
    Given repair-main-27bc9895: PostgreSQL refuses the connection when the database is created
    When repair-main-27bc9895: a developer runs make ci
    Then repair-main-27bc9895: make ci exits with a failure
    And repair-main-27bc9895: the last line before make's own error contains "failed to connect:"
    And repair-main-27bc9895: the last line before make's own error contains "connection refused - :econnrefused"
    And repair-main-27bc9895: mix ci is not run
