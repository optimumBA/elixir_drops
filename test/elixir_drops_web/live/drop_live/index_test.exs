defmodule ElixirDropsWeb.DropLive.IndexTest do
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
    %{author: user_fixture()}
  end

  describe "/?q=" do
    test "shows all 20 equal-rank Drops once across batches on home page and public profile", %{
      conn: conn,
      author: author
    } do
      drops = for _i <- 1..20, do: create_timed_drop(author, "zebra", "plain notes", 0)

      expected_ids =
        drops
        |> Enum.map(& &1.id)
        |> Enum.sort()

      for path <- [~p"/?q=zebra", ~p"/u/#{author.short_id}/drops?q=zebra"] do
        {:ok, view, _html} = live(conn, path)
        assert length(shown_ids(view)) == 15

        listed =
          view
          |> load_more()
          |> shown_ids()

        assert length(listed) == 20
        assert Enum.sort(listed) == expected_ids
      end
    end

    test "resets to the first batch of a fresh search when New Drops is clicked", %{
      conn: conn,
      author: author
    } do
      for index <- 1..30, do: create_timed_drop(author, "zebra", "plain notes", index * 60)

      {:ok, view, _html} = live(conn, ~p"/?q=zebra")

      loaded =
        view
        |> load_more()
        |> shown_ids()

      assert length(loaded) == 30

      newest = create_timed_drop(author, "zebra zebra zebra", "plain notes", 5000)
      Drops.broadcast_drop_screenshot_completion(newest, 100, :completed, %{action: "new"})

      indicator = element(view, "#new-drops-indicator")
      render_click(indicator)

      fresh = first_batch(conn, ~p"/?q=zebra")
      assert newest.id in fresh
      assert shown_ids(view) == fresh
    end

    test "returns an empty list for a missing match", %{conn: conn, author: author} do
      drop = create_timed_drop(author, "zebra", "plain notes", 0)

      {:ok, view, _html} = live(conn, ~p"/?q=zznomatch")
      assert shown_ids(view) == []
      refute has_element?(view, "#drop-#{drop.id}")
    end
  end

  describe "handle_event/3" do
    test "records the full match count when searching after loading a second batch", %{
      conn: conn,
      author: author
    } do
      for index <- 1..20, do: create_timed_drop(author, "zebra", "plain notes", index)

      for index <- 1..2,
          do: create_timed_drop(author, "quokka zebra zebra", "plain notes", 100 + index)

      conn = sign_in_user(conn, author)
      {:ok, view, _html} = live(conn, ~p"/?q=zebra")
      load_more(view)

      submit_search(view, "#desktop-search-input form", "quokka")
      assert history_counts(author) == [{"quokka", 2}]
    end

    test "does not record history when a blank search is submitted", %{
      conn: conn,
      author: author
    } do
      create_timed_drop(author, "zebra", "plain notes", 1)

      conn = sign_in_user(conn, author)
      {:ok, view, _html} = live(conn, ~p"/")

      submit_search(view, "#desktop-search-input form", "   ")
      refute Repo.exists?(SearchHistory)
    end
  end

  describe "/" do
    test "includes the Plausible outbound-links script in the rendered homepage head", %{
      conn: conn
    } do
      conn = get(conn, ~p"/")
      html = html_response(conn, 200)
      document = Floki.parse_document!(html)

      assert [{_tag, attrs, _children}] =
               Floki.find(
                 document,
                 ~s(head script[src="https://plausible.io/js/script.outbound-links.js"])
               )

      attr_map = Map.new(attrs)
      assert Map.has_key?(attr_map, "defer")
      assert attr_map["data-domain"] == ElixirDropsWeb.Endpoint.host()
      assert Floki.find(document, ~s(head script[src="https://plausible.io/js/script.js"])) == []
    end
  end

  defp create_timed_drop(author, title, body, offset_seconds) do
    drop =
      drop_fixture(%Drop{}, author, %{
        title: title,
        body: body,
        screenshot: %{internal_url: nil, meta_url: nil, status: :completed}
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
