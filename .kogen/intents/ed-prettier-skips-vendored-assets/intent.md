# Skip vendored assets in the Prettier check

Slug: ed-prettier-skips-vendored-assets
Model: not applicable — this edits an ignore list of a formatting check and has no application state

<!-- prettier-ignore-start -->

Acceptance:
- .kogen/intents/ed-prettier-skips-vendored-assets/acceptance.feature
- features/steps/ed-prettier-skips-vendored-assets__prettier.js

<!-- prettier-ignore-end -->

`make prettier-check` (the `prettier-check` target in `Makefile`, part of the CI alias) checks every file not listed in `.prettierignore`, including the vendored third-party bundles `assets/vendor/topbar.js` and `assets/vendor/heroicons.js`. Those files are upstream code, so an upstream update or regeneration that is not Prettier-formatted would fail the whole CI attempt although none of the app's own code changed. The outcome is that `.prettierignore` lists the vendor directory under `assets`, anchored with a leading slash, so vendored bundles are tolerated while first-party files such as `assets/js/app.js`, `assets/js/hooks/masonry.js` and `assets/css/app.css` stay checked.

The change is limited to `.prettierignore`: no edit to the `Makefile`, `.prettierrc.js` or the vendored files, and nothing else is newly ignored. Nothing is replaced or removed.

## Decisions

- Add exactly one entry to `.prettierignore`, `/assets/vendor/`, in the same anchored-directory style as the existing entries (for example `/lib/`). (constraint: no other pattern is added; the rest of `/assets`, all JavaScript and all CSS stay checked; a file whose name merely contains `vendor`, such as `assets/js/vendor_notes.js`, stays checked) (evidence: .prettierignore; Makefile; .prettierrc.js) (source: request)
- The `prettier-check` target and the Prettier configuration stay as they are; the fix is the ignore list only. (decision: D2, round 1) (constraint: Makefile and .prettierrc.js unchanged) (evidence: Makefile; .prettierrc.js) (source: request)
- Acceptance runs the real `make prettier-check` from the repository root, with the directory of the running Node binary first on PATH. Each scenario temporarily appends badly formatted code to one existing file, or creates one new file, confirms with a direct Prettier check that ignores the ignore list that the edit really is unformatted, and restores the repository in a finally block. (decision: D3, round 1) (constraint: each run is far inside the 120 s step limit) (evidence: Makefile; .prettierrc.js; .kogen/intents/ed-prettier-skips-kogen-files/intent.md) (assumption: the acceptance environment has `make` and the installed `assets/node_modules/prettier`, as the project's own `make ci` does) (source: request)
- Add exactly one entry /assets/vendor/ to .prettierignore, anchored like existing entries; Makefile and .prettierrc.js unchanged. (decision: D1, round 1) (constraint: no other ignore pattern added) (evidence: Makefile; features/steps/README.md) (assumption: Baseline prettier --check on HEAD passed in this session (run by shaper, not retained by Kogen); acceptance environment must have make and installed prettier.) (source: request)

## Source comparison

- Request acceptance 1 (a badly formatted `assets/vendor/topbar.js` is tolerated) is addressed by scenario "A badly formatted vendored bundle is tolerated"; 2 (`assets/js/hooks/masonry.js` with a trailing semicolon and double quotes is rejected and named) by "A badly formatted first-party script is still rejected"; 3 (`assets/css/app.css` with inconsistent indentation) by "A badly formatted first-party stylesheet is still rejected"; 4 (new `assets/js/vendor_notes.js`) by "A file whose name merely contains vendor is still checked". Nothing is omitted or superseded.

## Tests

- A badly formatted vendored bundle no longer fails `make prettier-check`: acceptance scenario that mis-formats `assets/vendor/topbar.js` and runs the real target (scenario)
- First-party JavaScript stays checked: acceptance scenario that mis-formats `assets/js/hooks/masonry.js` and expects a non-zero exit naming it (regression)
- First-party CSS stays checked: acceptance scenario that mis-formats `assets/css/app.css` and expects a non-zero exit naming it (regression)
- The vendor pattern is anchored: acceptance scenario that creates `assets/js/vendor_notes.js` and expects a non-zero exit naming it (regression)

## Feasibility

- none
