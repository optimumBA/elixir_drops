defmodule ElixirDropsWeb.UserDropLive.IndexTest do
  # Search history is written inside ElixirDrops.TaskSupervisor; tests wait for
  # those tasks to finish so they run serially.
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

  @entry_id_pattern ~r/id="drop-([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12})"/
  @epoch ~N[2026-01-01 00:00:00]

  setup do
    %{author: user_fixture(), other: user_fixture()}
  end

  describe "/profile?q=" do
    test "shows all 20 equal-rank Drops once across batches", %{conn: conn, author: author} do
      drops =
        for _i <- 1..20, do: create_timed_drop(author, "zebra", "plain notes", 0, :completed)

      expected_ids =
        drops
        |> Enum.map(& &1.id)
        |> Enum.sort()

      conn = sign_in_user(conn, author)

      {:ok, view, _html} = live(conn, ~p"/profile?q=zebra")
      assert length(shown_ids(view)) == 15

      listed =
        view
        |> load_more()
        |> shown_ids()

      assert length(listed) == 20
      assert Enum.sort(listed) == expected_ids
    end

    test "resets to the first batch on announced creation and screenshot start", %{
      conn: conn,
      author: author
    } do
      [first | _rest] =
        for index <- 1..30,
            do: create_timed_drop(author, "zebra", "plain notes", index * 60, :completed)

      conn = sign_in_user(conn, author)
      {:ok, view, _html} = live(conn, ~p"/profile?q=zebra")

      loaded =
        view
        |> load_more()
        |> shown_ids()

      assert length(loaded) == 30

      newest = create_timed_drop(author, "zebra zebra zebra", "plain notes", 5000, :completed)
      Drops.broadcast_drop_creation(newest)

      fresh_after_create = first_batch(conn, ~p"/profile?q=zebra")
      assert newest.id in fresh_after_create
      assert shown_ids(view) == fresh_after_create

      reloaded =
        view
        |> load_more()
        |> shown_ids()

      assert length(reloaded) == 30

      Drops.broadcast_drop_screenshot_started(first)
      assert shown_ids(view) == fresh_after_create
    end

    test "resets search place on cleared and changed search", %{conn: conn, author: author} do
      for index <- 1..30 do
        body = if rem(index, 2) == 0, do: "quokka notes", else: "plain notes"
        create_timed_drop(author, "zebra", body, index * 60, :completed)
      end

      conn = sign_in_user(conn, author)
      {:ok, view, _html} = live(conn, ~p"/profile?q=zebra")

      loaded =
        view
        |> load_more()
        |> shown_ids()

      assert length(loaded) == 30

      clear_button = element(view, "#search-overlay button[aria-label='Clear search']")
      render_click(clear_button)
      assert_patch(view, ~p"/profile")
      assert shown_ids(view) == first_batch(conn, ~p"/profile")

      render_patch(view, ~p"/profile?q=zebra")
      assert shown_ids(view) == first_batch(conn, ~p"/profile?q=zebra")

      reloaded =
        view
        |> load_more()
        |> shown_ids()

      assert length(reloaded) == 30

      render_patch(view, ~p"/profile?q=quokka")
      assert shown_ids(view) == first_batch(conn, ~p"/profile?q=quokka")
    end

    test "returns an empty list for a missing match", %{conn: conn, author: author} do
      drop = create_timed_drop(author, "zebra", "plain notes", 0, :completed)
      conn = sign_in_user(conn, author)

      {:ok, view, _html} = live(conn, ~p"/profile?q=zznomatch")
      assert shown_ids(view) == []
      refute has_element?(view, "#drop-#{drop.id}")
    end
  end

  describe "handle_event/3" do
    test "own Drops search stores 0 for no match and counts own Drops of every screenshot status",
         %{
           conn: conn,
           author: author,
           other: other
         } do
      create_timed_drop(author, "zebra", "plain notes", 1, :completed)
      create_timed_drop(author, "quokka", "plain notes", 2, :completed)
      create_timed_drop(author, "quokka", "plain notes", 3, :pending)
      create_timed_drop(other, "quokka", "plain notes", 4, :completed)

      conn = sign_in_user(conn, author)

      for query <- ["zznomatch", "quokka"] do
        {:ok, view, _html} = live(conn, ~p"/profile")
        submit_search(view, "#profile-search-input form", query)
      end

      assert history_counts(author) == [{"quokka", 2}, {"zznomatch", 0}]
    end

    test "navbar search from own Drops page and public profile counts home-page matches", %{
      conn: conn,
      author: author,
      other: other
    } do
      create_timed_drop(author, "quokka", "plain notes", 1, :completed)
      create_timed_drop(other, "quokka", "plain notes", 2, :skipped)
      create_timed_drop(author, "quokka", "plain notes", 3, :pending)
      create_timed_drop(other, "zebra", "plain notes", 4, :completed)

      author_conn = sign_in_user(conn, author)

      for query <- ["zznomatch", "quokka"] do
        {:ok, view, _html} = live(author_conn, ~p"/profile")
        submit_search(view, "#desktop-search-input form", query)
      end

      assert history_counts(author) == [{"quokka", 2}, {"zznomatch", 0}]

      other_conn = sign_in_user(conn, other)

      for query <- ["zznomatch", "quokka"] do
        {:ok, view, _html} = live(other_conn, ~p"/u/#{author.short_id}/drops")
        submit_search(view, "#desktop-search-input form", query)
      end

      assert history_counts(other) == [{"quokka", 2}, {"zznomatch", 0}]
    end

    test "does not record history when a blank search is submitted", %{
      conn: conn,
      author: author
    } do
      create_timed_drop(author, "zebra", "plain notes", 1, :completed)
      conn = sign_in_user(conn, author)

      {:ok, view, _html} = live(conn, ~p"/profile")
      submit_search(view, "#profile-search-input form", "   ")
      refute Repo.exists?(SearchHistory)
    end
  end

  test "empty My drops keeps #drops-empty as the only child and contains the scroll marker", %{
    conn: conn,
    author: author
  } do
    {:ok, _view, html} =
      conn
      |> sign_in_user(author)
      |> live(~p"/profile")

    {:ok, doc} = Floki.parse_document(html)

    assert [{"div", _attrs, children}] = Floki.find(doc, "#user-drops")
    assert [{"div", empty_attrs, _empty_children}] = Enum.filter(children, &is_tuple/1)
    assert {"id", "drops-empty"} in empty_attrs
    assert Floki.find(doc, "div.relative > #infinite-scroll-marker.left-0") != []
  end

  defp create_timed_drop(author, title, body, offset_seconds, status) do
    drop =
      drop_fixture(%Drop{}, author, %{
        title: title,
        body: body,
        screenshot: %{internal_url: nil, meta_url: nil, status: status}
      })

    inserted_at = NaiveDateTime.add(@epoch, offset_seconds)
    query = from(d in Drop, where: d.id == ^drop.id)
    {1, nil} = Repo.update_all(query, set: [inserted_at: inserted_at])
    %{drop | inserted_at: inserted_at}
  end

  defp load_more(view) do
    render_hook(view, "load_more", %{})
    render_async(view)
    view
  end

  defp first_batch(conn, path) do
    {:ok, view, _html} = live(conn, path)
    ids = shown_ids(view)
    assert length(ids) == 15
    ids
  end

  defp shown_ids(view) do
    @entry_id_pattern
    |> Regex.scan(render(view), capture: :all_but_first)
    |> List.flatten()
  end

  defp submit_search(view, selector, query) do
    form = element(view, selector)
    render_submit(form, %{"query" => query})
    await_search_tracking()
  end

  defp history_counts(user) do
    query =
      from(h in SearchHistory,
        where: h.user_id == ^user.id,
        select: {h.query, h.results_count}
      )

    query
    |> Repo.all()
    |> Enum.sort()
  end
end
