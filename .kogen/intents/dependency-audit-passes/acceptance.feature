Feature: The dependency audit passes
  This feature covers mix.lock, the plug requirement in mix.exs and the mix hex.audit step of make ci.
  It replaces nothing in .kogen/intents/patch-db-connection-cve-2026-133555/acceptance.feature. That file
  describes an earlier change only and stays as it is.

  Scenario: A maintainer audits the locked dependencies
    When dependency-audit-passes: a maintainer fetches the locked dependencies and runs mix hex.audit
    Then dependency-audit-passes: the output of mix hex.audit names none of these advisories:
      | EEF-CVE-2026-141131 |
      | EEF-CVE-2026-147783 |
      | EEF-CVE-2026-150083 |
      | EEF-CVE-2026-155471 |
    And dependency-audit-passes: mix hex.audit exits 0, or fails only on advisories published after 23 December 2026 that no release fixes
    And dependency-audit-passes: "mix.exs" still contains these lines:
      """
      "format --check-formatted",
      "cmd make prettier-check",
      "cmd mix hex.audit",
      "sobelow --config .sobelow-conf --compact --quiet",
      "credo --strict --format oneline",
      "dialyzer --quiet-with-result",
      "test --cover --warnings-as-errors"
      ],
      """
    And dependency-audit-passes: "Makefile" still contains these lines:
      """
      ci:
      @echo "=== CI: compile ==="
      MIX_ENV=test mix compile --warnings-as-errors
      @echo "=== CI: mix ci (deps.unlock, deps.audit, hex.audit, sobelow, format, prettier, credo, dialyzer, test) ==="
      mix ci
      @echo "=== CI: ecto.rollback ==="
      MIX_ENV=test mix ecto.rollback --all --quiet
      @echo "=== CI: ALL PASSED ==="
      """

  Scenario: Only what the audit needs moves in the lock
    Then dependency-audit-passes: mix.lock has these packages at this version or later:
      | package | version |
      | hackney | 4.14.0  |
      | plug    | 1.21.0  |
    And dependency-audit-passes: mix.lock keeps these packages at their recorded version, unless an advisory published after 23 December 2026 moves them:
      | package                    | version                                  |
      | appsignal                  | 81cde13c4320c71c111532448a6a6938d5aeae82 |
      | appsignal_phoenix          | 2.8.2                                    |
      | appsignal_plug             | 2.1.3                                    |
      | autumn                     | 0.2.3                                    |
      | bandit                     | 1.14.1                                   |
      | bunt                       | 1.0.0                                    |
      | castore                    | 1.0.22                                   |
      | cc_precompiler             | 0.1.11                                   |
      | circular_buffer            | 1.0.0                                    |
      | combine                    | 0.10.0                                   |
      | credo                      | 1.7.19                                   |
      | db_connection              | 2.10.3                                   |
      | decimal                    | 3.2.1                                    |
      | decorator                  | 1.4.0                                    |
      | dialyxir                   | 1.4.3                                    |
      | dns_cluster                | 0.2.0                                    |
      | doctest_formatter          | 0.4.1                                    |
      | earmark_parser             | 1.4.40                                   |
      | ecto                       | 3.15.0                                   |
      | ecto_sql                   | 3.15.0                                   |
      | elixir_make                | 0.9.0                                    |
      | erlex                      | 0.2.7                                    |
      | esbuild                    | 0.10.0                                   |
      | ex_doc                     | 0.34.1                                   |
      | ex_machina                 | 2.8.0                                    |
      | excoveralls                | 0.18.1                                   |
      | expo                       | 0.5.2                                    |
      | faker                      | 0.18.0                                   |
      | file_system                | 1.0.0                                    |
      | finch                      | 0.21.0                                   |
      | fine                       | 0.1.4                                    |
      | flame                      | 0.5.2                                    |
      | floki                      | 0.36.3                                   |
      | gettext                    | 0.24.0                                   |
      | github_workflows_generator | 0.1.3                                    |
      | glob_ex                    | 0.1.11                                   |
      | heroicons                  | 0435d4ca364a608cc75e2f8683d374e55abbae26 |
      | hpax                       | 1.1.1                                    |
      | httpoison                  | 3.0.0                                    |
      | igniter                    | 0.7.2                                    |
      | jason                      | 1.4.5                                    |
      | kogen_credo                | 0.1.0                                    |
      | lazy_html                  | 0.1.13                                   |
      | makeup                     | 1.1.2                                    |
      | makeup_elixir              | 0.16.2                                   |
      | makeup_erlang              | 1.0.0                                    |
      | mdex                       | 0.1.18                                   |
      | mint                       | 1.12.1                                   |
      | mix_audit                  | 2.1.3                                    |
      | mox                        | 1.2.0                                    |
      | nimble_options             | 1.1.1                                    |
      | nimble_ownership           | 1.0.0                                    |
      | nimble_parsec              | 1.4.0                                    |
      | nimble_pool                | 1.1.0                                    |
      | oauth2                     | 2.1.0                                    |
      | oban                       | 2.20.1                                   |
      | optimum_credo              | 0.5.0                                    |
      | owl                        | 0.13.0                                   |
      | phoenix                    | 1.8.19                                   |
      | phoenix_ecto               | 4.6.5                                    |
      | phoenix_html               | 4.4.0                                    |
      | phoenix_live_dashboard     | 0.8.4                                    |
      | phoenix_live_reload        | 1.5.3                                    |
      | phoenix_live_view          | 300bbea7147da6a8c6dc93f49e950b44068db0e9 |
      | phoenix_pubsub             | 2.4.1                                    |
      | phoenix_template           | 1.1.0                                    |
      | phoenix_test               | 0.8.2                                    |
      | phoenix_test_playwright    | 0.7.1                                    |
      | postgrex                   | 0.23.1                                   |
      | req                        | 0.7.5                                    |
      | rewrite                    | 1.2.0                                    |
      | rustler                    | 0.34.0                                   |
      | rustler_precompiled        | 0.7.2                                    |
      | sobelow                    | 0.13.0                                   |
      | sourceror                  | 1.11.0                                   |
      | spitfire                   | 0.3.9                                    |
      | swoosh                     | 1.30.0                                   |
      | tailwind                   | 0.4.1                                    |
      | telemetry_metrics          | 1.0.0                                    |
      | telemetry_poller           | 1.1.0                                    |
      | tesla                      | 1.22.0                                   |
      | text_diff                  | 0.1.0                                    |
      | thousand_island            | 1.6.0                                    |
      | tidewave                   | 0.3.2                                    |
      | timex                      | 3.7.11                                   |
      | toml                       | 0.7.0                                    |
      | tzdata                     | 1.2.2                                    |
      | ueberauth                  | 0.10.8                                   |
      | ueberauth_github           | 0.8.3                                    |
      | wallaby                    | dccde7d9f8be4b1789e0fbdf871bc22524e42a5c |
      | web_driver_client          | 0.3.0                                    |
      | websock                    | 0.5.4                                    |
      | websock_adapter            | 0.7.2                                    |
      | yamerl                     | 0.10.0                                   |
      | yaml_elixir                | 2.13.0                                   |
    And dependency-audit-passes: "config/config.exs" still contains these lines:
      """
      config :wallaby,
        chromedriver: [
          headless: true
        ],
      """
    And dependency-audit-passes: "lib/elixir_drops_web/endpoint.ex" still contains these lines:
      """
      plug Plug.Parsers,
        parsers: [:urlencoded, :multipart, :json],
        pass: ["*/*"],
        json_decoder: Phoenix.json_library()
      """
