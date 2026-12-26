defmodule ElixirDrops.RelatedDropsTest do
  use ElixirDrops.DataCase, async: true

  import ElixirDrops.AccountsFixtures

  alias ElixirDrops.Accounts.User
  alias ElixirDrops.Drops
  alias ElixirDrops.Drops.Drop
  alias ElixirDrops.Repo

  @base ~N[2026-06-01 12:00:00]

  setup do
    %{
      author: user_fixture(%{github_username: "source_writer"}),
      peer: user_fixture(%{github_username: "related_writer"})
    }
  end

  describe "list_related_drops/2" do
    test "does not include self, unpublished entries, or perform writes", %{
      author: author,
      peer: peer
    } do
      source = seed_drop(author, "GenServer state", ["otp"], :completed, 1)
      completed = seed_drop(peer, "OTP completed tip", ["otp"], :completed, 2)
      skipped = seed_drop(peer, "OTP skipped tip", ["otp"], :skipped, 3)
      _pending = seed_drop(peer, "OTP pending tip", ["otp"], :pending, 4)
      _failed = seed_drop(peer, "OTP failed tip", ["otp"], :failed, 5)

      {results, queries} = record_queries(fn -> Drops.list_related_drops(source, 3) end)

      ids = Enum.map(results, & &1.id)
      assert Enum.sort(ids) == Enum.sort([completed.id, skipped.id])
      refute source.id in ids

      for item <- results do
        assert %User{github_username: "related_writer"} = item.user
      end

      assert write_queries(queries) == []
    end

    test "ranks by shared tag count, lexical relevance, recency and id with limit", %{
      author: author,
      peer: peer
    } do
      source =
        seed_drop(author, "GenServer timeout", ["elixir", "otp"], :completed, 10,
          body: "Handling GenServer timeout in OTP."
        )

      two_tag = seed_drop(peer, "Two tag match", ["elixir", "otp"], :completed, 1)
      one_tag = seed_drop(peer, "One tag match", ["elixir"], :completed, 2)

      lexical_only =
        seed_drop(peer, "GenServer timeout in Elixir OTP", [], :completed, 3,
          body: "Handling GenServer timeout with Elixir and OTP."
        )

      _unrelated =
        seed_drop(peer, "CSS grid layout", ["css"], :completed, 20,
          body: "Styling columns in browsers."
        )

      assert source
             |> Drops.list_related_drops(3)
             |> Enum.map(& &1.id) == [two_tag.id, one_tag.id, lexical_only.id]

      lex_source =
        seed_drop(author, "Phoenix channels", [], :completed, 30, body: "Realtime messaging.")

      high_rank =
        seed_drop(peer, "Phoenix channels guide", [], :completed, 31,
          body: "Using Phoenix channels for realtime updates."
        )

      older_low =
        seed_drop(peer, "Realtime notes", [], :completed, 32, body: "Using Phoenix channels.")

      tie_one =
        seed_drop(peer, "Realtime notes", [], :completed, 33, body: "Using Phoenix channels.")

      tie_two =
        seed_drop(peer, "Realtime notes", [], :completed, 33, body: "Using Phoenix channels.")

      expected_ties = Enum.sort_by([tie_one, tie_two], & &1.id, :desc)
      expected_ids = Enum.map([high_rank | expected_ties] ++ [older_low], & &1.id)

      assert lex_source
             |> Drops.list_related_drops(4)
             |> Enum.map(& &1.id) == expected_ids

      assert lex_source
             |> Drops.list_related_drops(2)
             |> Enum.map(& &1.id) == Enum.take(expected_ids, 2)

      assert lex_source
             |> Drops.list_related_drops()
             |> Enum.map(& &1.id) == Enum.take(expected_ids, 3)

      assert Drops.list_related_drops(lex_source, 0) == []
    end

    test "does not pad empty or partial matches with unrelated filler", %{
      author: author,
      peer: peer
    } do
      source =
        seed_drop(author, "Zigler NIFs", ["zigler"], :completed, 1,
          body: "Compiling Zig functions inside Elixir."
        )

      _unrelated_one =
        seed_drop(peer, "CSS grid layout", ["css"], :completed, 10,
          body: "Styling columns in browsers."
        )

      _unrelated_two =
        seed_drop(peer, "PostgreSQL vacuum tuning", ["postgres"], :completed, 11,
          body: "Autovacuum thresholds for busy tables."
        )

      assert Drops.list_related_drops(source, 3) == []

      only_match = seed_drop(peer, "Zigler memory safety", ["zigler"], :completed, 2)

      assert source
             |> Drops.list_related_drops(3)
             |> Enum.map(& &1.id) == [only_match.id]

      second_match = seed_drop(peer, "Zigler dirty schedulers", ["zigler"], :completed, 3)

      assert source
             |> Drops.list_related_drops(3)
             |> Enum.map(& &1.id) == [second_match.id, only_match.id]
    end

    test "keeps query count constant as corpus grows", %{author: author, peer: peer} do
      source = seed_drop(author, "Scale benchmark source", ["scale-topic"], :completed, 1)
      seed_batch(peer, 1..5)

      {small_results, small_queries} =
        record_queries(fn -> Drops.list_related_drops(source, 3) end)

      seed_batch(peer, 6..40)

      {large_results, large_queries} =
        record_queries(fn -> Drops.list_related_drops(source, 3) end)

      assert length(small_results) == 3
      assert length(large_results) == 3
      assert small_queries != []
      assert length(large_queries) <= length(small_queries)
    end
  end

  defp seed_batch(user, range) do
    for n <- range do
      seed_drop(user, "Scale match #{n}", ["scale-topic"], :completed, n + 10)
      seed_drop(user, "Scale unrelated #{n}", ["other-topic-#{n}"], :completed, n + 100)
    end
  end

  defp seed_drop(user, title, tags, status, minutes, opts \\ []) do
    body = Keyword.get(opts, :body, "Plain words.")

    {:ok, drop} =
      Drops.create_drop(%Drop{}, user, %{
        title: title,
        body: body,
        tags: tags,
        screenshot: %{status: status}
      })

    drop
    |> Ecto.Changeset.change(inserted_at: NaiveDateTime.add(@base, minutes * 60))
    |> Repo.update!()
  end

  defp record_queries(fun) do
    owner_pid = self()
    id = "related-drops-queries-#{System.unique_integer([:positive])}"
    agent = start_supervised!(Supervisor.child_spec({Agent, fn -> [] end}, id: id))

    :telemetry.attach(
      id,
      [:elixir_drops, :repo, :query],
      fn _event, _measurements, metadata, {pid, target} ->
        if self() == target do
          Agent.update(pid, fn acc -> [metadata.query | acc] end)
        end
      end,
      {agent, owner_pid}
    )

    try do
      result = fun.()
      queries = Agent.get(agent, &Enum.reverse/1)
      {result, queries}
    after
      :telemetry.detach(id)
    end
  end

  defp write_queries(queries) do
    Enum.filter(queries, fn query ->
      is_binary(query) and Regex.match?(~r/^\s*(INSERT|UPDATE|DELETE)\b/i, query)
    end)
  end
end
