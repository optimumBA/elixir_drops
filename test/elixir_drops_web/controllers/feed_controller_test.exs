defmodule ElixirDropsWeb.FeedControllerTest do
  use ElixirDropsWeb.ConnCase, async: true

  import ElixirDrops.AccountsFixtures
  import ElixirDrops.DropsFixtures

  alias ElixirDrops.Drops.Drop
  alias ElixirDrops.Repo

  describe "GET /feed.xml" do
    @describetag error_path_exemption:
                   "An empty collection renders a valid empty RSS channel; there are no parameterized error paths on /feed.xml."

    test "returns RSS 2.0 XML for up to the latest 50 drops without session cookies", %{
      conn: conn
    } do
      author_email = "rss-test-author@example.com"
      user = user_fixture(%{email: author_email, github_username: "rsstester"})
      base = ~N[2026-06-01 12:00:00]

      drops =
        for index <- 1..55 do
          drop =
            drop_fixture(%Drop{}, user, %{
              title: "RSS Drop #{String.pad_leading(Integer.to_string(index), 2, "0")}",
              body:
                "Learn **Elixir #{index}** via [docs](https://elixir-lang.org) and `Enum.map/2`.\n\n```elixir\nEnum.map([1, 2], &(&1 * 2))\n```"
            })

          drop
          |> Ecto.Changeset.change(inserted_at: NaiveDateTime.add(base, index * 60, :second))
          |> Repo.update!()
        end

      expected_drops =
        drops
        |> Enum.reverse()
        |> Enum.take(50)

      conn =
        conn
        |> put_req_header("accept", "application/rss+xml")
        |> get("/feed.xml")

      body = response(conn, 200)
      assert [content_type] = get_resp_header(conn, "content-type")
      assert content_type =~ "application/rss+xml"
      assert content_type =~ "charset=utf-8"
      assert get_resp_header(conn, "set-cookie") == []
      refute body =~ author_email

      doc = parse_rss(body)
      assert xpath_attr(doc, ~c"/rss/@version") == "2.0"
      assert xpath_text(doc, ~c"/rss/channel/title") == "ElixirDrops"

      assert xpath_text(doc, ~c"/rss/channel/description") ==
               "Short, focused tips for Elixir, Phoenix and OTP, with code examples and explanations."

      items = :xmerl_xpath.string(~c"/rss/channel/item", doc)
      assert length(items) == 50

      for {item, drop} <- Enum.zip(items, expected_drops) do
        expected_url = url(~p"/d/#{drop.short_id}/#{drop.slug}")
        description = xpath_text(item, ~c"./description")

        assert xpath_text(item, ~c"./title") == drop.title
        assert xpath_text(item, ~c"./link") == expected_url
        assert xpath_text(item, ~c"./guid") == expected_url
        assert description =~ "Learn Elixir"
        refute description =~ "**"
        refute description =~ "```"
        refute description =~ "](https://"
        refute description =~ author_email

        assert xpath_text(item, ~c"./pubDate") ==
                 Calendar.strftime(drop.inserted_at, "%a, %d %b %Y %H:%M:%S +0000")
      end
    end

    test "escapes XML special characters in titles and bodies", %{conn: conn} do
      user = user_fixture()
      title = ~s(Pipes & <Tags> "Quoted" 'Single')
      body = ~s(Compare 5 > 3 & 1 < 2 with "double" and 'single' quotes.)
      drop_fixture(%Drop{}, user, %{title: title, body: body})

      conn =
        conn
        |> put_req_header("accept", "*/*")
        |> get("/feed.xml")

      xml = response(conn, 200)
      assert get_resp_header(conn, "set-cookie") == []

      doc = parse_rss(xml)
      [item] = :xmerl_xpath.string(~c"/rss/channel/item", doc)

      assert xpath_text(item, ~c"./title") == title
      assert xpath_text(item, ~c"./description") == body
    end

    test "returns a valid empty RSS 2.0 channel when no drops exist", %{conn: conn} do
      Repo.delete_all(Drop)

      conn =
        conn
        |> put_req_header("accept", "application/rss+xml")
        |> get("/feed.xml")

      xml = response(conn, 200)
      assert [content_type] = get_resp_header(conn, "content-type")
      assert content_type =~ "application/rss+xml"
      assert get_resp_header(conn, "set-cookie") == []

      doc = parse_rss(xml)
      assert xpath_attr(doc, ~c"/rss/@version") == "2.0"
      assert xpath_text(doc, ~c"/rss/channel/title") == "ElixirDrops"
      assert :xmerl_xpath.string(~c"/rss/channel/item", doc) == []
    end
  end

  describe "GET /rss.xml" do
    test "permanently redirects to /feed.xml without setting a session cookie", %{conn: conn} do
      conn =
        conn
        |> put_req_header("accept", "application/rss+xml")
        |> get("/rss.xml")

      assert conn.status == 301
      assert get_resp_header(conn, "location") == ["/feed.xml"]
      assert get_resp_header(conn, "set-cookie") == []
    end
  end

  describe "GET /" do
    test "renders the RSS autodiscovery link inside the HTML head", %{conn: conn} do
      conn = get(conn, "/")
      html = response(conn, 200)

      {:ok, doc} = Floki.parse_document(html)

      links =
        doc
        |> Floki.find("head link[rel=alternate][type=\"application/rss+xml\"]")
        |> Enum.map(fn {_tag, attrs, _children} -> Map.new(attrs) end)

      assert Enum.any?(links, fn attrs ->
               attrs["rel"] == "alternate" &&
                 attrs["type"] == "application/rss+xml" &&
                 attrs["title"] == "ElixirDrops" &&
                 attrs["href"] == url(~p"/feed.xml")
             end)
    end
  end

  defp parse_rss(xml) do
    {doc, _rest} =
      xml
      |> String.to_charlist()
      |> :xmerl_scan.string(quiet: true)

    doc
  end

  defp xpath_attr(node, expr) do
    case :xmerl_xpath.string(expr, node) do
      [attr | _rest] ->
        attr
        |> elem(8)
        |> List.to_string()

      [] ->
        nil
    end
  end

  defp xpath_text(node, expr) do
    case :xmerl_xpath.string(expr, node) do
      [element | _rest] ->
        element
        |> elem(8)
        |> Enum.filter(&(elem(&1, 0) == :xmlText))
        |> Enum.map_join("", fn text_node ->
          text_node
          |> elem(4)
          |> List.to_string()
        end)

      [] ->
        nil
    end
  end
end
