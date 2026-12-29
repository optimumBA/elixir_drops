defmodule ElixirDropsWeb.SiteHeaderLiveTest do
  use ElixirDropsWeb.ConnCase, async: true

  import ElixirDrops.AccountsFixtures
  import ElixirDrops.CommentsFixtures
  import ElixirDrops.DropsFixtures
  import ElixirDrops.NotificationsFixtures
  import ElixirDrops.SearchFixtures
  import ElixirDrops.SearchTrackingHelpers
  import Phoenix.LiveViewTest

  alias ElixirDrops.Notifications

  @header_pages ["/archive", "/sponsors", "/tags/elixir", "/unsubscribe/x"]
  @suggestion "phoenix header suggestion"

  setup do
    author = user_fixture()

    drop =
      drop_fixture(%ElixirDrops.Drops.Drop{}, author, %{
        tags: ["elixir"],
        title: "Supervised processes",
        screenshot: %{status: :completed}
      })

    popular_search_fixture(%{query: @suggestion, search_count: 10})

    %{author: author, drop: drop}
  end

  defp header(conn, path) do
    page = get(conn, path)
    assert page.resp_body =~ "data-phx-session"

    {:ok, view, _html} =
      live_isolated(conn, ElixirDropsWeb.SiteHeaderLive, session: %{"current_url" => path})

    view
  end

  defp document(conn, path) do
    page = get(conn, path)

    Floki.parse_document!(page.resp_body)
  end

  defp text(document, selector) do
    found = Floki.find(document, selector)

    Floki.text(found)
  end

  describe "/archive header for a visitor" do
    test "gets search suggestions and lands on the home search results", %{conn: conn} do
      for path <- @header_pages do
        view = header(conn, path)

        assert render_hook(view, "load_navbar_suggestions", %{"query" => "phoe"}) =~ @suggestion

        form = element(view, "#desktop-search-input form")
        render_submit(form, %{"query" => " phoenix "})

        assert_redirect(view, "/?q=phoenix")
        await_search_tracking()
      end
    end

    test "searches from the mobile overlay", %{conn: conn} do
      view = header(conn, "/archive")
      input = element(view, "#search-overlay input[name=query]")

      assert render_change(input, %{"query" => "phoe"}) =~ "mobile-search-dropdown"

      form = element(view, "#search-overlay form")
      render_submit(form, %{"query" => "streams"})

      assert_redirect(view, "/?q=streams")
      await_search_tracking()
    end

    test "signs in with a return to the current page", %{conn: conn} do
      for {path, return_to} <- [
            {"/tags/elixir", "%2Ftags%2Felixir"},
            {"/archive", "%2Farchive"},
            {"/no-such-page", "%2Fno-such-page"}
          ] do
        page = document(conn, path)
        link = ~s(header a[href="/auth/github?return_to=#{return_to}"])

        assert Floki.find(page, link) != []
        assert Floki.find(page, "#create-drop-button") != []
        assert Floki.find(page, "#signin-popup-message") != []
      end
    end

    test "returns home after signing in from a page that was posted to", %{conn: conn} do
      response = post(conn, "/unsubscribe/x")
      body = html_response(response, 404)
      page = Floki.parse_document!(body)

      assert Floki.find(page, ~s(header a[href="/auth/github?return_to=%2F"])) != []
    end

    test "has the live header on every kind of not found page", %{conn: conn} do
      conn_on_miss = get(conn, "/no-such-page")

      assert get_session(conn_on_miss, "_csrf_token")

      {404, _headers, topic} = assert_error_sent(404, fn -> get(conn, "/tags/unknown") end)
      {404, _headers, profile} = assert_error_sent(404, fn -> get(conn, "/u/zzzzzzzz") end)

      for body <- [html_response(conn_on_miss, 404), topic, profile] do
        page = Floki.parse_document!(body)

        assert Floki.find(page, "[data-phx-session] nav.nav-primary") != []
        assert Floki.attribute(page, ~s(meta[name="robots"]), "content") == ["noindex"]
        assert Floki.find(page, ~s(header a[href="/"][aria-label="ElixirDrops home"])) != []
      end
    end

    test "renders not found pages reloaded after a failed connected mount", %{conn: conn} do
      conn = put_req_cookie(conn, "__phoenix_reload_status__", "expired")
      response = get(conn, "/no-such-page")
      miss = html_response(response, 404)

      {404, _headers, topic} = assert_error_sent(404, fn -> get(conn, "/tags/unknown") end)

      for body <- [miss, topic] do
        page = Floki.parse_document!(body)

        assert Floki.find(page, "[data-phx-session] nav.nav-primary") != []
      end
    end
  end

  describe "/archive header for a signed-in user" do
    setup %{conn: conn, author: author, drop: drop} do
      reader = user_fixture()
      comment = comment_fixture(drop, reader)
      notification_fixture(reader, author, comment, %{type: :comment_on_post})

      %{conn: sign_in_user(conn, author)}
    end

    test "has the account menu and notifications, also on a not found page", %{
      conn: conn,
      author: author
    } do
      for path <- ["/archive", "/no-such-page"] do
        page = document(conn, path)

        assert Floki.find(page, ~s(#slide-menu a[href="/u/#{author.short_id}"])) != []
        assert text(page, "#notifications-count-large") == "1"
        assert text(page, "#notifications-container") =~ "Supervised processes"
      end
    end

    test "marks notifications as read", %{conn: conn, author: author} do
      view = header(conn, "/archive")
      button = element(view, "#mark-notifications-as-read")
      render_click(button)

      refute has_element?(view, "#notifications-count-large")
      assert Notifications.count_user_notifications(author.id) == 0
    end
  end
end
