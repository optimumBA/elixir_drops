defmodule CanonicalDropSlugs.DropsTest do
  # The Markdown cache is one node-wide table, so these tests must not run concurrently.
  use ElixirDropsWeb.ConnCase, async: false

  import ElixirDrops.AccountsFixtures
  import ElixirDrops.CommentsFixtures
  import ElixirDrops.DropsFixtures
  import ElixirDrops.NotificationsFixtures
  import Phoenix.LiveViewTest
  import Swoosh.TestAssertions

  alias ElixirDrops.Drops
  alias ElixirDrops.Drops.Drop
  alias ElixirDrops.MarkdownCache
  alias ElixirDrops.MarkdownFormatter
  alias ElixirDrops.Newsletter
  alias ElixirDrops.Newsletter.NewsletterSubscriber
  alias ElixirDrops.Repo
  alias ElixirDrops.Sitemap

  @title "Redirect Me Please"
  @slug "redirect-me-please"

  setup do
    MarkdownCache.clear_all()
    :ok
  end

  defp make_drop(attrs \\ %{}, user \\ nil) do
    attrs = Map.merge(%{title: @title, body: "Plain words about pipes."}, attrs)
    drop_fixture(%Drop{}, user || user_fixture(), attrs)
  end

  defp slug_path(drop, slug), do: "/d/#{drop.short_id}/#{slug}"
  defp site(path), do: ElixirDropsWeb.Endpoint.url() <> path

  # A 404 may be sent by the controller or raised; both count.
  defp fetch(conn, path, accept) do
    conn = conn |> put_req_header("accept", accept) |> get(path)
    {conn.status, get_resp_header(conn, "location")}
  rescue
    error -> {Plug.Exception.status(error), []}
  end

  defp assert_301(conn, path, accept, target_path) do
    {status, location} = fetch(conn, path, accept)
    assert status == 301, "#{path} (#{accept}): status #{status}, expected 301"
    assert [target] = location, "#{path} (#{accept}): location #{inspect(location)}"
    uri = URI.parse(target)
    assert uri.path == target_path, "#{path} (#{accept}): redirected to #{target}"

    assert uri.query == URI.parse(path).query,
           "#{path} (#{accept}): query string not preserved in #{target}"
  end

  defp count_queries(fun) do
    ref = make_ref()
    test = self()
    id = "cds-queries-#{System.unique_integer([:positive])}"

    :telemetry.attach(
      id,
      [:elixir_drops, :repo, :query],
      fn _event, _measurements, _metadata, _config ->
        if self() == test, do: send(test, ref)
      end,
      nil
    )

    try do
      result = fun.()
      {result, drain(ref, 0)}
    after
      :telemetry.detach(id)
    end
  end

  defp drain(ref, count) do
    receive do
      ^ref -> drain(ref, count + 1)
    after
      0 -> count
    end
  end

  test "create and title change store the expected slugs" do
    examples = "CDS_SLUG_EXAMPLES" |> System.fetch_env!() |> Jason.decode!()
    assert examples != []
    assert :slug in Drop.__schema__(:fields)
    user = user_fixture()

    for [title, slug] <- examples do
      created = make_drop(%{title: title}, user)

      assert Repo.reload!(created).slug == slug,
             "create #{inspect(title)}: #{inspect(Repo.reload!(created).slug)} != #{inspect(slug)}"

      other = make_drop(%{title: "Before the edit"}, user)
      assert Repo.reload!(other).slug == "before-the-edit"
      {:ok, _updated} = Drops.update_drop(other, user, %{title: title})

      assert Repo.reload!(other).slug == slug,
             "update to #{inspect(title)}: #{inspect(Repo.reload!(other).slug)}"
    end
  end

  test "a blank slug is filled on the next changeset" do
    drop = make_drop()

    for blank <- [nil, ""] do
      changeset = Drop.changeset(Map.put(drop, :slug, blank), %{body: "Another body"})
      assert Ecto.Changeset.get_field(changeset, :slug) == @slug, "blank #{inspect(blank)}"
    end
  end

  test "the bare URL and a wrong slug answer 301 to the slug URL with the query string", %{
    conn: conn
  } do
    drop = make_drop()
    make_drop(%{title: "Some Other Drop"})
    target = slug_path(drop, @slug)

    for base <- [
          "/d/#{drop.short_id}",
          slug_path(drop, "wrong-slug"),
          slug_path(drop, "some-other-drop")
        ],
        query <- ["?comment_id=abc&utm_source=x%20y", ""],
        accept <- ["text/html", "text/markdown"] do
      assert_301(conn, base <> query, accept, target)
    end

    {:ok, _updated} = Drops.update_drop(drop, drop.user, %{title: "Renamed Drop"})

    for accept <- ["text/html", "text/markdown"] do
      assert_301(conn, target <> "?a=1", accept, slug_path(drop, "renamed-drop"))
    end
  end

  test "an unknown short ID answers 404 with no redirect", %{conn: conn} do
    make_drop()

    for path <- ["/d/zzzzzzzz", "/d/zzzzzzzz?a=1", "/d/zzzzzzzz/#{@slug}"],
        accept <- ["text/html", "text/markdown"] do
      {status, location} = fetch(conn, path, accept)
      assert status == 404, "#{path} (#{accept}): status #{status}"
      assert location == [], "#{path} (#{accept}): redirected to #{inspect(location)}"
    end
  end

  test "the slug URL renders the Drop with its canonical link and JSON-LD", %{conn: conn} do
    drop = make_drop()
    path = slug_path(drop, @slug)

    conn = get(conn, path)
    document = conn |> html_response(200) |> Floki.parse_document!()

    assert Floki.attribute(document, "link[rel='canonical']", "href") == [site(path)]
    assert Floki.attribute(document, "meta[property='og:url']", "content") == [site(path)]
    assert Floki.attribute(document, "meta[name='twitter:url']", "content") == [site(path)]

    assert Floki.attribute(document, "link[rel='alternate'][type='text/markdown']", "href") ==
             [site("/d/#{drop.short_id}.md")]

    [{_tag, _attrs, [json]}] = Floki.find(document, "script[type='application/ld+json']")
    data = Jason.decode!(json)
    assert data["url"] == "https://elixirdrops.net" <> path
    assert data["mainEntityOfPage"]["@id"] == "https://elixirdrops.net" <> path

    {:ok, _view, html} = live(build_conn(), path)
    assert html =~ @title
  end

  test "live navigation to a stale slug replaces it with the current slug", %{conn: conn} do
    drop = make_drop()
    {:ok, home, _html} = live(conn, "/")

    assert {:error, {:live_redirect, %{kind: :replace, to: to}}} =
             live_redirect(home, to: slug_path(drop, "old-title") <> "?comment_id=abc")

    uri = URI.parse(to)
    assert uri.path == slug_path(drop, @slug)
    assert URI.decode_query(uri.query || "") == %{"comment_id" => "abc"}
  end

  test "the code snippet URL still reaches the snippet page", %{conn: conn} do
    drop = make_drop(%{body: "```elixir\nIO.puts(1)\n```"})
    auth = Application.get_env(:elixir_drops, :wallaby_auth)
    header = "Basic " <> Base.encode64("#{auth[:username]}:#{auth[:password]}")
    path = "/d/#{drop.id}/code_snippet"

    assert get(conn, path).status == 401

    assert conn |> put_req_header("authorization", header) |> get(path) |> response(200) =~
             "drop-image internal"
  end

  test "the .md URL names the slug URL as canonical and cache hits skip the database", %{
    conn: conn
  } do
    drop = make_drop()
    path = "/d/#{drop.short_id}.md"
    canonical = [~s(<#{site(slug_path(drop, @slug))}>; rel="canonical")]

    first = get(conn, path)
    assert response(first, 200) =~ "# #{@title}"
    assert get_resp_header(first, "content-type") |> Enum.join() =~ "text/markdown"
    assert get_resp_header(first, "link") == canonical

    {second, queries} = count_queries(fn -> get(conn, path) end)
    assert response(second, 200) == response(first, 200)
    assert get_resp_header(second, "link") == canonical
    assert queries == 0, "a cache hit ran #{queries} queries"

    {:ok, _updated} = Drops.update_drop(drop, drop.user, %{title: "Renamed Drop"})

    assert get_resp_header(get(conn, path), "link") ==
             [~s(<#{site(slug_path(drop, "renamed-drop"))}>; rel="canonical")]
  end

  test "the slug URL asked for as Markdown answers the Drop Markdown", %{conn: conn} do
    drop = make_drop()
    path = slug_path(drop, @slug)

    response = conn |> put_req_header("accept", "text/markdown") |> get(path)

    assert response(response, 200) =~ "# #{@title}"
    assert get_resp_header(response, "content-type") |> Enum.join() =~ "text/markdown"
    assert get_resp_header(response, "link") == [~s(<#{site(path)}>; rel="canonical")]
    assert get_resp_header(response, "vary") |> Enum.join(",") =~ ~r/accept/i

    html = conn |> put_req_header("accept", "text/html") |> get(path)
    assert html_response(html, 200) =~ "<html"
    assert get_resp_header(html, "vary") |> Enum.join(",") =~ ~r/accept/i
  end

  # Every link or copied address of the Drop on a page, Markdown links aside.
  defp drop_addresses(html, drop) do
    document = Floki.parse_document!(html)

    Floki.attribute(document, "a", "href")
    |> Enum.concat(Floki.attribute(document, "[data-clipboard-text]", "data-clipboard-text"))
    |> Enum.map(&URI.parse/1)
    |> Enum.filter(fn uri ->
      path = uri.path || ""
      String.starts_with?(path, "/d/#{drop.short_id}") and not String.ends_with?(path, ".md")
    end)
  end

  defp assert_slugged(html, drop, slug, where) do
    addresses = drop_addresses(html, drop)
    assert addresses != [], "#{where}: no link to the Drop"
    expected = slug_path(drop, slug)

    for uri <- addresses do
      assert String.trim_trailing(uri.path, "/") == expected,
             "#{where}: #{URI.to_string(uri)} is not #{expected}"
    end

    addresses
  end

  test "the sitemap, feed, digest email and Markdown link to the slug URL", %{conn: conn} do
    drop = make_drop()
    url = site(slug_path(drop, @slug))

    {:ok, sitemap_path} = Sitemap.generate_full()
    on_exit(fn -> File.rm(sitemap_path) end)
    sitemap = conn |> get("/sitemap.xml") |> response(200)
    assert sitemap =~ "<loc>#{url}</loc>"

    feed = conn |> get("/feed.xml") |> response(200)
    assert feed =~ "<link>#{url}</link>"
    assert feed =~ "<guid>#{url}</guid>"

    Repo.insert!(%NewsletterSubscriber{
      email: "cds-reader@example.com",
      status: "active",
      unsubscribe_token: "cds-unsubscribe-token"
    })

    assert Newsletter.deliver_weekly_digest() == :ok
    assert_email_sent(fn email -> email.text_body =~ "#{@title}: #{url}\n" end)

    loaded = Drops.get_drop_by_short_id(drop.short_id)
    assert MarkdownFormatter.format_drop(loaded) =~ "URL: #{url}\n"
    assert MarkdownFormatter.format_index([loaded]) =~ "](#{site("/d/#{drop.short_id}.md")})"
  end

  test "home, Drop, related, topic and archive pages link to the slug URL", %{conn: conn} do
    author = user_fixture()
    drop = make_drop(%{tags: ["cds"]}, author)
    related = make_drop(%{title: "Related Sibling", tags: ["cds"]}, author)
    viewer = sign_in_user(conn, user_fixture())

    {:ok, home, _html} = live(viewer, "/")
    assert_slugged(render(home), drop, @slug, "home")

    {:ok, page, _html} = live(viewer, slug_path(drop, @slug))
    html = render(page)
    assert_slugged(html, drop, @slug, "Drop page copy link")
    assert_slugged(html, related, "related-sibling", "related Drops")

    guest = conn |> get(slug_path(drop, @slug)) |> html_response(200)

    return_tos =
      guest
      |> Floki.parse_document!()
      |> Floki.attribute("a[href^='/auth/github']", "href")
      |> Enum.map(&URI.decode_query(URI.parse(&1).query || ""))
      |> Enum.map(& &1["return_to"])
      |> Enum.reject(&is_nil/1)

    assert return_tos != []

    assert Enum.all?(return_tos, &(&1 == slug_path(drop, @slug))),
           "sign-in links return to #{inspect(return_tos)}"

    for path <- ["/tags/cds", "/archive"] do
      assert_slugged(conn |> get(path) |> html_response(200), drop, @slug, path)
    end
  end

  test "profile and notification links use the slug URL and keep the comment", %{conn: conn} do
    author = user_fixture()
    commenter = user_fixture()
    drop = make_drop(%{}, author)
    comment = comment_fixture(drop, commenter, nil, %{body: "A thoughtful reply"})
    notification_fixture(commenter, author, comment)

    {:ok, profile, _html} = live(conn, "/u/#{author.short_id}/drops")
    assert_slugged(render_async(profile, 5_000), drop, @slug, "profile Drops")

    {:ok, discussion, _html} = live(conn, "/u/#{commenter.short_id}/comments")
    html = render_async(discussion, 5_000)
    addresses = assert_slugged(html, drop, @slug, "profile Comments")
    assert Enum.any?(addresses, &((&1.query || "") =~ "comment_id=#{comment.id}"))

    {:ok, home, _html} = live(sign_in_user(conn, author), "/")

    hrefs =
      render(home)
      |> Floki.parse_document!()
      |> Floki.find("#notifications-container a")
      |> Floki.attribute("href")

    assert [href] = Enum.filter(hrefs, &String.contains?(&1, drop.short_id))
    uri = URI.parse(href)
    assert String.trim_trailing(uri.path, "/") == slug_path(drop, @slug), "notification: #{href}"
    assert URI.decode_query(uri.query) == %{"comment_id" => comment.id}
  end

  test "saving a Drop redirects to its slug URL", %{conn: conn} do
    {:ok, view, _html} = live(sign_in_user(conn, user_fixture()), "/drops/new")

    view
    |> form("#drops-editor-form", drop: %{title: "Saved From The Editor", body: "Plain words."})
    |> render_submit()

    drop = Repo.get_by!(Drop, title: "Saved From The Editor")
    {path, _flash} = assert_redirect(view)
    assert path == slug_path(drop, "saved-from-the-editor")
  end

  test "sitemap and feed queries do not grow with the number of Drops", %{conn: conn} do
    user = user_fixture()

    measure = fn count ->
      for n <- 1..count, do: make_drop(%{title: "Scale #{count} #{n}"}, user)

      {{:ok, path}, sitemap_queries} = count_queries(&Sitemap.generate_full/0)
      on_exit(fn -> File.rm(path) end)
      assert File.read!(path) =~ ~r{/d/\w+/scale-#{count}-1</loc>}
      {feed, feed_queries} = count_queries(fn -> get(conn, "/feed.xml") end)
      assert response(feed, 200) =~ ~r{/d/\w+/scale-#{count}-\d+</link>}
      {sitemap_queries, feed_queries}
    end

    {sitemap_small, feed_small} = measure.(10)
    {sitemap_large, feed_large} = measure.(100)

    assert sitemap_small > 0 and feed_small > 0
    assert sitemap_large <= sitemap_small, "sitemap: #{sitemap_small} then #{sitemap_large}"
    assert feed_large <= feed_small, "feed: #{feed_small} then #{feed_large}"
  end
end
