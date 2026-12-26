defmodule DeduplicateSearchSuggestions.FocusTest do
  use ElixirDrops.DataCase, async: false

  alias ElixirDrops.Repo
  alias ElixirDrops.Search.PopularSearch
  alias ElixirDropsWeb.SearchHelper

  test "a visitor's focus suggestions are ranked by popularity" do
    %{"popular" => popular, "expected" => expected} =
      Jason.decode!(System.fetch_env!("DEDUP_CASE"))

    Repo.delete_all(PopularSearch)

    for [query, count] <- popular do
      Repo.insert!(%PopularSearch{query: query, search_count: count})
    end

    socket = %Phoenix.LiveView.Socket{assigns: %{__changed__: %{}, current_user: nil}}

    {:noreply, updated} = SearchHelper.handle_focus_search_input(socket, :search_suggestions)

    assert Enum.map(updated.assigns.search_suggestions, &{&1.type, &1.query}) ==
             Enum.map(expected, &{:popular, &1})

    assert updated.assigns.show_suggestions?
  end
end
