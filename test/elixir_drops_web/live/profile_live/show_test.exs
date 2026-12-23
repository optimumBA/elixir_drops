defmodule ElixirDropsWeb.ProfileLive.ShowTest do
  @moduledoc """
  The public profile feeds through the real LiveView: the Comments activity
  batches, states, tab-switch retention and restoration, and the Drops tab
  batches, search and restoration plus the shared navbar and notification
  events.
  """
  # The retry test renames the comments table to force a failed batch; the DDL
  # runs inside the test's sandbox transaction, so the suite stays serial.
  use ElixirDropsWeb.ConnCase, async: false

  import Ecto.Query
  import ElixirDrops.AccountsFixtures
  import ElixirDrops.CommentsFixtures
  import ElixirDrops.DropsFixtures
  import ElixirDrops.NotificationsFixtures
  import ElixirDrops.SearchFixtures
  import ElixirDrops.SearchTrackingHelpers
  import Phoenix.LiveViewTest

  alias ElixirDrops.Comments.Comment
  alias ElixirDrops.Drops.Drop
  alias ElixirDrops.Repo
  alias ElixirDrops.Search

  defp activity(author, rival, count) do
    drop = drop_fixture(%Drop{}, rival, %{title: "Activity Drop"})
    start = base()

    for i <- 1..count do
      {parent, body} =
        if rem(i, 3) == 0 do
          parent = comment_fixture(drop, rival, nil, %{body: "PAR-#{i} parent"})
          {parent, "RPL-#{i} reply"}
        else
          {nil, "CMT-#{i} comment"}
        end

      comment = comment_fixture(drop, author, parent, %{body: body})
      ts = NaiveDateTime.add(start, -div(i - 1, 4) * 60)
      query = from(c in Comment, where: c.id == ^comment.id)
      Repo.update_all(query, set: [inserted_at: ts])
      %{comment | inserted_at: ts}
    end
  end

  defp base do
    now = NaiveDateTime.utc_now()
    NaiveDateTime.truncate(now, :second)
  end

  defp tokens(html) do
    text =
      html
      |> container()
      |> Floki.text(sep: " ")

    ~r/\b(?:CMT|RPL)-\d+\b/
    |> Regex.scan(text)
    |> List.flatten()
  end

  defp container(html) do
    html
    |> Floki.parse_document!()
    |> Floki.find("#profile-comments")
  end

  defp entry_ids(html) do
    html
    |> Floki.parse_document!()
    |> Floki.find("#profile-comments [data-feed-entry]")
    |> Enum.map(&Floki.attribute(&1, "id"))
    |> List.flatten()
  end

  defp feed_state(html) do
    node =
      html
      |> Floki.parse_document!()
      |> Floki.find("#profile-comments [data-feed-state]")
      |> List.first()

    node
    |> Floki.attribute("data-feed-state")
    |> List.first()
  end

  defp body_tokens(entries) do
    Enum.map(entries, fn entry ->
      entry.body
      |> String.split()
      |> List.first()
    end)
  end

  defp load_more(view) do
    render_hook(view, "load_more", %{})
    render_async(view, 10_000)
  end

  setup do
    author = user_fixture(%{name: "Feed Author"})
    rival = user_fixture(%{name: "Feed Rival"})
    %{author: author, rival: rival, path: ~p"/u/#{author.short_id}/comments"}
  end

  setup %{author: author} do
    %{drops_path: ~p"/u/#{author.short_id}/drops", index_path: ~p"/u/#{author.short_id}"}
  end

  test "guests and signed-in visitors see the same newest-first first batch", %{
    conn: conn,
    author: author,
    rival: rival,
    path: path
  } do
    activity(author, rival, 15)
    {:ok, guest_view, _html} = live(conn, path)
    guest_html = render_async(guest_view, 10_000)
    guest = tokens(guest_html)
    assert length(guest) == 10

    {:ok, member_view, _html} = live(sign_in_user(conn, rival), path)
    html = render_async(member_view, 10_000)
    assert tokens(html) == guest
    assert feed_state(html) == "idle"
    refute html =~ "not available yet"
    assert html =~ "15 Comments"
  end

  test "a contributor without comments gets the empty state", %{conn: conn, path: path} do
    {:ok, view, _html} = live(conn, path)
    html = render_async(view, 10_000)
    assert feed_state(html) == "empty"
    assert html =~ "No comments to show yet."
    assert tokens(html) == []
  end

  test "continuation batches append ten at a time until exhausted", %{
    conn: conn,
    author: author,
    rival: rival,
    path: path
  } do
    entries = activity(author, rival, 25)
    {:ok, view, _html} = live(conn, path)
    first_html = render_async(view, 10_000)
    first = tokens(first_html)
    assert length(first) == 10

    second_html = load_more(view)
    second = tokens(second_html)
    assert length(second) == 20
    assert Enum.take(second, 10) == first

    third_html = load_more(view)
    third = tokens(third_html)
    assert length(third) == 25
    assert Enum.take(third, 20) == second
    assert feed_state(third_html) == "exhausted"
    expected = body_tokens(entries)
    assert Enum.sort(third) == Enum.sort(expected)
  end

  test "a failed batch keeps loaded entries, offers retry and re-requests the same batch", %{
    conn: conn,
    author: author,
    rival: rival,
    path: path
  } do
    activity(author, rival, 25)
    {:ok, view, _html} = live(conn, path)
    first_html = render_async(view, 10_000)
    first = tokens(first_html)

    Repo.query!("ALTER TABLE comments RENAME TO comments_failed_by_test")
    failed = load_more(view)
    Repo.query!("ALTER TABLE comments_failed_by_test RENAME TO comments")

    assert feed_state(failed) == "retry"
    assert tokens(failed) == first
    assert has_element?(view, "#profile-comments-retry button")

    view
    |> element("#profile-comments-retry button")
    |> render_click()

    done_html = render_async(view, 10_000)
    done = tokens(done_html)
    assert length(done) == 20
    assert Enum.take(done, 10) == first
  end

  test "switching to Drops and back keeps the loaded comments entries", %{
    conn: conn,
    author: author,
    rival: rival,
    path: path
  } do
    activity(author, rival, 25)
    drop_fixture(%Drop{}, author, %{title: "Author Drop"})
    {:ok, view, _html} = live(conn, path)
    loaded_html = load_more(view)
    loaded = tokens(loaded_html)
    assert length(loaded) == 20

    forth =
      view
      |> element("#profile-drops-tab")
      |> render_click()

    assert forth =~ "Author Drop"

    again =
      view
      |> element("#profile-comments-tab")
      |> render_click()

    assert tokens(again) == loaded
  end

  test "restore_profile_feed restores saved stream dom ids in their saved order", %{
    conn: conn,
    author: author,
    rival: rival,
    path: path
  } do
    activity(author, rival, 25)
    {:ok, view, _html} = live(conn, path)
    loaded_html = load_more(view)
    loaded = tokens(loaded_html)
    saved_ids = entry_ids(loaded_html)
    assert length(saved_ids) == 20

    # A fresh visit renders only the first batch; the hook asks for what it had.
    {:ok, fresh, _html} = live(conn, path)
    fresh_html = render_async(fresh, 10_000)
    fresh_tokens = tokens(fresh_html)
    assert length(fresh_tokens) == 10

    restored =
      render_hook(fresh, "restore_profile_feed", %{
        "tab" => "comments",
        "ids" => Enum.reverse(saved_ids),
        "anchor" => List.first(saved_ids)
      })

    assert tokens(restored) == Enum.reverse(loaded)
    assert entry_ids(restored) == Enum.reverse(saved_ids)
  end

  defp drops_count(html) do
    html
    |> Floki.parse_document!()
    |> Floki.find("#profile-drops .drop-card")
    |> length()
  end

  defp drops_ids(html) do
    html
    |> Floki.parse_document!()
    |> Floki.find("#profile-drops .masonry-item")
    |> Enum.map(&Floki.attribute(&1, "id"))
    |> List.flatten()
  end

  defp drops_state(html) do
    html
    |> Floki.parse_document!()
    |> Floki.find("#profile-drops-feed [data-feed-state]")
    |> List.first()
    |> Floki.attribute("data-feed-state")
    |> List.first()
  end

  test "the index tab opens on Drops only when the author has Drops", %{
    conn: conn,
    author: author,
    index_path: index_path
  } do
    {:ok, empty_view, _html} = live(conn, index_path)
    assert has_element?(empty_view, "#profile-comments-tab[aria-current='page']")
    refute has_element?(empty_view, "#profile-drops-tab[aria-current='page']")

    drop_fixture(%Drop{}, author, %{title: "Only Drop"})

    {:ok, view, _html} = live(conn, index_path)
    assert has_element?(view, "#profile-drops-tab[aria-current='page']")
    refute has_element?(view, "#profile-comments-tab[aria-current='page']")
  end

  test "an unknown short id or a former UUID profile URL raises", %{conn: conn, author: author} do
    assert_raise Ecto.NoResultsError, fn -> live(conn, ~p"/u/ZZZZZZZZ") end
    assert_raise Ecto.NoResultsError, fn -> live(conn, ~p"/u/#{author.id}") end
    assert_raise Ecto.NoResultsError, fn -> live(conn, ~p"/u/#{author.id}/drops") end
  end

  test "the Drops feed appends batches and reports loading then exhausted", %{
    conn: conn,
    author: author,
    drops_path: drops_path
  } do
    create_multiple_drops(author, 16)
    {:ok, view, html} = live(conn, drops_path)

    assert drops_count(html) == 15
    assert drops_state(html) == "idle"
    assert html =~ "Drop title 16"
    refute html =~ ~r/Drop title 1\b/

    loading = render_hook(view, "load_more", %{})
    assert loading =~ "Loading 15 more..."
    assert drops_state(loading) == "loading"

    done = render_async(view, 10_000)
    assert drops_count(done) == 16
    assert done =~ ~r/Drop title 1\b/
    assert drops_state(done) == "exhausted"

    # Once exhausted another load_more changes nothing.
    again = render_hook(view, "load_more", %{})
    assert drops_count(again) == 16
  end

  test "search filters the author's Drops and paginates by relevance", %{
    conn: conn,
    author: author,
    drops_path: drops_path
  } do
    # Distinct relevance tiers so the rank cursor has a lower batch to fetch:
    # ten high-rank, five mid-rank and one low-rank Drop all match "elixir".
    for _i <- 1..10, do: drop_fixture(%Drop{}, author, %{title: "High elixir elixir elixir"})
    for _i <- 1..5, do: drop_fixture(%Drop{}, author, %{title: "Mid elixir elixir"})
    drop_fixture(%Drop{}, author, %{title: "Low elixir"})

    {:ok, view, html} = live(conn, "#{drops_path}?q=elixir")

    assert drops_count(html) == 15
    refute html =~ "Low elixir"

    done = load_more(view)
    assert drops_count(done) == 16
    assert done =~ "Low elixir"

    # Re-submitting the same query keeps the loaded feed untouched.
    view
    |> form("#profile-drops-search", %{"query" => "elixir"})
    |> render_submit()

    assert_patch(view, "#{drops_path}?q=elixir")
    assert drops_count(render(view)) == 16

    # An empty query returns to the unfiltered feed.
    view
    |> form("#profile-drops-search", %{"query" => "   "})
    |> render_submit()

    assert_patch(view, drops_path)
    assert drops_count(render(view)) == 15
  end

  test "restore_profile_feed restores saved Drops in their saved order", %{
    conn: conn,
    author: author,
    drops_path: drops_path
  } do
    create_multiple_drops(author, 16)
    {:ok, view, _html} = live(conn, drops_path)
    loaded = load_more(view)
    saved_ids = drops_ids(loaded)
    assert length(saved_ids) == 16

    {:ok, fresh, _html} = live(conn, drops_path)
    assert drops_count(render(fresh)) == 15

    restored =
      render_hook(fresh, "restore_profile_feed", %{
        "tab" => "drops",
        "ids" => Enum.reverse(saved_ids),
        "anchor" => List.first(saved_ids)
      })

    assert drops_ids(restored) == Enum.reverse(saved_ids)

    # A restore aimed at the other tab is ignored on the Drops tab.
    ignored =
      render_hook(fresh, "restore_profile_feed", %{
        "tab" => "comments",
        "ids" => saved_ids,
        "anchor" => List.first(saved_ids)
      })

    assert drops_ids(ignored) == Enum.reverse(saved_ids)
  end

  test "navbar and mobile search navigate to the home search", %{
    conn: conn,
    drops_path: drops_path
  } do
    {:ok, view, _html} = live(conn, drops_path)
    render_hook(view, "navbar_search_submit", %{"query" => "phoenix"})
    assert_redirected(view, "/?q=phoenix")

    {:ok, empty_view, _html} = live(conn, drops_path)
    render_hook(empty_view, "navbar_search_submit", %{"query" => "   "})
    assert_redirected(empty_view, "/")

    {:ok, mobile_view, _html} = live(conn, drops_path)
    render_hook(mobile_view, "search_submit", %{"query" => "ecto"})
    assert_redirected(mobile_view, "/?q=ecto")

    {:ok, mobile_empty, _html} = live(conn, drops_path)
    render_hook(mobile_empty, "search_submit", %{"query" => ""})
    assert_redirected(mobile_empty, "/")
  end

  test "the mobile suggestions show, hide, delete and clear without changing the Drops search",
       %{conn: conn, author: author, drops_path: drops_path} do
    create_multiple_drops(author, 3)
    search_history_fixture(%{user_id: author.id, query: "zzprofile history"})
    popular_search_fixture(%{query: "zzprofile popular"})

    signed_in = sign_in_user(conn, author)
    {:ok, view, _html} = live(signed_in, "#{drops_path}?q=drop")
    input = element(view, "#mobile-search-input input[name='query']")
    options = "#mobile-search-dropdown [role='option']"

    render_focus(input)
    assert has_element?(view, options, "zzprofile history")

    render_blur(input)
    refute has_element?(view, options)

    render_change(input, %{"query" => "zz"})
    assert has_element?(view, options, "zzprofile popular")

    view
    |> element("#mobile-search-dropdown button[aria-label$='zzprofile history']")
    |> render_click()

    refute has_element?(view, options, "zzprofile history")

    render_hook(view, "load_navbar_suggestions", %{"query" => "zz"})

    view
    |> element("#mobile-search-input button[aria-label='Clear search']")
    |> render_click()

    assert has_element?(view, "#mobile-search-input input[value='']")
    refute has_element?(view, options)
    assert has_element?(view, "#profile-drops-search-query[value='drop']")
    refute_redirected(view)
  end

  test "a mobile submit opens the home search and records it once", %{
    conn: conn,
    author: author,
    drops_path: drops_path
  } do
    drop_fixture(%Drop{}, author, %{title: "zzprofilefeed listed"})

    signed_in = sign_in_user(conn, author)
    {:ok, view, _html} = live(signed_in, drops_path)
    form = element(view, "#search-overlay form")
    render_submit(form, %{"query" => "  zzprofilefeed "})
    assert_redirect(view, ~p"/?q=zzprofilefeed")
    await_search_tracking()

    # The plain list keeps repeated queries, so a second record would show
    author_id = author.id

    assert [%{query: "zzprofilefeed", results_count: 1, user_id: ^author_id}] =
             Search.list_search_histories()
  end

  test "unknown events and messages leave the page unchanged", %{
    conn: conn,
    author: author,
    drops_path: drops_path
  } do
    create_multiple_drops(author, 3)
    {:ok, view, _html} = live(conn, drops_path)

    assert length(drops_ids(render_hook(view, "not_a_real_event", %{}))) == 3
    send(view.pid, {:unexpected_message, "test"})
    assert length(drops_ids(render(view))) == 3
  end

  test "notifications load more and new notifications arrive", %{
    conn: conn,
    author: author,
    drops_path: drops_path
  } do
    viewer = user_fixture(%{name: "Notification Viewer"})
    drop = drop_fixture(%Drop{}, author, %{title: "Notified Drop"})
    comment = comment_fixture(drop, viewer)
    notification_fixture(viewer, author, comment)

    conn = sign_in_user(conn, author)
    {:ok, view, _html} = live(conn, drops_path)

    # The author already has one notification; loading older ones ends.
    render_hook(view, "load_more_notifications", %{})
    render_hook(view, "load_more_notifications", %{})

    extra = notification_fixture(viewer, author, comment)
    send(view.pid, {:new_notification, extra})

    count =
      view
      |> element("#notifications-count")
      |> render()

    assert count =~ "2"
  end

  test "a long parent comment is excerpted in the reply activity", %{
    conn: conn,
    author: author,
    rival: rival,
    path: path
  } do
    drop = drop_fixture(%Drop{}, rival, %{title: "Excerpt Drop"})
    long_body = String.duplicate("x", 130)
    parent = comment_fixture(drop, rival, nil, %{body: long_body})
    comment_fixture(drop, author, parent, %{body: "a reply"})

    {:ok, view, _html} = live(conn, path)
    html = render_async(view, 10_000)

    assert html =~ String.duplicate("x", 120) <> "…"
    refute html =~ long_body
  end

  test "the Drops feed and its search show only the contributor's own Drops", %{
    conn: conn,
    author: author,
    rival: rival,
    drops_path: drops_path
  } do
    drop_fixture(%Drop{}, author, %{title: "Author elixir one"})
    drop_fixture(%Drop{}, author, %{title: "Author elixir two"})
    drop_fixture(%Drop{}, author, %{title: "Author phoenix"})
    drop_fixture(%Drop{}, rival, %{title: "Rival elixir"})

    {:ok, _view, html} = live(conn, drops_path)
    assert drops_count(html) == 3
    assert html =~ "Author elixir one"
    assert html =~ "Author phoenix"
    refute html =~ "Rival elixir"

    {:ok, search_view, search_html} = live(conn, "#{drops_path}?q=elixir")
    assert drops_count(search_html) == 2
    assert search_html =~ "Author elixir one"
    assert search_html =~ "Author elixir two"
    refute search_html =~ "Author phoenix"
    refute search_html =~ "Rival elixir"
    assert has_element?(search_view, "#profile-drops")
  end

  test "the Drops feed traverses batches to exhaustion with tied timestamps across authors", %{
    conn: conn,
    author: author,
    rival: rival,
    drops_path: drops_path
  } do
    author_drops = create_multiple_drops(author, 30)
    another_rival = user_fixture(%{name: "Another Feed Rival"})

    # Rival Drops sharing the author's timestamps: ties across authors must not
    # leak into the contributor's feed at any batch boundary.
    author_drops
    |> Enum.slice(13, 5)
    |> Enum.with_index(1)
    |> Enum.each(fn {author_drop, i} ->
      other_author = if rem(i, 2) == 0, do: another_rival, else: rival
      rival_drop = drop_fixture(%Drop{}, other_author, %{title: "Rival Drop #{i}"})

      query = from(d in Drop, where: d.id == ^rival_drop.id)
      Repo.update_all(query, set: [inserted_at: author_drop.inserted_at])
    end)

    {:ok, view, html} = live(conn, drops_path)
    newest_first = Enum.reverse(author_drops)

    expected_ids =
      newest_first
      |> Enum.take(15)
      |> Enum.map(&"drop-#{&1.id}")

    assert drops_ids(html) == expected_ids
    refute html =~ "Rival Drop"

    second = load_more(view)
    assert drops_count(second) == 30
    refute second =~ "Rival Drop"

    # A third request past the last Drop returns an empty batch and ends the feed.
    third = load_more(view)
    assert drops_count(third) == 30
    assert drops_state(third) == "exhausted"
    refute third =~ "Rival Drop"

    ids = drops_ids(third)
    assert length(ids) == 30
    assert length(Enum.uniq(ids)) == 30

    author_ids =
      author_drops
      |> Enum.map(&"drop-#{&1.id}")
      |> Enum.sort()

    assert Enum.sort(ids) == author_ids
  end

  test "a failed Drops batch keeps loaded entries, offers retry and re-requests the batch", %{
    conn: conn,
    author: author,
    drops_path: drops_path
  } do
    create_multiple_drops(author, 20)
    {:ok, view, html} = live(conn, drops_path)
    first = drops_ids(html)
    assert length(first) == 15

    # A retry while no batch has failed changes nothing.
    assert drops_ids(render_hook(view, "retry_load_more", %{})) == first

    Repo.query!("ALTER TABLE drops RENAME TO drops_failed_by_test")
    failed = load_more(view)
    Repo.query!("ALTER TABLE drops_failed_by_test RENAME TO drops")

    assert drops_state(failed) == "retry"
    assert drops_ids(failed) == first
    assert has_element?(view, "#profile-drops-retry button")

    view
    |> element("#profile-drops-retry button")
    |> render_click()

    done = render_async(view, 10_000)
    assert drops_count(done) == 20
    assert drops_state(done) == "exhausted"
  end
end
