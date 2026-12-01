Feature: Reproducible ElixirDrops formatter baseline

  Scenario Outline: The repository checker distinguishes original and formatted input
    Given elixirdrops-reproducible-formatter-ci-baseline: the formatter input is "<input>"
    Then elixirdrops-reproducible-formatter-ci-baseline: the repository formatter rejects it before repair and accepts it after formatting

    Examples:
      | input                  |
      | signed-base JavaScript |
      | unformatted TOML       |

  Scenario: The complete checkout passes the pinned formatter
    Then elixirdrops-reproducible-formatter-ci-baseline: the pinned formatter accepts the complete checkout
