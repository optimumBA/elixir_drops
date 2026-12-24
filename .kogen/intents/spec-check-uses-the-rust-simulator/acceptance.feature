Feature: Spec check uses the Rust simulator

  This feature verifies that the Quint model gate runs with the Rust simulator,
  the verification documentation reflects that choice and evaluator cache, and
  the checked-in validation receipt matches a full Rust run of the script.

  Scenario: Focused model gate run records the Rust backend
    Given spec-check-uses-the-rust-simulator: the repository checkout
    When spec-check-uses-the-rust-simulator: I run the model gate for model "http" with 5 samples and seed 1009
    Then spec-check-uses-the-rust-simulator: the model gate succeeds and "tmp/quint/latest.json" records backend "rust"

  Scenario: The model gate script passes no TypeScript backend flag
    Given spec-check-uses-the-rust-simulator: the repository checkout
    When spec-check-uses-the-rust-simulator: I read "scripts/check_quint.py"
    Then spec-check-uses-the-rust-simulator: the file has 0 occurrences of "backend=typescript"

  Scenario: Verification documentation describes the Rust simulator and evaluator cache
    Given spec-check-uses-the-rust-simulator: the repository checkout
    When spec-check-uses-the-rust-simulator: I read "spec/verification.md"
    Then spec-check-uses-the-rust-simulator: the file has 0 case-insensitive occurrences of "typescript"
    And spec-check-uses-the-rust-simulator: the file mentions "~/.quint" at least once

  Scenario: Checked-in validation receipt matches a full Rust run of check_quint.py
    Given spec-check-uses-the-rust-simulator: the repository checkout
    When spec-check-uses-the-rust-simulator: I validate "spec/validation.json" against "scripts/check_quint.py"
    Then spec-check-uses-the-rust-simulator: the validation receipt summary is "rust True 6 3"
