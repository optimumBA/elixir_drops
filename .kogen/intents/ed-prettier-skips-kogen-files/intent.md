# Skip Kogen-generated files in prettier check

Slug: ed-prettier-skips-kogen-files
Model: not applicable — this edits an ignore list of a formatting check and has no application state

<!-- prettier-ignore-start -->

Acceptance:
- .kogen/intents/ed-prettier-skips-kogen-files/acceptance.feature
- features/steps/ed-prettier-skips-kogen-files__prettier.js

<!-- prettier-ignore-end -->

`make prettier-check` fails on main because Prettier reports files that Kogen writes and protects: the Intent files under `.kogen/intents/` and the generated step files in `features/steps/` whose names contain a double underscore (`__`). No Build can reformat them. The outcome is that `.prettierignore` lists the `.kogen/` directory and the double-underscore entries directly in `features/steps/`, so `make prettier-check` exits 0 on main, does not name any file under `.kogen/` or any `features/steps/` entry with `__` in its name, and still exits non-zero and names an unformatted hand-written file such as one under `assets/`.

The change is limited to `.prettierignore`: no edit to the `prettier-check` target in the `Makefile`, to `.prettierrc.js` or to the generated files, and nothing else is newly ignored. Nothing is replaced or removed.

## Decisions

- Add exactly two anchored entries to `.prettierignore`: `/.kogen/` and `/features/steps/*__*`. The second also covers generated helper directories such as `features/steps/<slug>__driver/`, which are Kogen-written too. (decision: D1, round 1) (constraint: no other path pattern is added; `assets/`, other `features/` files such as `features/steps/README.md`, and step files without a double underscore stay checked) (evidence: .prettierignore; Makefile; .prettierrc.js; features/steps/README.md) (source: request)
- The `prettier-check` target and the Prettier configuration stay as they are; the fix is the ignore list only. (decision: D2, round 1) (constraint: Makefile and .prettierrc.js unchanged) (evidence: Makefile; .prettierrc.js) (source: request)
- Acceptance runs the real `make prettier-check` from the repository root, with the directory of the running Node binary first on PATH, and adds temporary unformatted fixture files that it removes again after each run. Each fixture is first confirmed unformatted by a direct Prettier check that ignores the ignore list, so a pass is never vacuous. (decision: D3, round 1) (constraint: each run is far inside the 120 s step limit; fixtures are removed in a finally block) (evidence: Makefile; .prettierrc.js) (assumption: the acceptance environment has `make` and the installed `assets/node_modules/prettier`, as the project's own `make ci` does) (source: request)

## Source comparison

- Request acceptance 1 (`make prettier-check` exits 0 on main with the change) is addressed by the scenario "The check passes on main". Acceptance 2 (an unformatted JSON Intent file under `.kogen/intents/` is not named) is addressed by "Intent files under the kogen directory are not named". Acceptance 3 (an unformatted hand-written JavaScript file under `assets/` makes the check exit non-zero and be named) is addressed by "Hand-written assets code is still checked". The request's "double-underscore step files in `features/steps/`" is also pinned by "Only generated step files are skipped": an unformatted `__` step file is not named, an unformatted step file without `__` is. Nothing is omitted or superseded.

## Tests

- `make prettier-check` exits 0 on main: acceptance scenario that runs the real target (scenario)
- Unformatted Intent files under `.kogen/intents/` are not reported: acceptance scenario that adds one and runs the real target (scenario)
- Hand-written `assets/` code is still checked: acceptance scenario that adds an unformatted file and expects non-zero exit naming it (regression)
- Only the double-underscore step files are skipped: acceptance scenario with one `__` and one plain unformatted step file (regression)

## Feasibility

- none
