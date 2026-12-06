# Separate Drop card metadata from options button

Slug: separate-card-metadata-controls
Model: not applicable — a layout repair of existing card markup, without new state or business rules

<!-- prettier-ignore-start -->

Acceptance:
- .kogen/intents/separate-card-metadata-controls/acceptance.feature
- features/steps/separate-card-metadata-controls__run.js
- features/steps/separate-card-metadata-controls__driver/footer_test.exs

<!-- prettier-ignore-end -->

On the home page, the footer of a Drop card shows the comment metadata (author, relative time, comment count) on the left and the options button on the right. At 320 by 640 CSS pixels a long author name pushes the metadata about 10 px under the options button, although the page itself does not overflow horizontally. After this change the metadata and the options button share the footer row without their boxes intersecting at 320, 390 and 1280 px wide, and the options button is not pushed or clipped outside its card. The metadata may wrap or truncate; the Build chooses. The full author name and the comment count stay readable from the metadata element's text or its accessible name (a title or aria-label) when the visible text is cut. The options button stays visible and clickable and still opens its menu.

Only the Drop card footer markup in `drop_card` and its directly related styles change. The sponsor card, other pages and components, the type scale, the masonry layout, sponsors and the menu behaviour are out of scope. The Build also adds a browser feature test in `test/elixir_drops_web/features/` beside `ui_visual_test.exs`, using the same helpers, that seeds one Drop whose author name is at least 30 characters long and that has a multi-digit comment count, and checks the footer at 320, 390 and 1280 px wide with the same assertions as the acceptance driver. Nothing is retired or replaced.

## Decisions

- The card's metadata element stays the existing `.drop-meta` element inside `.drop-card`, and the options button stays the existing `#drop-card-menu-btn-<drop id>` button; the browser checks measure those two boxes, so their class and id must not change. (evidence: lib/elixir_drops_web/live/drop_components.ex) (source: request)
- Do not edit the shared `.drop-meta` rule in masonry.css, because the sponsor card also uses it and the sponsor card is out of scope; scope the repair to the `drop_card` footer markup (utility classes or a footer-only rule). (constraint: sponsor card markup and styles unchanged) (evidence: lib/elixir_drops_web/live/drop_components.ex; assets/css/components/masonry.css) (source: request)
- A correct result keeps the options button visible, inside its card and clickable at every width, keeps the author name at least as large as the card body text and the other metadata at least 12 px (the sizes today), and never repairs the overlap by only shrinking fonts or hiding the button. If the visible text is cut, a title or aria-label on the metadata must hold the full author name. (decision: D3, round 1) (evidence: lib/elixir_drops_web/live/drop_components.ex; assets/css/components/masonry.css) (source: request)
- Acceptance runs a slug-owned browser test through Cucumber steps that launch that single ExUnit test with the project's FeatureCase, local sandbox and pinned Playwright, because acceptance may not depend on a test file the Build has to invent. The fixture is one Drop by a user whose GitHub username has 47 characters, with 23 comments, viewed signed out on the home page at 320 by 640, 390 by 844 and 1280 by 800. The runner sets PW_TIMEOUT because the test configuration defaults to 500 ms, which is too short to open a browser page. (decision: D4, round 1) (evidence: test/support/feature_case.ex; test/support/feature_helpers.ex; config/test.exs; features/steps/reveal-profile-reply-on-mobile__driver/discussion_test.exs; test/elixir_drops_web/features/ui_visual_test.exs) (source: request)
- Overlap means the two boxes share more than half a pixel in both axes; touching boxes are not an overlap. The check also covers any visible descendant of the metadata element after clipping by overflow-hidden ancestors, so content that spills under the button while the container box looks small is rejected. (decision: D5, round 1) (assumption: a 0.5 px tolerance is acceptable for sub-pixel layout) (source: request)
- Metadata element stays .drop-meta inside .drop-card and the options button stays #drop-card-menu-btn-<id>; the repair is scoped to the drop_card footer markup, not the shared .drop-meta rule used by the sponsor card. (decision: D1, round 1) (evidence: lib/elixir_drops_web/live/drop_components.ex; assets/css/components/masonry.css) (assumption: Readiness has not yet run the browser driver; actual rendering at 320 px of the correct overlay (flex-wrap, min-w-0, truncate with title) is unverified by this session.) (source: request)
- Acceptance runs a slug-owned ExUnit browser test through one Cucumber step with focused good (1280) and bad (320) observer controls on the unchanged tree. (decision: D2, round 1) (evidence: test/support/feature_case.ex; test/support/feature_helpers.ex; features/steps/reveal-profile-reply-on-mobile__driver/discussion_test.exs; test/elixir_drops_web/features/ui_visual_test.exs) (assumption: The driver was only syntax-checked in this session (node --check, Code.string_to_quoted); it was not run against the app, per the session rules.) (source: request)

## Source comparison

- Addressed: no overlap at 320, 390 and 1280 px, with the options button visible, clickable and opening its menu; acceptance.feature and the driver `footer_test.exs` measure the rendered boxes of `.drop-meta`, the options button and its card, hit-test the button and click it.
- Addressed: full meaning kept; the driver reads the metadata text and the title and aria-label of its elements for the full author name and the comment count, and requires a title or aria-label with the full author name whenever the visible text is cut. A version that hides the button, that only shrinks fonts below the card text size or that cuts the author name with no full text is rejected by the wrong-implementation controls.
- Addressed: the Build adds a feature test in `test/elixir_drops_web/features/` beside `ui_visual_test.exs` with the same helpers; it is listed under Tests and mirrors the acceptance driver's assertions. Acceptance does not run it by name.
- Omitted by request: other pages and components, the type scale, masonry layout, sponsors and menu behaviour. The existing `ui_visual_test.exs` remains unchanged and keeps covering the card menu and feed overflow.

## Tests

- The metadata and the options button never intersect at 320, 390 and 1280 px, and the button stays visible, clickable and opens its menu: a new feature test in test/elixir_drops_web/features/ using the long-author, multi-digit-count fixture (scenario)
- The full author name and comment count stay readable from the metadata text or accessible name, with a title or aria-label when text is cut: the same feature test, and the acceptance scenarios through features/steps/separate-card-metadata-controls__run.js (scenario)
- The card menu, feed overflow and contrast behaviour stay intact: test/elixir_drops_web/features/ui_visual_test.exs, unchanged (existing)

## Feasibility

- evidence: {"id":"footer-browser-observer","kind":"observer","inputs":[".kogen/project.yaml","config/test.exs","test/support/feature_case.ex","test/support/feature_helpers.ex"],"observers":["features/steps/separate-card-metadata-controls__run.js","features/steps/separate-card-metadata-controls__driver/footer_test.exs"],"checks":[{"name":"good","command":"log=$(mktemp) || exit 4; if ! mise exec -- node assets/node_modules/playwright/cli.js install chromium >\"$log\" 2>&1; then cat \"$log\" >&2; rm -f \"$log\"; exit 4; fi; rm -f \"$log\"; \"$KOGEN_NODE\" features/steps/separate-card-metadata-controls__run.js good","exit":0,"output":"observer accepted the separated footer at 1280\n"},{"name":"bad","command":"log=$(mktemp) || exit 4; if ! mise exec -- node assets/node_modules/playwright/cli.js install chromium >\"$log\" 2>&1; then cat \"$log\" >&2; rm -f \"$log\"; exit 4; fi; rm -f \"$log\"; \"$KOGEN_NODE\" features/steps/separate-card-metadata-controls__run.js bad","exit":1,"output":"observer rejected the overlapping footer at 320\n"}]}
- The observer controls run the same browser test as acceptance on one viewport each: good runs a short author name at 1280 by 800 on the unchanged tree and must pass; bad runs the 47-character author at 320 by 640 on the unchanged tree and must fail with at least one footer problem. They were not run by this external shaping session; Kogen's readiness executes them.
