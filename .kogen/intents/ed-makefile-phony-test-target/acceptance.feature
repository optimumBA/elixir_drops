Feature: The ci, test and prettier-check Makefile targets always run
  This feature checks the Makefile in a scratch copy that already holds an entry
  named after every target, because the repository root has a test directory and
  a target without a phony declaration is then treated as already built.

  Scenario: Running a dry run of the test target (make -n test) from the repository root prints the compile, mix ci and ecto.rollback steps of the ci recipe
    Given ed-makefile-phony-test-target: a scratch copy of the repository Makefile beside existing entries named ci and test and prettier-check and spec
    When ed-makefile-phony-test-target: make -n "test" is run in the scratch copy
    Then ed-makefile-phony-test-target: the dry run succeeds and prints these lines in order:
      | MIX_ENV=test mix compile --warnings-as-errors      |
      | mix ci                                             |
      | MIX_ENV=test mix ecto.rollback --all --quiet       |

  Scenario: Running a dry run of the ci target (make -n ci) from the repository root prints the full ci recipe
    Given ed-makefile-phony-test-target: a scratch copy of the repository Makefile beside existing entries named ci and test and prettier-check and spec
    When ed-makefile-phony-test-target: make -n "ci" is run in the scratch copy
    Then ed-makefile-phony-test-target: the dry run succeeds and prints these lines in order:
      | MIX_ENV=test mix compile --warnings-as-errors      |
      | mix ci                                             |
      | MIX_ENV=test mix ecto.rollback --all --quiet       |
      | echo "=== CI: ALL PASSED ==="                     |

  Scenario: Running a dry run of the prettier-check target (make -n prettier-check) prints the prettier command against the assets node_modules install
    Given ed-makefile-phony-test-target: a scratch copy of the repository Makefile beside existing entries named ci and test and prettier-check and spec
    When ed-makefile-phony-test-target: make -n "prettier-check" is run in the scratch copy
    Then ed-makefile-phony-test-target: the dry run succeeds and prints these lines in order:
      | node assets/node_modules/prettier/bin/prettier.cjs --check . |

  Scenario: Running a dry run of the spec target (make -n spec) prints the check_quint.py script invocation
    Given ed-makefile-phony-test-target: a scratch copy of the repository Makefile beside existing entries named ci and test and prettier-check and spec
    When ed-makefile-phony-test-target: make -n "spec" is run in the scratch copy
    Then ed-makefile-phony-test-target: the dry run succeeds and prints these lines in order:
      | python3 scripts/check_quint.py |
