Feature: Prettier check skips vendored third-party assets
  This feature covers make prettier-check, which format-checks every tracked file that is not ignored.

  Scenario: A badly formatted vendored bundle is tolerated
    When ed-prettier-skips-vendored-assets: a maintainer mis-formats "assets/vendor/topbar.js" and runs make prettier-check
    Then ed-prettier-skips-vendored-assets: it exits 0

  Scenario: A badly formatted first-party script is still rejected
    When ed-prettier-skips-vendored-assets: a maintainer mis-formats "assets/js/hooks/masonry.js" and runs make prettier-check
    Then ed-prettier-skips-vendored-assets: it exits non-zero and names the edited file

  Scenario: A badly formatted first-party stylesheet is still rejected
    When ed-prettier-skips-vendored-assets: a maintainer mis-formats "assets/css/app.css" and runs make prettier-check
    Then ed-prettier-skips-vendored-assets: it exits non-zero and names the edited file

  Scenario: A file whose name merely contains vendor is still checked
    When ed-prettier-skips-vendored-assets: a maintainer creates the badly formatted "assets/js/vendor_notes.js" and runs make prettier-check
    Then ed-prettier-skips-vendored-assets: it exits non-zero and names the edited file
