defmodule ElixirDrops.MixProject do
  use Mix.Project

  @type options :: keyword()

  @spec project() :: options()
  def project do
    [
      app: :elixir_drops,
      version: "0.1.0",
      elixir: "~> 1.15",
      elixirc_paths: elixirc_paths(Mix.env()),
      start_permanent: Mix.env() == :prod,
      aliases: aliases(),
      deps: phoenix_deps() ++ optimum_deps() ++ app_deps(),
      compilers: [:phoenix_live_view] ++ Mix.compilers(),
      listeners: [Phoenix.CodeReloader],

      # CI
      dialyzer: [
        plt_add_apps: [:ex_unit, :mix, :phoenix_test_playwright],
        plt_file: {:no_warn, Path.join(plt_dir(), "dialyzer.plt")},
        plt_core_path: plt_dir()
      ],
      preferred_cli_env: [
        ci: :test,
        coveralls: :test,
        "coveralls.detail": :test,
        "coveralls.html": :test,
        "coveralls.json": :test,
        credo: :test,
        dialyzer: :test,
        sobelow: :test,
        "test.features": :test
      ],
      test_coverage: [tool: ExCoveralls],

      # Docs
      name: "ElixirDrops",
      source_url: "https://github.com/optimumBA/elixir_drops",
      docs: [
        extras: ["README.md"],
        main: "readme",
        source_ref: "main"
      ],

      # Release
      releases: [
        elixir_drops: [
          include_executables_for: [:unix]
        ]
      ]
    ]
  end

  # Configuration for the OTP application.
  #
  # Type `mix help compile.app` for more information.
  @spec application() :: options()
  def application do
    [
      mod: {ElixirDrops.Application, []},
      extra_applications: [:logger, :runtime_tools]
    ]
  end

  # Shared outside the checkout so every checkout and worktree reuses one PLT.
  defp plt_dir do
    case System.get_env("ELIXIR_DROPS_PLT_DIR") do
      nil -> Path.join([cache_home(), "elixir_drops", "plts"])
      dir -> dir
    end
  end

  defp cache_home do
    case System.get_env("XDG_CACHE_HOME") do
      nil -> Path.join(System.user_home!(), ".cache")
      dir -> dir
    end
  end

  # Specifies which paths to compile per environment.
  defp elixirc_paths(:test), do: ["lib", "test/support"]
  defp elixirc_paths(_env), do: ["lib"]

  # Specifies your project dependencies.
  #
  # Type `mix help deps` for examples and options.
  defp app_deps do
    [
      {:autumn, "~> 0.2"},
      {:flame, "~> 0.5.1"},
      # Hackney 1.x has no patched release (fixes start at 4.0.1/4.9.0). Wallaby's
      # fork still declares httpoison ~> 2.0 and web_driver_client ~> 0.2.0, which
      # pull hackney ~> 1.x, so move that whole chain to its hackney 4 releases.
      {:hackney, "~> 4.9", override: true},
      {:httpoison, "~> 3.0", override: true},
      {:igniter, "~> 0.6"},
      {:mdex, "~> 0.1"},
      {:mox, "~> 1.1", only: :test},
      {:oban, "~> 2.18"},
      {:phoenix_test_playwright, "~> 0.7", only: :test, runtime: false},
      {:timex, "~> 3.7"},
      {:ueberauth_github, "~> 0.8.3"},
      {:wallaby, github: "almirsarajcic/wallaby", branch: "releases"},
      {:web_driver_client, "~> 0.3.0", override: true}
    ]
  end

  defp optimum_deps do
    [
      {:appsignal,
       github: "almirsarajcic/appsignal-elixir",
       branch: "scope-working-directory-path",
       override: true},
      {:appsignal_phoenix, "~> 2.3"},
      {:credo, "~> 1.7", only: :test, runtime: false},
      {:dialyxir, "~> 1.4", only: :test, runtime: false},
      {:doctest_formatter, "~> 0.4", only: [:dev, :test], runtime: false},
      {:ex_doc, "~> 0.34", only: :dev, runtime: false},
      {:ex_machina, "~> 2.7", only: :test},
      {:excoveralls, "~> 0.18", only: :test},
      {:faker, "~> 0.18", only: :test},
      {:github_workflows_generator, "~> 0.1", only: :dev, runtime: false},
      {:kogen_credo, "~> 0.1.0", only: :test, runtime: false},
      {:mix_audit, "~> 2.1", only: :test, runtime: false},
      {:optimum_credo, "~> 0.5.0", only: :test, runtime: false},
      {:sobelow, "~> 0.13", only: :test, runtime: false},
      {:tidewave, "~> 0.1", only: :dev}
    ]
  end

  defp phoenix_deps do
    [
      {:phoenix, "~> 1.8.0"},
      {:phoenix_ecto, "~> 4.5"},
      {:ecto_sql, "~> 3.13"},
      {:decimal, "~> 3.0", override: true},
      {:finch, "~> 0.21.0", override: true},
      {:postgrex, "~> 0.22"},
      {:phoenix_html, "~> 4.4.0"},
      {:phoenix_live_reload, "~> 1.2", only: :dev},
      # Fork: resume feature (avoids the LiveView double mount). The resume-built
      # branch carries the compiled priv/static assets so no asset build of the
      # dep is needed. Revert to hex once the upstream adoption mechanism
      # (phoenix_live_view#3551) ships.
      {:phoenix_live_view,
       github: "almirsarajcic/phoenix_live_view", branch: "resume-built", override: true},
      {:plug, "~> 1.20.3", override: true},
      {:floki, "~> 0.36.0", only: :test, override: true},
      {:lazy_html, ">= 0.1.0", only: :test},
      {:phoenix_live_dashboard, "~> 0.8.3"},
      {:esbuild, "~> 0.10", runtime: Mix.env() == :dev},
      {:tailwind, "~> 0.3", runtime: Mix.env() == :dev},
      {:heroicons,
       github: "tailwindlabs/heroicons",
       tag: "v2.2.0",
       sparse: "optimized",
       app: false,
       compile: false,
       depth: 1},
      {:swoosh, "~> 1.16"},
      {:req, "~> 0.5"},
      {:telemetry_metrics, "~> 1.0"},
      {:telemetry_poller, "~> 1.0"},
      {:gettext, "~> 0.20"},
      {:jason, "~> 1.2"},
      {:dns_cluster, "~> 0.2.0"},
      {:bandit, "~> 1.14.1"}
    ]
  end

  # Aliases are shortcuts or tasks specific to the current project.
  # For example, to install project dependencies and perform other setup tasks, run:
  #
  #     $ mix setup
  #
  # See the documentation for `Mix` for more info on aliases.
  defp aliases do
    [
      setup: [
        "deps.get",
        "ecto.setup",
        "assets.setup",
        "cmd --cd assets npx playwright install chromium",
        "assets.build"
      ],
      "ecto.setup": ["ecto.create", "ecto.load_dump", "ecto.migrate", "run priv/repo/seeds.exs"],
      "ecto.reset": ["ecto.drop", "ecto.setup"],
      test: ["ecto.create --quiet", "ecto.migrate --quiet", "assets.build", "test"],
      "assets.setup": [
        "tailwind.install --if-missing",
        "esbuild.install --if-missing",
        "cmd npm ci --prefix assets --include=dev --ignore-scripts"
      ],
      "assets.build": ["tailwind elixir_drops", "esbuild elixir_drops"],
      "assets.deploy": [
        "tailwind elixir_drops --minify",
        "esbuild elixir_drops --minify",
        "phx.digest"
      ],
      ci: [
        "deps.unlock --check-unused",
        # FIXME: update dependencies after PhoenixLiveView PR gets merged
        # https://github.com/phoenixframework/phoenix_live_view/pull/4318
        # "deps.audit",
        "format --check-formatted",
        "cmd make prettier-check",
        "cmd mix hex.audit",
        "sobelow --config .sobelow-conf --compact --quiet",
        "credo --strict --format oneline",
        "dialyzer --quiet-with-result",
        "test --cover --warnings-as-errors"
      ],
      "test.features": [
        "assets.deploy",
        "cmd FEATURE_TESTS=true mix test --only feature --color"
      ],
      prettier: ["cmd node assets/node_modules/prettier/bin/prettier.cjs --write ."]
    ]
  end
end
