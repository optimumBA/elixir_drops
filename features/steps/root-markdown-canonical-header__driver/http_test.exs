defmodule RootMarkdownCanonicalHeader.HttpTest do
  # The Markdown cache is one node-wide table, so these tests must not run concurrently.
  use ElixirDropsWeb.ConnCase, async: false

  import ElixirDrops.AccountsFixtures
  import ElixirDrops.DropsFixtures

  alias ElixirDrops.Drops.Drop
  alias ElixirDrops.MarkdownCache

  setup do
    MarkdownCache.clear_all()
    drop = drop_fixture(%Drop{}, user_fixture(), %{title: "Canonical header Drop"})

    %{drop: drop}
  end

  defp get_markdown(path) do
    build_conn() |> put_req_header("accept", "text/markdown") |> get(path)
  end

  defp assert_markdown_canonical(conn, path, canonical) do
    assert conn.status == 200, "#{path}: status #{conn.status}"

    assert conn |> get_resp_header("content-type") |> Enum.join() =~ "text/markdown",
           "#{path}: not Markdown"

    links = get_resp_header(conn, "link")

    assert links == [~s(<#{canonical}>; rel="canonical")],
           "#{path}: expected canonical #{canonical}, got #{inspect(links)}"
  end

  defp assert_html_canonical(path, canonical) do
    links =
      build_conn()
      |> get(path)
      |> html_response(200)
      |> Floki.parse_document!()
      |> Floki.find("link[rel='canonical']")
      |> Floki.attribute("href")

    assert links == [canonical], "#{path}: HTML canonical is #{inspect(links)}"
  end

  test "GET / as Markdown names the home page", %{drop: drop} do
    conn = get_markdown("/")

    assert_markdown_canonical(conn, "/", url(~p"/"))
    assert response(conn, 200) =~ drop.title
  end

  test "GET /index.md names the home page", %{drop: drop} do
    conn = get(build_conn(), "/index.md")

    assert_markdown_canonical(conn, "/index.md", url(~p"/"))
    assert response(conn, 200) =~ drop.title
  end

  test "GET /archive keeps naming the archive" do
    assert_markdown_canonical(get_markdown("/archive"), "/archive", url(~p"/archive"))
    assert_html_canonical("/archive", url(~p"/archive"))
  end

  test "Drop Markdown keeps naming the Drop page", %{drop: drop} do
    page = url(~p"/d/#{drop.short_id}/#{drop.slug}")
    markdown_path = "/d/#{drop.short_id}.md"

    assert_markdown_canonical(get(build_conn(), markdown_path), markdown_path, page)
    assert_markdown_canonical(get_markdown("/d/#{drop.short_id}/#{drop.slug}"), "negotiated Drop", page)
  end

  test "the root HTML page keeps its canonical link" do
    assert_html_canonical("/", url(~p"/"))
  end
end
