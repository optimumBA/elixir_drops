defmodule ShortenPublicProfileUrls.AttributionsTest do
  use ElixirDropsWeb.ConnCase, async: true

  import ElixirDrops.AccountsFixtures
  import ElixirDrops.CommentsFixtures
  import ElixirDrops.DropsFixtures
  import Phoenix.LiveViewTest

  alias ElixirDrops.Drops.Drop

  @short_id_regex ~r/\A[ABCDEFGHJKLMNPQRTUVWXYZabcdefghijkmnopqrstuvwxyz12346789]{8}\z/

  defp assert_valid_short_id!(user, label) do
    short_id = Map.get(user, :short_id)

    assert is_binary(short_id) and Regex.match?(@short_id_regex, short_id),
           "#{label}: expected Drop-format short_id, got #{inspect(short_id)}"

    short_id
  end

  defp profile_hrefs(html_node) do
    html_node
    |> Floki.find("a[href^='/u/']")
    |> Enum.map(&List.first(Floki.attribute(&1, "href")))
  end

  test "comment and reply attribution and signed-in account menu open each contributor short URL",
       %{conn: conn} do
    author = user_fixture(%{name: "Drop Author", github_username: "drop_author"})
    commenter = user_fixture(%{name: "Comment Author", github_username: "comment_author"})
    replier = user_fixture(%{name: "Reply Author", github_username: "reply_author"})
    viewer = user_fixture(%{name: "Signed In Viewer", github_username: "signed_in_viewer"})

    author_sid = assert_valid_short_id!(author, "author")
    commenter_sid = assert_valid_short_id!(commenter, "commenter")
    replier_sid = assert_valid_short_id!(replier, "replier")
    viewer_sid = assert_valid_short_id!(viewer, "viewer")

    drop = drop_fixture(%Drop{}, author, %{title: "Attribution Short URL Drop"})
    parent = comment_fixture(drop, commenter, nil, %{body: "Top-level comment body"})
    reply = comment_fixture(drop, replier, parent, %{body: "Nested reply body"})

    {:ok, _view, html} = live(conn, "/d/#{drop.short_id}/#{drop.slug}")
    doc = Floki.parse_document!(html)

    # Comment attribution links point to commenter's short URL, never UUID or another contributor.
    comment_node = Floki.find(doc, "#comment-#{parent.id}")
    comment_header_links =
      comment_node
      |> Floki.find("> div > a[href^='/u/'], > div > .comment-header a[href^='/u/']")
      |> Enum.map(&List.first(Floki.attribute(&1, "href")))

    assert comment_header_links != [], "expected comment attribution links"
    assert Enum.all?(comment_header_links, &(&1 == "/u/#{commenter_sid}")),
           "comment attribution links must all be /u/#{commenter_sid}, got #{inspect(comment_header_links)}"

    # Reply attribution links point to replier's short URL.
    reply_node = Floki.find(doc, "#comment-#{reply.id}")
    reply_links = profile_hrefs(reply_node)

    assert reply_links != [], "expected reply attribution links"
    assert Enum.all?(reply_links, &(&1 == "/u/#{replier_sid}")),
           "reply attribution links must all be /u/#{replier_sid}, got #{inspect(reply_links)}"

    # No UUID profile URL anywhere on the Drop page.
    for u <- [author, commenter, replier] do
      refute html =~ "/u/#{u.id}", "UUID profile URL leaked on Drop page for #{u.github_username}"
    end

    # Opening commenter and replier profiles by their short URLs shows their content, and
    # reply parent attribution on replier's Comments tab links to commenter's short URL.
    {:ok, replier_view, _} = live(conn, "/u/#{replier_sid}/comments")
    replier_html = render_async(replier_view, 10_000)
    assert replier_html =~ "Nested reply body"
    assert replier_html =~ "href=\"/u/#{commenter_sid}\""
    refute replier_html =~ "/u/#{commenter.id}"

    # Signed-in account menu links to the signed-in user's own short profile URL and opens it.
    signed_conn = sign_in_user(conn, viewer)
    {:ok, _home_view, home_html} = live(signed_conn, "/")
    menu_links =
      home_html
      |> Floki.parse_document!()
      |> Floki.find("#view-public-profile-link")
      |> Enum.map(&List.first(Floki.attribute(&1, "href")))

    assert menu_links == ["/u/#{viewer_sid}"],
           "expected #view-public-profile-link href /u/#{viewer_sid}, got #{inspect(menu_links)}"

    refute home_html =~ "/u/#{viewer.id}", "UUID profile URL leaked in signed-in account menu"

    {:ok, _viewer_profile, viewer_html} = live(signed_conn, "/u/#{viewer_sid}")
    assert viewer_html =~ "Signed In Viewer"
    assert viewer_html =~ "signed_in_viewer"
    assert author_sid != viewer_sid
  end
end
