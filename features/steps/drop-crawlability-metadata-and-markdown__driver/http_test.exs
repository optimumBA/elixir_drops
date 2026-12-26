defmodule DropCrawlabilityMetadataAndMarkdown.HttpTest do
  # The Markdown cache is one node-wide table, so these tests must not run concurrently.
  use ElixirDropsWeb.ConnCase, async: false

  import ElixirDrops.AccountsFixtures
  import ElixirDrops.DropsFixtures

  alias ElixirDrops.Drops.Drop
  alias ElixirDrops.MarkdownCache

  @title "Oban.insert_all/1 doesn't enforce unique"
  @body "Negotiated body of the crawlability Drop."
  @unknown_path "/d/zzzzzzzz"

  setup do
    MarkdownCache.clear_all()
    user = user_fixture()
    drop = drop_fixture(%Drop{}, user, %{title: @title, body: @body})

    %{drop: drop, user: user}
  end

  defp get_as(conn, path, accept),
    do: conn |> put_req_header("accept", accept) |> get(path)

  defp header(conn, name), do: conn |> get_resp_header(name) |> Enum.join(", ")

  defp assert_varies_on_accept(conn, path) do
    values =
      conn
      |> header("vary")
      |> String.split(",")
      |> Enum.map(&(&1 |> String.trim() |> String.downcase()))

    assert "accept" in values, "#{path}: Vary does not contain Accept: #{inspect(values)}"
  end

  defp assert_markdown(conn, path, canonical) do
    assert conn.status == 200, "#{path}: status #{conn.status}"
    assert header(conn, "content-type") =~ "text/markdown", "#{path}: content type"
    assert header(conn, "link") =~ "<#{canonical}>", "#{path}: Link #{header(conn, "link")}"
    assert header(conn, "link") =~ ~s(rel="canonical"), "#{path}: Link rel"
  end

  defp assert_sign_in_links_nofollow(conn, path, minimum) do
    links =
      conn
      |> get(path)
      |> html_response(200)
      |> Floki.parse_document!()
      |> Floki.find("a[href^='/auth/github']")

    assert length(links) >= minimum,
           "#{path}: expected at least #{minimum} sign-in links, got #{length(links)}"

    for link <- links do
      rel = link |> Floki.attribute("rel") |> Enum.join(" ") |> String.split()

      assert "nofollow" in rel, "#{path}: sign-in link without nofollow: #{Floki.raw_html(link)}"
    end
  end

  defp count_queries(fun) do
    test_pid = self()
    ref = make_ref()

    :telemetry.attach(
      {__MODULE__, ref},
      [:elixir_drops, :repo, :query],
      fn _event, _measurements, _metadata, _config ->
        if self() == test_pid, do: send(test_pid, ref)
      end,
      nil
    )

    fun.()
    :telemetry.detach({__MODULE__, ref})

    received(ref, 0)
  end

  defp received(ref, count) do
    receive do
      ^ref -> received(ref, count + 1)
    after
      0 -> count
    end
  end

  test "GET /d/zzzzzzzz answers HTTP 404 with no redirect", %{conn: conn} do
    {status, headers, _body} = assert_error_sent(404, fn -> get(conn, @unknown_path) end)

    assert status == 404
    assert List.keyfind(headers, "location", 0) == nil
  end

  test "the title Oban.insert_all/1 doesn't enforce unique is escaped once in title, og:title and twitter:title",
       %{
         conn: conn,
         drop: drop
       } do
    html = conn |> get("/d/#{drop.short_id}/#{drop.slug}") |> html_response(200)

    refute html =~ "&amp;#39;", "the page double escapes the title"

    document = Floki.parse_document!(html)
    # The parser leaves <title> text as written, so decode its entities exactly once.
    written = document |> Floki.find("head > title") |> Floki.text()
    title = "<p>#{written}</p>" |> Floki.parse_fragment!() |> Floki.text()

    assert title =~ @title, "<title> is #{inspect(written)}"

    for selector <- [~s(meta[property="og:title"]), ~s(meta[name="twitter:title"])] do
      assert [content] = Floki.attribute(document, selector, "content")
      assert content =~ @title, "#{selector} is #{inspect(content)}"
    end
  end

  test "GET /llms.txt answers 200 as text and references the public entry points", %{conn: conn} do
    conn = get(conn, "/llms.txt")

    assert conn.status == 200
    assert header(conn, "content-type") =~ ~r{^text/(plain|markdown)}

    body = conn.resp_body

    assert body =~ "ElixirDrops"
    assert body =~ "/d/<short_id>.md"

    paths =
      ~r{(?:https?://|(?<![\w.<>/])/)[^\s()\[\]"'`]*}
      |> Regex.scan(body)
      |> Enum.map(fn [reference] ->
        URI.parse(String.replace(reference, ~r/[.,:;]+$/, "")).path || "/"
      end)

    for path <- ["/", "/archive", "/index.md", "/sitemap.xml"] do
      assert path in paths, "llms.txt does not reference #{path}, only #{inspect(paths)}"
    end
  end

  test "GET / and GET /archive asking for text/markdown answer the Markdown index", %{
    conn: conn,
    drop: drop
  } do
    for path <- ["/", "/archive"] do
      response = get_as(conn, path, "text/markdown")

      assert_markdown(response, path, url(~p"/archive"))
      assert_varies_on_accept(response, path)
      assert response.resp_body =~ @title
      assert response.resp_body =~ "/d/#{drop.short_id}.md"
      refute response.resp_body =~ "<html"
    end
  end

  test "GET of a Drop asking for text/markdown answers the Drop Markdown", %{
    conn: conn,
    drop: drop
  } do
    path = "/d/#{drop.short_id}/#{drop.slug}"
    response = get_as(conn, path, "text/markdown")

    assert_markdown(response, path, url(~p"/d/#{drop.short_id}/#{drop.slug}"))
    assert_varies_on_accept(response, path)
    assert response.resp_body =~ "# #{@title}"
    assert response.resp_body =~ @body
    refute response.resp_body =~ "<html"
  end

  test "GET /d/zzzzzzzz asking for text/markdown answers HTTP 404", %{conn: conn} do
    status =
      try do
        get_as(conn, @unknown_path, "text/markdown").status
      rescue
        error -> Plug.Exception.status(error)
      end

    assert status == 404
  end

  test "GET /, /archive and a Drop asking for text/html answer HTML that varies on Accept", %{
    conn: conn,
    drop: drop
  } do
    for path <- ["/", "/archive", "/d/#{drop.short_id}/#{drop.slug}"] do
      response = get_as(conn, path, "text/html")

      assert html_response(response, 200) =~ "<html"
      assert_varies_on_accept(response, path)
    end
  end

  test "GET /index.md and GET of a Drop .md keep answering Markdown with a canonical link", %{
    conn: conn,
    drop: drop
  } do
    assert_markdown(get(conn, "/index.md"), "/index.md", url(~p"/archive"))

    path = "/d/#{drop.short_id}.md"
    assert_markdown(get(conn, path), path, url(~p"/d/#{drop.short_id}/#{drop.slug}"))
  end

  test "every GitHub sign-in link on GET / and on a Drop page has rel nofollow", %{
    conn: conn,
    drop: drop
  } do
    # Guest pages: the navbar and the sign-in dialog; a Drop page adds the comment prompt.
    assert_sign_in_links_nofollow(conn, "/", 2)
    assert_sign_in_links_nofollow(conn, "/d/#{drop.short_id}/#{drop.slug}", 3)
  end

  test "GET / asking for text/markdown runs no more queries for 100 Drops than for 10", %{
    conn: conn,
    user: user
  } do
    measure = fn ->
      MarkdownCache.clear_all()

      count_queries(fn ->
        assert get_as(conn, "/", "text/markdown").status == 200
      end)
    end

    for number <- 2..10, do: drop_fixture(%Drop{}, user, %{title: "Listed Drop #{number}"})
    for_ten = measure.()

    for number <- 11..100, do: drop_fixture(%Drop{}, user, %{title: "Listed Drop #{number}"})
    for_hundred = measure.()

    assert for_ten > 0, "no query was observed"
    assert for_hundred <= for_ten, "#{for_ten} queries for 10 Drops, #{for_hundred} for 100"
  end
end
