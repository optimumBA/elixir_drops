defmodule DeduplicateSearchSuggestions.HistoryTest do
  use ElixirDrops.DataCase, async: false

  alias ElixirDrops.AccountsFixtures
  alias ElixirDrops.Repo
  alias ElixirDrops.Search
  alias ElixirDrops.Search.PopularSearch
  alias ElixirDrops.Search.SearchHistory

  @base ~U[2026-01-01 12:00:00Z]

  test "prefix suggestions list each history query once, as its newest search" do
    %{"prefix" => prefix, "searches" => searches, "popular" => popular, "expected" => expected} =
      Jason.decode!(System.fetch_env!("DEDUP_CASE"))

    user = AccountsFixtures.user_fixture()
    Repo.delete_all(PopularSearch)

    for [query, count] <- popular do
      Repo.insert!(%PopularSearch{query: query, search_count: count})
    end

    # A later search of a query overwrites the earlier id, leaving the newest.
    newest =
      for {query, minute} <- Enum.with_index(searches), into: %{} do
        at = DateTime.add(@base, minute, :minute)

        history =
          Repo.insert!(%SearchHistory{
            user_id: user.id,
            query: query,
            results_count: 0,
            inserted_at: at,
            updated_at: at
          })

        {query, history.id}
      end

    suggestions = Search.get_search_suggestions(user.id, prefix)

    assert Enum.map(suggestions, &[Atom.to_string(&1.type), &1.query]) == expected

    for %{type: :history} = suggestion <- suggestions do
      assert suggestion.id == newest[suggestion.query],
             "history entry #{inspect(suggestion.query)} is not its newest search"
    end
  end
end
