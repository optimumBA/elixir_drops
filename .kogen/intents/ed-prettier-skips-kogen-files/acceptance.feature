Feature: Prettier check skips the files Kogen generates
  This feature covers make prettier-check, which formats-checks the whole repository.

  Scenario: A maintainer runs make prettier-check on main with this change
    When ed-prettier-skips-kogen-files: a maintainer runs make prettier-check
    Then ed-prettier-skips-kogen-files: it exits 0

  Scenario: A maintainer adds an Intent file holding unformatted JSON under `.kogen/intents/` and runs make prettier-check
    When ed-prettier-skips-kogen-files: a maintainer adds an unformatted JSON Intent file and runs make prettier-check
    Then ed-prettier-skips-kogen-files: the check output does not name the added file

  Scenario: A maintainer adds an unformatted hand-written JavaScript file under `assets/` and runs make prettier-check
    When ed-prettier-skips-kogen-files: a maintainer adds an unformatted hand-written JavaScript file to assets and runs make prettier-check
    Then ed-prettier-skips-kogen-files: it exits non-zero and names the added file

  Scenario: Only generated step files are skipped
    When ed-prettier-skips-kogen-files: a maintainer adds an unformatted step file without a double underscore and one with a double underscore and runs make prettier-check
    Then ed-prettier-skips-kogen-files: the check output names the hand-written step file
    And ed-prettier-skips-kogen-files: the check output does not name the generated step file
