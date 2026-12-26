defmodule ElixirDropsWeb.BookmarkLiveTest do
  use ElixirDropsWeb.ConnCase, async: true

  import ElixirDrops.AccountsFixtures
  import ElixirDrops.CommentsFixtures
  import ElixirDrops.DropsFixtures
  import ElixirDrops.NotificationsFixtures
  import ElixirDrops.SearchFixtures
  import ElixirDrops.SearchTrackingHelpers
  import Phoenix.LiveViewTest

  alias ElixirDrops.Bookmarks
  alias ElixirDrops.Drops.Drop
  alias ElixirDrops.Search

  setup %{conn: conn} do
    user = user_fixture(%{github_username: "bookmark_viewer"})
    author = user_fixture(%{github_username: "bookmark_author"})
    drop = drop_fixture(%Drop{}, author, %{title: "Shared control drop"})
    %{author: author, conn: sign_in_user(conn, user), drop: drop, user: user}
  end

  defp click(view, selector) do
    element = element(view, selector)
    render_click(element)
  end

  defp markup(view, selector) do
    element = element(view, selector)
    render(element)
  end

  test "the Drop page control saves and removes and shows the public count", %{
    conn: conn,
    drop: drop
  } do
    {:ok, view, html} = live(conn, ~p"/d/#{drop.short_id}/#{drop.slug}")
    button = "#single-drop-bookmark-#{drop.id}"

    assert html =~ ~s(aria-pressed="false")
    refute has_element?(view, "#drop-bookmark-count")

    click(view, button)
    assert has_element?(view, "#{button}[aria-pressed='true']")
    assert markup(view, "#drop-bookmark-count") =~ "1 bookmark"

    click(view, button)
    assert has_element?(view, "#{button}[aria-pressed='false']")
    refute has_element?(view, "#drop-bookmark-count")
  end

  test "the card menu control toggles the card in place", %{conn: conn, drop: drop} do
    {:ok, view, _html} = live(conn, ~p"/")
    button = "#card-bookmark-#{drop.id}"

    assert has_element?(view, "#drop-card-menu-#{drop.id} #{button}[aria-pressed='false']")
    click(view, button)
    assert has_element?(view, "#{button}[aria-pressed='true']")
    refute render(view) =~ ~r/\d+\s+bookmarks?\b/
  end

  test "a visitor sees an unsaved control that opens the sign-in dialog and saves nothing", %{
    drop: drop
  } do
    {:ok, view, _html} = live(build_conn(), ~p"/")
    button = "#card-bookmark-#{drop.id}"

    assert has_element?(view, "#{button}[aria-pressed='false']")
    assert markup(view, button) =~ "signin-popup-message"
    assert has_element?(view, "#signin-popup-message")

    # Even a forged event from a visitor changes nothing.
    render_hook(view, "toggle_bookmark", %{"drop_id" => drop.id, "saved" => true})
    assert Bookmarks.count_drop_bookmarks(drop.id) == 0
  end

  test "malformed or unknown events change nothing", %{conn: conn, drop: drop} do
    {:ok, view, _html} = live(conn, ~p"/")

    render_hook(view, "toggle_bookmark", %{"drop_id" => "nope", "saved" => true})
    render_hook(view, "toggle_bookmark", %{"drop_id" => Ecto.UUID.generate(), "saved" => true})
    render_hook(view, "toggle_bookmark", %{"drop_id" => drop.id})

    assert Bookmarks.count_drop_bookmarks(drop.id) == 0
  end

  test "the Bookmarks page is for signed-in accounts and lists only their own", %{
    conn: conn,
    drop: drop,
    user: user
  } do
    assert {:error, {:redirect, _redirect}} = live(build_conn(), ~p"/bookmarks")

    {:ok, view, html} = live(conn, ~p"/bookmarks")
    assert html =~ "No bookmarks yet"
    refute has_element?(view, ".drop-card")

    :ok = Bookmarks.save_bookmark(user.id, drop.id)
    {:ok, saved_view, saved_html} = live(conn, ~p"/bookmarks")
    refute saved_html =~ "No bookmarks yet"
    assert has_element?(saved_view, "#drop-#{drop.id} .drop-card")

    click(saved_view, "#card-bookmark-#{drop.id}")
    refute has_element?(saved_view, ".drop-card")
    assert render(saved_view) =~ "No bookmarks yet"
    refute Bookmarks.bookmarked?(user.id, drop.id)

    {:ok, other_view, other_html} =
      live(sign_in_user(build_conn(), user_fixture()), ~p"/bookmarks")

    assert other_html =~ "No bookmarks yet"
    refute has_element?(other_view, ".drop-card")
  end

  test "the account menu and My drops header link Bookmarks after My drops", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/profile")

    assert has_element?(view, "#slide-menu a#view-bookmarks-link[href='/bookmarks']", "Bookmarks")
    assert has_element?(view, "#secondary-nav-links a[href='/bookmarks']", "Bookmarks")
  end

  defp bookmark_card_count(html) do
    html
    |> Floki.parse_document!()
    |> Floki.find("#bookmarked-drops .drop-card")
    |> length()
  end

  test "the Bookmarks list loads further batches and stops at the end", %{
    conn: conn,
    author: author,
    user: user
  } do
    drops = for i <- 1..11, do: drop_fixture(%Drop{}, author, %{title: "Saved #{i}"})
    for drop <- drops, do: :ok = Bookmarks.save_bookmark(user.id, drop.id)

    {:ok, view, html} = live(conn, ~p"/bookmarks")
    assert bookmark_card_count(html) == 10
    refute html =~ ~s(data-end-of-timeline="true")

    more = render_hook(view, "load_more", %{})
    assert bookmark_card_count(more) == 11
    assert more =~ ~s(data-end-of-timeline="true")

    # Once exhausted another load_more and the completion ack change nothing.
    assert bookmark_card_count(render_hook(view, "load_more", %{})) == 11
    assert render_hook(view, "load_more_complete", %{}) =~ "bookmarked-drops"
  end

  test "navbar search from Bookmarks navigates to the home search", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/bookmarks")
    render_hook(view, "navbar_search_submit", %{"query" => "phoenix"})
    assert_redirected(view, "/?q=phoenix")

    {:ok, empty_view, _html} = live(conn, ~p"/bookmarks")
    render_hook(empty_view, "navbar_search_submit", %{"query" => "   "})
    assert_redirected(empty_view, "/")
  end

  test "the mobile suggestions on Bookmarks show, hide, delete and clear in place", %{
    conn: conn,
    user: user
  } do
    search_history_fixture(%{user_id: user.id, query: "zzsaved history"})
    popular_search_fixture(%{query: "zzsaved popular"})

    {:ok, view, _html} = live(conn, ~p"/bookmarks")
    input = element(view, "#mobile-search-input input[name='query']")
    options = "#mobile-search-dropdown [role='option']"

    render_focus(input)
    assert has_element?(view, options, "zzsaved history")

    render_blur(input)
    refute has_element?(view, options)

    render_change(input, %{"query" => "zz"})
    assert has_element?(view, options, "zzsaved popular")

    click(view, "#mobile-search-dropdown button[aria-label$='zzsaved history']")
    refute has_element?(view, options, "zzsaved history")

    render_hook(view, "load_navbar_suggestions", %{"query" => "zz"})
    click(view, "#mobile-search-input button[aria-label='Clear search']")
    assert has_element?(view, "#mobile-search-input input[value='']")
    refute has_element?(view, options)
    refute_redirected(view)
  end

  test "a mobile submit from Bookmarks opens the home search and records it once", %{
    conn: conn,
    author: author,
    user: user
  } do
    drop_fixture(%Drop{}, author, %{title: "zzsavedfeed listed"})

    {:ok, view, _html} = live(conn, ~p"/bookmarks")
    form = element(view, "#search-overlay form")
    render_submit(form, %{"query" => "  zzsavedfeed "})
    assert_redirect(view, ~p"/?q=zzsavedfeed")
    await_search_tracking()

    # The plain list keeps repeated queries, so a second record would show
    user_id = user.id

    assert [%{query: "zzsavedfeed", results_count: 1, user_id: ^user_id}] =
             Search.list_search_histories()
  end

  test "the Bookmarks page loads more notifications and receives new ones", %{
    conn: conn,
    author: author,
    user: user
  } do
    {:ok, view, _html} = live(conn, ~p"/bookmarks")

    # With no notifications the first load_more ends the timeline.
    render_hook(view, "load_more_notifications", %{})
    render_hook(view, "load_more_notifications", %{})

    drop = drop_fixture(%Drop{}, author, %{title: "Notified"})
    comment = comment_fixture(drop, author)
    notification = notification_fixture(author, user, comment)
    send(view.pid, {:new_notification, notification})

    count =
      view
      |> element("#notifications-count")
      |> render()

    assert count =~ "1"

    send(view.pid, {:unexpected_message, "test"})
    assert render(view) =~ "bookmarked-drops"
  end
end
