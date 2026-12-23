defmodule SearchResultsPageCompletelyTest do
  # Recording a search runs in a task of the application's supervisor; the tests
  # wait for it, so they do not run beside each other.
  use ElixirDropsWeb.ConnCase, async: false

  import Ecto.Query
  import ElixirDrops.AccountsFixtures
  import ElixirDrops.DropsFixtures
  import ElixirDrops.SearchTrackingHelpers
  import Phoenix.LiveViewTest

  alias ElixirDrops.Drops
  alias ElixirDrops.Drops.Drop
  alias ElixirDrops.Repo
  alias ElixirDrops.Search.SearchHistory

  @entry ~r/id="drop-([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12})"/
  @start ~N[2026-01-01 00:00:00]

  setup do
    %{author: user_fixture(), other: user_fixture()}
  end

  # A stored Drop created `second` seconds after a fixed start.
  defp stored(author, title, body, second, status \\ :completed) do
    drop =
      drop_fixture(%Drop{}, author, %{
        title: title,
        body: body,
        screenshot: %{internal_url: nil, meta_url: nil, status: status}
      })

    inserted_at = NaiveDateTime.add(@start, second)
    query = from(d in Drop, where: d.id == ^drop.id)
    {1, nil} = Repo.update_all(query, set: [inserted_at: inserted_at])

    %{drop | inserted_at: inserted_at}
  end

  # 40 Drops matching "zebra" in three ranks, returned in the order a search has
  # to show them: rank, then newest first, then id descending. Each rank has
  # Drops created in the same second, also across the ends of the first two
  # batches, and the lowest rank holds the newest Drops. Every second Drop also
  # matches "quokka".
  defp ranked_drops(author) do
    groups = [
      {"zebra zebra zebra", "plain notes", 14, 0},
      {"zebra", "plain notes", 13, 1000},
      {"plain", "zebra notes", 13, 2000}
    ]

    Enum.flat_map(groups, fn {title, body, count, base} ->
      drops =
        for index <- 0..(count - 1) do
          extra = if rem(index, 2) == 0, do: " quokka", else: " plain"
          stored(author, title, body <> extra, base + div(index, 4) * 60)
        end

      Enum.sort_by(drops, &{NaiveDateTime.diff(&1.inserted_at, @start), &1.id}, :desc)
    end)
  end

  # 40 Drops matching "zebra" of one rank, each created at its own time, newest
  # first. Every second one also matches "quokka".
  defp timed_drops(author) do
    drops =
      for index <- 1..40 do
        body = if rem(index, 2) == 0, do: "quokka notes", else: "plain notes"
        stored(author, "zebra", body, index * 60)
      end

    Enum.reverse(drops)
  end

  defp open(conn, path) do
    {:ok, view, _html} = live(conn, path)
    view
  end

  defp shown(view) do
    @entry
    |> Regex.scan(render(view), capture: :all_but_first)
    |> List.flatten()
  end

  defp first_batch(conn, path) do
    batch = conn |> open(path) |> shown()
    assert length(batch) == 15
    batch
  end

  defp load_more(view) do
    render_hook(view, "load_more", %{})
    render_async(view)
    view
  end

  defp ids(drops), do: Enum.map(drops, & &1.id)

  defp submit(view, selector, query) do
    form = element(view, selector)
    render_submit(form, %{"query" => query})
    await_search_tracking()
  end

  defp history(user) do
    query =
      from(h in SearchHistory,
        where: h.user_id == ^user.id,
        select: {h.query, h.results_count}
      )

    query |> Repo.all() |> Enum.sort()
  end

  defp all_twenty_once(conn, author, path) do
    drops = for _index <- 1..20, do: stored(author, "zebra", "plain notes", 0)

    view = open(conn, path)
    assert length(shown(view)) == 15

    listed = view |> load_more() |> shown()
    assert length(listed) == 20
    assert Enum.sort(listed) == Enum.sort(ids(drops))
  end

  test "home page: 20 Drops of equal rank all show once after one further batch", context do
    all_twenty_once(context.conn, context.author, ~p"/?q=zebra")
  end

  test "own Drops page: 20 Drops of equal rank all show once after one further batch",
       context do
    conn = sign_in_user(context.conn, context.author)
    all_twenty_once(conn, context.author, ~p"/profile?q=zebra")
  end

  test "public profile: 20 Drops of equal rank all show once after one further batch",
       context do
    path = ~p"/u/#{context.author.short_id}/drops?q=zebra"
    all_twenty_once(context.conn, context.author, path)
  end

  test "40 Drops of three ranks show once each, by rank, newest first and id descending",
       context do
    expected = context.author |> ranked_drops() |> ids()

    view = open(context.conn, ~p"/?q=zebra")
    assert shown(view) == Enum.take(expected, 15)
    assert view |> load_more() |> shown() == Enum.take(expected, 30)
    assert view |> load_more() |> shown() == expected
  end

  test "home page: New Drops shows the first batch of a fresh search", context do
    ranked_drops(context.author)

    view = open(context.conn, ~p"/?q=zebra")
    assert view |> load_more() |> shown() |> length() == 30

    new = stored(context.author, "zebra zebra zebra", "plain notes", 5000)
    Drops.broadcast_drop_screenshot_completion(new, 100, :completed, %{action: "new"})

    indicator = element(view, "#new-drops-indicator")
    render_click(indicator)

    fresh = first_batch(context.conn, ~p"/?q=zebra")
    assert new.id in fresh
    assert shown(view) == fresh
  end

  test "own Drops page: an announced new Drop shows the first batch of a fresh search",
       context do
    ranked_drops(context.author)
    conn = sign_in_user(context.conn, context.author)

    view = open(conn, ~p"/profile?q=zebra")
    assert view |> load_more() |> shown() |> length() == 30

    new = stored(context.author, "zebra zebra zebra", "plain notes", 5000)
    fresh = first_batch(conn, ~p"/profile?q=zebra")
    assert new.id in fresh

    # Announced again, now that the Drop has its final creation time.
    Drops.broadcast_drop_creation(new)
    assert shown(view) == fresh
  end

  test "own Drops page: an announced screenshot start shows the first batch of a fresh search",
       context do
    [drop | _others] = ranked_drops(context.author)
    conn = sign_in_user(context.conn, context.author)

    view = open(conn, ~p"/profile?q=zebra")
    assert view |> load_more() |> shown() |> length() == 30

    Drops.broadcast_drop_screenshot_started(drop)

    assert shown(view) == first_batch(conn, ~p"/profile?q=zebra")
  end

  defp searched_and_cleared(context) do
    drops = timed_drops(context.author)
    conn = sign_in_user(context.conn, context.author)

    view = open(conn, ~p"/profile?q=zebra")
    assert view |> load_more() |> shown() |> length() == 30

    clear = element(view, "#search-overlay button[aria-label='Clear search']")
    render_click(clear)
    assert_patch(view, ~p"/profile")

    %{conn: conn, drops: drops, view: view}
  end

  test "own Drops page: a cleared search lists what a fresh page lists", context do
    %{conn: conn, drops: drops, view: view} = searched_and_cleared(context)

    fresh = first_batch(conn, ~p"/profile")
    assert fresh == drops |> ids() |> Enum.take(15)
    assert shown(view) == fresh
  end

  test "own Drops page: after a clear the first search and another one start at their first batch",
       context do
    %{conn: conn, view: view} = searched_and_cleared(context)

    for query <- ["zebra", "quokka"] do
      path = ~p"/profile?q=#{query}"
      render_patch(view, path)
      assert shown(view) == first_batch(conn, path), query
    end
  end

  test "own Drops page: a changed search starts at its first batch", context do
    timed_drops(context.author)
    conn = sign_in_user(context.conn, context.author)

    view = open(conn, ~p"/profile?q=zebra")
    assert view |> load_more() |> shown() |> length() == 30

    render_patch(view, ~p"/profile?q=quokka")
    assert shown(view) == first_batch(conn, ~p"/profile?q=quokka")
  end

  test "own Drops page: a search within it stores 0, and 3 of one's own Drops", context do
    for index <- 1..4, do: stored(context.author, "zebra", "plain notes", index)
    stored(context.author, "quokka", "plain notes", 10)
    stored(context.author, "quokka", "plain notes", 11)
    stored(context.author, "quokka", "plain notes", 12, :pending)
    for index <- 1..2, do: stored(context.other, "quokka", "plain notes", 20 + index)

    conn = sign_in_user(context.conn, context.author)

    for query <- ["zznomatch", "quokka"] do
      view = open(conn, ~p"/profile")
      submit(view, "#profile-search-input form", query)
    end

    assert history(context.author) == [{"quokka", 3}, {"zznomatch", 0}]
  end

  # Three Drops the home page lists for "quokka", one of them the searcher's, and
  # a fourth which still waits for its screenshot.
  defp quokka_drops(searcher, other) do
    for index <- 1..4, do: stored(searcher, "zebra", "plain notes", index)
    stored(searcher, "quokka", "plain notes", 10)
    stored(other, "quokka", "plain notes", 11)
    stored(other, "quokka", "plain notes", 12, :skipped)
    stored(searcher, "quokka", "plain notes", 13, :pending)
  end

  defp navbar_searches(conn, searcher, path) do
    for query <- ["zznomatch", "quokka"] do
      view = conn |> sign_in_user(searcher) |> open(path)
      submit(view, "#desktop-search-input form", query)
    end

    assert history(searcher) == [{"quokka", 3}, {"zznomatch", 0}]
  end

  test "navbar search from the own Drops page stores 0, and the home page's 3", context do
    quokka_drops(context.author, context.other)
    navbar_searches(context.conn, context.author, ~p"/profile")
  end

  test "navbar search from a public profile stores 0, and the home page's 3", context do
    quokka_drops(context.author, context.other)
    path = ~p"/u/#{context.author.short_id}/drops"
    navbar_searches(context.conn, context.other, path)
  end

  # The three "quokka" Drops also rank above every other "zebra" Drop, so a count
  # which starts at the place reached in the "zebra" results would miss them.
  test "home page: a search after a second batch stores all it finds", context do
    for index <- 1..40, do: stored(context.author, "zebra", "plain notes", index)

    for index <- 1..3 do
      stored(context.author, "quokka zebra zebra zebra", "plain notes", 100 + index)
    end

    for {searcher, form} <- [
          {context.author, "#desktop-search-input form"},
          {context.other, "#search-overlay form"}
        ] do
      conn = sign_in_user(context.conn, searcher)

      for query <- ["quokka", "zebra"] do
        view = open(conn, ~p"/?q=zebra")
        assert view |> load_more() |> shown() |> length() == 30
        submit(view, form, query)
      end

      assert history(searcher) == [{"quokka", 3}, {"zebra", 43}]
    end
  end
end
