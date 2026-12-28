defmodule ElixirDrops.Repo.Migrations.BackfillDropTags do
  use Ecto.Migration

  import Ecto.Query, only: [from: 2]

  @max_tags 3

  @topics [
    {"liveview",
     [
       "assign_async",
       "assign_new",
       "heex",
       "live_component",
       "live_view",
       "livecomponent",
       "liveview",
       "on_mount",
       "phx-change",
       "send_update",
       "start_async",
       "temporary_assigns"
     ]},
    {"oban", ["oban"]},
    {"credo", ["credo", "kogencredo", "optimumcredo"]},
    {"ecto",
     [
       "changeset",
       "changesets",
       "ecto",
       "foreign_key_constraint",
       "postgres",
       "postgresql",
       "prepare_changes",
       "repo.preload",
       "repo.stream",
       "repo.update"
     ]},
    {"phoenix",
     [
       "gettext",
       "phoenix",
       "phx.gen",
       "phx.tools",
       "plug",
       "swoosh",
       "verified routes"
     ]},
    {"otp",
     [
       "beam",
       "elixir ports",
       "ets",
       "flame",
       "genserver",
       "otp",
       "persistent_term",
       "port.open",
       "supervisor",
       "sys.get_state",
       "task.async",
       "trap_exit",
       "trapping exits"
     ]},
    {"testing",
     [
       "async tests",
       "capture_io",
       "capture_log",
       "captureio",
       "doctest",
       "doctests",
       "ex_unit",
       "exunit",
       "flaky tests",
       "mox",
       "on_exit",
       "playwright",
       "refute_has",
       "req.test",
       "sql.sandbox",
       "wallaby"
     ]},
    {"deployment",
     [
       "appsignal",
       "ci/cd",
       "compile_env",
       "docker",
       "elixir release",
       "elixir releases",
       "fly.io",
       "github actions",
       "mix release",
       "optimum_gen_infra",
       "runtime.exs"
     ]},
    {"tooling",
     [
       "cursor rules",
       "dbg",
       "dialyzer",
       "hex package",
       "hex server",
       "hexdocs",
       "interactive shell",
       "mcp",
       "mix aliases",
       "mix xref",
       "mix.env",
       "tidewave"
     ]},
    {"elixir",
     [
       "access.filter",
       "access.key",
       "bitstrings",
       "decimal",
       "defguard",
       "defmacro",
       "defprotocol",
       "enum.sort",
       "external_resource",
       "file.stream",
       "integer.parse",
       "iodata",
       "memoization",
       "opaque",
       "pattern matching",
       "string.downcase",
       "struct!",
       "sub-binaries",
       "system.cmd",
       "tap/2",
       "to_existing_atom",
       "typespec",
       "with_diagnostics"
     ]}
  ]

  @type text :: String.t() | nil
  @type topic :: {String.t(), [String.t()]}

  @spec up() :: :ok
  def up do
    compiled_topics = compile_topics()

    untagged_drops_query =
      from(d in "drops",
        where: fragment("? = '{}'", d.tags),
        select: {d.id, d.title, d.body}
      )

    untagged_drops_query
    |> repo().all()
    |> Enum.each(&backfill_drop(&1, compiled_topics))
  end

  @spec down() :: :ok
  def down, do: :ok

  @spec topics() :: [topic()]
  def topics, do: @topics

  @spec tags_for(text(), text()) :: [String.t()]
  def tags_for(title, body) do
    tags_for_compiled(title, body, compile_topics())
  end

  defp backfill_drop({id, title, body}, compiled_topics) do
    case tags_for_compiled(title, body, compiled_topics) do
      [] ->
        :ok

      tags ->
        query =
          from(d in "drops",
            where: d.id == ^id and fragment("? = '{}'", d.tags)
          )

        repo().update_all(query, set: [tags: tags])
        :ok
    end
  end

  defp tags_for_compiled(title, body, compiled_topics) do
    title_tags = matching_tags(title || "", compiled_topics)
    body_tags = matching_tags(body || "", compiled_topics)

    (title_tags ++ body_tags)
    |> Enum.uniq()
    |> Enum.take(@max_tags)
  end

  defp matching_tags("", _compiled_topics), do: []

  defp matching_tags(text, compiled_topics) do
    for {tag, patterns} <- compiled_topics,
        Enum.any?(patterns, &Regex.match?(&1, text)),
        do: tag
  end

  defp compile_topics do
    Enum.map(@topics, fn {tag, keywords} ->
      {tag, Enum.map(keywords, &compile_keyword/1)}
    end)
  end

  defp compile_keyword(keyword) do
    Regex.compile!("(?<![a-z0-9])" <> Regex.escape(keyword) <> "(?![a-z0-9])", "i")
  end
end
