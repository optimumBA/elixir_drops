# Declare the ci and test Makefile targets phony

Slug: ed-makefile-phony-test-target
Model: not applicable — the change is a static declaration in a Makefile and has no application state
Acceptance:
- .kogen/intents/ed-makefile-phony-test-target/acceptance.feature
- features/steps/ed-makefile-phony-test-target__make.js

The `Makefile` at the repository root declares only the `spec` and `prettier-check` targets phony. The repository root has a `test` directory, so make treats a target named `test` as already built, and `ci`, which `test` depends on, is not protected against an entry of the same name either. The outcome is that the `ci`, `test`, `prettier-check` and `spec` targets are all declared phony, so each always runs its recipe. Only the `Makefile` changes: no recipe, target or other file is added, removed or reworded, and the existing `spec` and `prettier-check` phony declarations stay.

## Decisions
- Add `ci` and `test` to the phony declarations of the root `Makefile`, extending the existing `.PHONY: spec` and `.PHONY: prettier-check` declarations rather than replacing them. (constraint: every recipe keeps its exact current text; only `Makefile` changes) (evidence: Makefile) (source: request)
- Acceptance copies the real `Makefile` into a scratch directory that already holds a `ci` directory, a `test` directory and `prettier-check` and `spec` files, and runs `make -n <target>` there, because a scratch copy lets the colliding names exist without touching the repository root and makes the undeclared-phony case observable. It checks exit status zero, no "is up to date" or "Nothing to be done" message, and the expected recipe lines in order. (constraint: each dry run executes no recipe command and finishes within seconds) (evidence: Makefile; features/steps/ed-ci-run-format-checks-first__ci.js) (assumption: `make` is available to the acceptance run; the shaper observed GNU Make 3.81 on this machine in a command not retained by Kogen, where the unchanged Makefile printed that ci is up to date and nothing to be done for test in such a scratch copy, and the repository-root `make -n test` already prints the recipe because no entry named ci exists there) (source: request)
- `prettier-check` and `spec` are already phony in the current `Makefile`; their scenarios are kept-property guards that reject an implementation which drops or replaces those declarations. (evidence: Makefile) (source: request)

## Source comparison
- Request acceptance 1 (make -n test prints the compile, mix ci and ecto.rollback steps) is addressed by the scenario of that name; 2 (make -n ci prints the full recipe including mix ci and the ALL PASSED echo even when a ci entry exists) by the ci scenario; 3 (make -n prettier-check prints the prettier command even when a prettier-check file exists) by the prettier-check scenario; 4 (make -n spec prints the check_quint.py invocation) by the spec scenario. The request's statement that the unchanged tree prints "up to date" for test is not observed at the repository root, only in the scratch copy with a ci entry; the scenarios therefore use the scratch copy. Nothing is omitted or superseded.

## Tests
- make -n test, make -n ci, make -n prettier-check and make -n spec each print their recipe when entries with the same names exist: acceptance scenarios that run make -n in a scratch copy of the Makefile (scenario)

## Feasibility
- none
