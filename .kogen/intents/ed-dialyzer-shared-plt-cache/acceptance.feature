Feature: The Dialyzer PLT cache is shared across checkouts
  This feature reads the Dialyzer settings that the repository mix.exs returns
  and runs the real dialyxir task from two scratch checkouts against one shared
  PLT directory.

  Scenario: With ELIXIR_DROPS_PLT_DIR set to /tmp/drops-plts, reading the Dialyzer configuration from the Mix project config shows the project PLT file as /tmp/drops-plts/dialyzer.plt
    Given ed-dialyzer-shared-plt-cache: the environment variable "ELIXIR_DROPS_PLT_DIR" is set to "/tmp/drops-plts"
    When ed-dialyzer-shared-plt-cache: the Dialyzer configuration is read from the Mix project config
    Then ed-dialyzer-shared-plt-cache: the printed plt_file value is "/tmp/drops-plts/dialyzer.plt"

  Scenario: When ELIXIR_DROPS_PLT_DIR is unset and XDG_CACHE_HOME is set to /tmp/xdg, the Mix project config reports the project PLT file under /tmp/xdg/elixir_drops/plts
    Given ed-dialyzer-shared-plt-cache: the environment variable "ELIXIR_DROPS_PLT_DIR" is unset
    And ed-dialyzer-shared-plt-cache: the environment variable "XDG_CACHE_HOME" is set to "/tmp/xdg"
    When ed-dialyzer-shared-plt-cache: the Dialyzer configuration is read from the Mix project config
    Then ed-dialyzer-shared-plt-cache: the printed plt_file value is "/tmp/xdg/elixir_drops/plts/dialyzer.plt"

  Scenario: When ELIXIR_DROPS_PLT_DIR and XDG_CACHE_HOME are both unset, the Mix project config reports the project PLT file under the .cache folder of the home directory
    Given ed-dialyzer-shared-plt-cache: the environment variable "ELIXIR_DROPS_PLT_DIR" is unset
    And ed-dialyzer-shared-plt-cache: the environment variable "XDG_CACHE_HOME" is unset
    And ed-dialyzer-shared-plt-cache: the environment variable "HOME" is set to "/tmp/drops-home"
    When ed-dialyzer-shared-plt-cache: the Dialyzer configuration is read from the Mix project config
    Then ed-dialyzer-shared-plt-cache: the printed plt_file value is "/tmp/drops-home/.cache/elixir_drops/plts/dialyzer.plt"

  Scenario: Reading the core PLT path from the same Dialyzer configuration with ELIXIR_DROPS_PLT_DIR set to /tmp/drops-plts shows the core PLT in that directory
    Given ed-dialyzer-shared-plt-cache: the environment variable "ELIXIR_DROPS_PLT_DIR" is set to "/tmp/drops-plts"
    When ed-dialyzer-shared-plt-cache: the Dialyzer configuration is read from the Mix project config
    Then ed-dialyzer-shared-plt-cache: the printed plt_core_path value is "/tmp/drops-plts"

  Scenario: Running the Dialyzer step twice from two different checkouts of the repository, both with ELIXIR_DROPS_PLT_DIR set to the same empty directory, builds the PLT only once
    Given ed-dialyzer-shared-plt-cache: two scratch checkouts in different directories and an empty shared PLT directory
    When ed-dialyzer-shared-plt-cache: the Dialyzer configuration of the Mix project is read in each scratch checkout with ELIXIR_DROPS_PLT_DIR set to the shared directory
    Then ed-dialyzer-shared-plt-cache: in each scratch checkout the project PLT file is dialyzer.plt in the shared directory and the core PLT path is the shared directory
    When ed-dialyzer-shared-plt-cache: mix dialyzer is run in the first scratch checkout
    Then ed-dialyzer-shared-plt-cache: the first run built the PLT files in the shared directory
    When ed-dialyzer-shared-plt-cache: mix dialyzer is run in the second scratch checkout
    Then ed-dialyzer-shared-plt-cache: the second run printed no PLT-building output and finished in less time than the first run
