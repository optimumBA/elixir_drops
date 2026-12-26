defmodule DeduplicateSearchSuggestions.BrowserTest do
  use ElixirDropsWeb.FeatureCase, async: false

  alias ElixirDrops.Repo
  alias ElixirDrops.Search.PopularSearch
  alias PhoenixTest.Playwright.Frame

  @moduletag :feature
  @moduletag timeout: 100_000

  @input "#desktop-search-query"

  test "a visitor sees the most popular searches on focusing the homepage search", %{conn: conn} do
    %{"popular" => popular, "expected" => expected} =
      Jason.decode!(System.fetch_env!("DEDUP_CASE"))

    Repo.delete_all(PopularSearch)

    for [query, count] <- popular do
      Repo.insert!(%PopularSearch{query: query, search_count: count})
    end

    conn
    |> visit("/")
    |> await(
      "connected homepage with a search box",
      "!!document.querySelector('[data-phx-main].phx-connected') && " <>
        "document.querySelector('#{@input}').checkVisibility()"
    )
    |> await(
      "focus on the search box",
      "(document.querySelector('#{@input}').focus(), " <>
        "document.activeElement === document.querySelector('#{@input}'))"
    )
    |> await(
      "suggestions #{inspect(expected)}",
      """
      (() => {
        const options = document.querySelectorAll('#desktop-search-input [role="option"]');
        const seen = Array.from(options).filter((o) => o.checkVisibility()).map((o) => o.innerText.trim());
        return JSON.stringify(seen) === JSON.stringify(#{Jason.encode!(expected)});
      })()
      """
    )
  end

  defp await(session, label, expression) do
    unwrap(session, fn %{frame_id: frame_id} ->
      found? = Enum.any?(1..50, fn _attempt -> holds?(frame_id, expression) end)
      assert found?, "#{label}: never true, page shows: #{inspect(shown(frame_id))}"
    end)
  end

  defp shown(frame_id) do
    Frame.evaluate(
      frame_id,
      "Array.from(document.querySelectorAll('#desktop-search-input [role=\"option\"]')).map((o) => o.innerText.trim())"
    )
  end

  defp holds?(frame_id, expression) do
    if Frame.evaluate(frame_id, "!!(#{expression})") == true do
      true
    else
      Process.sleep(100)
      false
    end
  rescue
    _error ->
      Process.sleep(100)
      false
  end
end
