defmodule DropTagsAndTopicPages.TopicTest do
  # Writes the shared sitemap file and counts queries.
  use ElixirDropsWeb.ConnCase, async: false

  import ElixirDrops.AccountsFixtures

  alias ElixirDrops.Drops
  alias ElixirDrops.Drops.Drop
  alias ElixirDrops.Repo
  alias ElixirDrops.Sitemap

  @base ~N[2026-06-01 12:00:00]

  setup do
    path = Path.join([:code.priv_dir(:elixir_drops), "static", "sitemap.xml"])
    on_exit(fn -> File.rm(path) end)
    %{user: user_fixture(), site: ElixirDropsWeb.Endpoint.url()}
  end

  test "the topic page lists published Drops newest first with a self-canonical link", %{
    conn: conn,
    user: user,
    site: site
  } do
    older = seed(user, "Older topic drop", ["elixir"], :completed, 1)
    tie_one = seed(user, "First tied drop", ["elixir"], :skipped, 2)
    tie_two = seed(user, "Second tied drop", ["elixir", "otp"], :completed, 2)
    newest = seed(user, "Newest topic drop", ["elixir"], :skipped, 3)
    seed(user, "Pending hidden drop", ["elixir"], :pending, 4)
    seed(user, "Failed hidden drop", ["elixir"], :failed, 5)
    seed(user, "Unrelated hidden drop", ["ecto"], :completed, 6)

    html = conn |> get("/tags/elixir") |> html_response(200)
    doc = Floki.parse_document!(html)
    ties = Enum.sort_by([tie_one, tie_two], & &1.id, :desc)
    expected = [newest] ++ ties ++ [older]

    assert listed(doc) == Enum.map(expected, & &1.short_id)
    text = Floki.text(doc)
    for drop <- expected, do: assert(text =~ drop.title)
    refute text =~ "hidden drop"

    assert doc |> Floki.find("link[rel=canonical]") |> Floki.attribute("href") == [
             site <> "/tags/elixir"
           ]

    assert doc |> Floki.find("title") |> Floki.text() =~ "elixir"

    assert [description] =
             doc |> Floki.find("meta[name=description]") |> Floki.attribute("content")

    assert description =~ "elixir"
    assert Floki.find(doc, "footer a[href=\"/sponsors\"]") != [], "rendered with Layouts.app"
  end

  test "topics without published Drops answer 404", %{conn: conn, user: user} do
    live = seed(user, "Live drop", ["live-topic"], :completed, 1)
    seed(user, "Pending drop", ["pending-topic"], :pending, 2)
    seed(user, "Failed drop", ["failed-topic"], :failed, 3)

    assert status(conn, "/tags/live-topic") == 200

    for tag <- ["unknown-topic", "pending-topic", "failed-topic"] do
      assert status(conn, "/tags/#{tag}") == 404, tag
    end

    {:ok, _drop} = Drops.update_drop(live, user, %{tags: ["renamed-topic"]})
    assert status(conn, "/tags/live-topic") == 404
    assert status(conn, "/tags/renamed-topic") == 200
  end

  test "the sitemap lists each active topic once", %{user: user, site: site} do
    published = seed(user, "One", ["elixir", "otp"], :completed, 1)
    seed(user, "Two", ["elixir"], :skipped, 2)
    seed(user, "Three", ["pending-only"], :pending, 3)
    seed(user, "Four", ["failed-only"], :failed, 4)
    gone = seed(user, "Five", ["gone"], :completed, 5)
    {:ok, _drop} = Drops.update_drop(gone, user, %{tags: []})

    locs = sitemap_locs()

    assert locs |> topics() |> Enum.sort() == [site <> "/tags/elixir", site <> "/tags/otp"]
    assert site <> "/d/" <> published.short_id <> "/" <> published.slug in locs
  end

  test "topic page and sitemap queries do not grow with the number of Drops", %{
    conn: conn,
    user: user
  } do
    seed_scale(user, 1..3)
    {_conn, page_small} = queries(fn -> get(conn, "/tags/scale") end)
    {_locs, sitemap_small} = queries(&sitemap_locs/0)

    seed_scale(user, 4..30)
    {page, page_large} = queries(fn -> get(conn, "/tags/scale") end)
    {locs, sitemap_large} = queries(&sitemap_locs/0)

    assert length(listed(Floki.parse_document!(html_response(page, 200)))) == 30
    assert length(topics(locs)) == 31
    assert page_small > 0
    assert page_large <= page_small, "page: #{page_small} then #{page_large} queries"
    assert sitemap_large <= sitemap_small, "sitemap: #{sitemap_small} then #{sitemap_large}"
  end

  defp seed_scale(user, range) do
    for n <- range, do: seed(user, "Scale #{n}", ["scale", "scale-#{n}"], :completed, n)
  end

  defp seed(user, title, tags, status, minutes) do
    {:ok, drop} =
      Drops.create_drop(%Drop{}, user, %{
        title: title,
        body: "Plain words.",
        tags: tags,
        screenshot: %{status: status}
      })

    drop
    |> Ecto.Changeset.change(inserted_at: NaiveDateTime.add(@base, minutes * 60))
    |> Repo.update!()
  end

  defp listed(doc) do
    doc
    |> Floki.find("a[href]")
    |> Floki.attribute("href")
    |> Enum.flat_map(fn href ->
      case Regex.run(~r{\A/d/([^/.]+)/[^/]+\z}, URI.parse(href).path || "") do
        [_match, short_id] -> [short_id]
        nil -> []
      end
    end)
    |> Enum.uniq()
  end

  defp status(conn, path) do
    get(conn, path).status
  rescue
    error -> Plug.Exception.status(error)
  end

  defp sitemap_locs do
    {:ok, path} = Sitemap.generate_full()

    {doc, _rest} =
      path |> File.read!() |> :binary.bin_to_list() |> :xmerl_scan.string(quiet: true)

    ~c"//url/loc/text()"
    |> :xmerl_xpath.string(doc)
    |> Enum.map(fn text -> text |> elem(4) |> List.to_string() end)
  end

  defp topics(locs), do: Enum.filter(locs, &String.starts_with?(URI.parse(&1).path, "/tags/"))

  defp queries(fun) do
    counter = :counters.new(1, [])
    id = "dtags-queries-#{System.unique_integer([:positive])}"

    :telemetry.attach(
      id,
      [:elixir_drops, :repo, :query],
      fn _event, _measurements, _metadata, ref -> :counters.add(ref, 1, 1) end,
      counter
    )

    try do
      result = fun.()
      {result, :counters.get(counter, 1)}
    after
      :telemetry.detach(id)
    end
  end
end
