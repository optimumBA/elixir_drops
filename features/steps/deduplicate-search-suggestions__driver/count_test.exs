defmodule DeduplicateSearchSuggestions.CountTest do
  # Counts SQL queries via global telemetry.
  use ElixirDrops.DataCase, async: false

  alias ElixirDrops.AccountsFixtures
  alias ElixirDrops.Repo
  alias ElixirDrops.Search
  alias ElixirDrops.Search.PopularSearch
  alias ElixirDrops.Search.SearchHistory

  @base ~U[2026-01-01 12:00:00Z]

  test "repeated searches neither crowd out a match nor add queries" do
    %{"counts" => counts, "repeated" => repeated, "single" => single, "prefix" => prefix} =
      Jason.decode!(System.fetch_env!("DEDUP_CASE"))

    Repo.delete_all(PopularSearch)

    [smaller, larger] =
      for count <- counts do
        user = AccountsFixtures.user_fixture()

        rows =
          for {query, minute} <- Enum.with_index([single | List.duplicate(repeated, count)]) do
            at = DateTime.add(@base, minute, :minute)

            %{
              user_id: user.id,
              query: query,
              results_count: 0,
              inserted_at: at,
              updated_at: at
            }
          end

        Repo.insert_all(SearchHistory, rows)

        {suggestions, queries} =
          record_queries(fn -> Search.get_search_suggestions(user.id, prefix) end)

        assert Enum.map(suggestions, &{&1.type, &1.query}) ==
                 [{:history, repeated}, {:history, single}],
               "wrong suggestions after #{count} repeats"

        length(queries)
      end

    assert larger <= smaller,
           "search queries grew with the history: #{smaller}, then #{larger}"
  end

  @doc false
  def handle_query(_event, _measurements, %{query: sql}, {test, ref}) do
    if self() == test and sql =~ ~r/search_histories|popular_searches/ do
      send(test, {ref, sql})
    end
  end

  defp record_queries(fun) do
    ref = make_ref()

    :ok =
      :telemetry.attach(
        ref,
        [:elixir_drops, :repo, :query],
        &__MODULE__.handle_query/4,
        {self(), ref}
      )

    result = fun.()
    :telemetry.detach(ref)
    {result, drain(ref, [])}
  end

  defp drain(ref, queries) do
    receive do
      {^ref, sql} -> drain(ref, [sql | queries])
    after
      0 -> Enum.reverse(queries)
    end
  end
end
