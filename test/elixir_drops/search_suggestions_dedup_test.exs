defmodule ElixirDrops.SearchSuggestionsDedupTest do
  use ElixirDrops.DataCase, async: true

  import ElixirDrops.AccountsFixtures
  import ElixirDrops.SearchFixtures

  alias ElixirDrops.Repo
  alias ElixirDrops.Search
  alias ElixirDrops.Search.SearchHistory
  alias ElixirDropsWeb.SearchHelper

  describe "get_search_suggestions/2 with a prefix" do
    test "lists each history query once, as its newest search, before the limit" do
      user = user_fixture()

      insert_history(user, "dedup channels", ~U[2026-01-01 12:00:00Z])
      insert_history(user, "dedup liveview", ~U[2026-01-01 12:01:00Z])
      insert_history(user, "dedup liveview", ~U[2026-01-01 12:02:00Z])
      newest_channels = insert_history(user, "dedup channels", ~U[2026-01-01 12:03:00Z])
      insert_history(user, "dedup liveview", ~U[2026-01-01 12:04:00Z])
      newest_liveview = insert_history(user, "dedup liveview", ~U[2026-01-01 12:05:00Z])

      history =
        user.id
        |> Search.get_search_suggestions("dedup")
        |> Enum.filter(&(&1.type == :history))

      assert history == [
               %{type: :history, query: "dedup liveview", id: newest_liveview.id},
               %{type: :history, query: "dedup channels", id: newest_channels.id}
             ]
    end
  end

  describe "handle_focus_search_input/2 for a visitor" do
    test "shows the five most popular searches by search count descending" do
      # Inserted least popular first, so an unordered read cannot pass.
      for {query, count} <- [
            {"ranked first inserted", 1_000_001},
            {"ranked second inserted", 1_000_002},
            {"ranked third inserted", 1_000_003},
            {"ranked fourth inserted", 1_000_004},
            {"ranked fifth inserted", 1_000_005},
            {"ranked sixth inserted", 1_000_006},
            {"ranked seventh inserted", 1_000_007}
          ] do
        popular_search_fixture(%{query: query, search_count: count})
      end

      socket = %Phoenix.LiveView.Socket{assigns: %{__changed__: %{}, current_user: nil}}

      {:noreply, updated} = SearchHelper.handle_focus_search_input(socket, :search_suggestions)

      assert Enum.map(updated.assigns.search_suggestions, & &1.query) == [
               "ranked seventh inserted",
               "ranked sixth inserted",
               "ranked fifth inserted",
               "ranked fourth inserted",
               "ranked third inserted"
             ]

      assert updated.assigns.show_suggestions?
    end
  end

  defp insert_history(user, query, inserted_at) do
    Repo.insert!(%SearchHistory{
      user_id: user.id,
      query: query,
      results_count: 0,
      inserted_at: inserted_at,
      updated_at: inserted_at
    })
  end
end
