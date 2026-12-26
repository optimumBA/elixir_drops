defmodule KogenRssDriver do
  alias ElixirDrops.AccountsFixtures
  alias ElixirDrops.Drops.Drop
  alias ElixirDrops.DropsFixtures
  alias ElixirDrops.Repo
  alias ElixirDropsWeb.Endpoint

  def run([mode, accept]) do
    owner = Ecto.Adapters.SQL.Sandbox.start_owner!(Repo, shared: true)

    try do
      Repo.delete_all(Drop)

      result =
        case mode do
          "populated" -> run_populated(accept)
          "escaping" -> run_escaping(accept)
          "empty" -> run_empty(accept)
          "redirect" -> run_redirect(accept)
          "autodiscovery" -> run_autodiscovery(accept)
        end

      IO.puts("__KOGEN_RSS_JSON__" <> Jason.encode!(result))
    after
      Ecto.Adapters.SQL.Sandbox.stop_owner(owner)
    end
  end

  defp run_populated(accept) do
    author_email = "secret-author-rss@example.com"
    user = AccountsFixtures.user_fixture(%{email: author_email, github_username: "rssauthor"})

    small_drops = seed_drops(user, 1..5)
    {_status_s, _headers_s, _body_s, queries_small} = dispatch_get("/feed.xml", accept)

    more_drops = seed_drops(user, 6..55)
    all_drops = small_drops ++ more_drops
    expected_drops = all_drops |> Enum.reverse() |> Enum.take(50)

    {status, headers, body, queries_large} = dispatch_get("/feed.xml", accept)
    {xml_valid, rss, xml_error} = parse_rss(body)

    %{
      status: status,
      headers: headers,
      body: body,
      xml_valid: xml_valid,
      xml_error: xml_error,
      rss: rss,
      queries_small: queries_small,
      queries_large: queries_large,
      endpoint_url: Endpoint.url(),
      author_email: author_email,
      expected_drops:
        Enum.map(expected_drops, fn drop ->
          %{
            short_id: drop.short_id,
            slug: drop.slug,
            title: drop.title,
            inserted_at_iso: NaiveDateTime.to_iso8601(drop.inserted_at) <> "Z"
          }
        end)
    }
  end

  defp run_escaping(accept) do
    user = AccountsFixtures.user_fixture()
    title = ~s(Pipes & <Tags> "Quoted" 'Single')
    body_md = ~s(Compare 5 > 3 & 1 < 2 with "double" and 'single' quotes.)
    DropsFixtures.drop_fixture(%Drop{}, user, %{title: title, body: body_md})

    {status, headers, body, _queries} = dispatch_get("/feed.xml", accept)
    {xml_valid, rss, xml_error} = parse_rss(body)

    %{
      status: status,
      headers: headers,
      xml_valid: xml_valid,
      xml_error: xml_error,
      rss: rss,
      expected_title: title
    }
  end

  defp run_empty(accept) do
    {status, headers, body, _queries} = dispatch_get("/feed.xml", accept)
    {xml_valid, rss, xml_error} = parse_rss(body)

    %{
      status: status,
      headers: headers,
      xml_valid: xml_valid,
      xml_error: xml_error,
      rss: rss
    }
  end

  defp run_redirect(accept) do
    {status, headers, _body, _queries} = dispatch_get("/rss.xml", accept)
    %{status: status, headers: headers}
  end

  defp run_autodiscovery(accept) do
    {status, headers, body, _queries} = dispatch_get("/", accept)

    rss_links =
      case Floki.parse_document(body) do
        {:ok, doc} ->
          doc
          |> Floki.find("head link[rel=alternate][type=\"application/rss+xml\"]")
          |> Enum.map(fn {_tag, attrs, _children} -> Map.new(attrs) end)

        _other ->
          []
      end

    %{
      status: status,
      headers: headers,
      endpoint_url: Endpoint.url(),
      rss_links: rss_links
    }
  end

  defp seed_drops(user, range) do
    base = ~N[2026-06-01 12:00:00]

    for index <- range do
      drop =
        DropsFixtures.drop_fixture(%Drop{}, user, %{
          title: "RSS Drop #{String.pad_leading(Integer.to_string(index), 2, "0")}",
          body:
            "Learn **Elixir #{index}** via [docs](https://elixir-lang.org) and `Enum.map/2`.\n\n```elixir\nEnum.map([1, 2], &(&1 * 2))\n```"
        })

      drop
      |> Ecto.Changeset.change(inserted_at: NaiveDateTime.add(base, index * 60, :second))
      |> Repo.update!()
    end
  end

  defp dispatch_get(path, accept) do
    counter = :ets.new(:rss_query_counter, [:set, :public])
    :ets.insert(counter, {:count, 0})
    handler_id = "kogen-rss-query-counter-#{System.unique_integer([:positive])}"

    :telemetry.attach(
      handler_id,
      [:elixir_drops, :repo, :query],
      fn _event, _measurements, _metadata, table ->
        :ets.update_counter(table, :count, {2, 1})
      end,
      counter
    )

    try do
      conn =
        Phoenix.ConnTest.build_conn()
        |> Plug.Conn.put_req_header("accept", accept)
        |> Phoenix.ConnTest.dispatch(Endpoint, :get, path)

      [{:count, count}] = :ets.lookup(counter, :count)
      {conn.status, headers_to_map(conn.resp_headers), conn.resp_body, count}
    rescue
      e in Phoenix.Router.NoRouteError ->
        [{:count, count}] = :ets.lookup(counter, :count)
        {e.plug_status, %{}, "", count}
    after
      :telemetry.detach(handler_id)
      :ets.delete(counter)
    end
  end

  defp headers_to_map(headers) do
    Enum.reduce(headers, %{}, fn {key, value}, acc ->
      Map.update(acc, String.downcase(key), [value], &(&1 ++ [value]))
    end)
  end

  defp parse_rss(xml_body) when is_binary(xml_body) and byte_size(xml_body) > 0 do
    {doc, _rest} = :xmerl_scan.string(String.to_charlist(xml_body), quiet: true)

    version = xpath_attr(doc, ~c"/rss/@version")
    channel_title = xpath_text(doc, ~c"/rss/channel/title")
    channel_link = xpath_text(doc, ~c"/rss/channel/link")
    channel_description = xpath_text(doc, ~c"/rss/channel/description")

    items =
      doc
      |> xpath_nodes(~c"/rss/channel/item")
      |> Enum.map(fn item ->
        %{
          title: xpath_text(item, ~c"./title"),
          link: xpath_text(item, ~c"./link"),
          guid: xpath_text(item, ~c"./guid"),
          description: xpath_text(item, ~c"./description"),
          pub_date: xpath_text(item, ~c"./pubDate")
        }
      end)

    {true,
     %{
       version: version,
       channel_title: channel_title,
       channel_link: channel_link,
       channel_description: channel_description,
       items: items
     }, nil}
  catch
    :exit, reason -> {false, nil, inspect(reason)}
  end

  defp parse_rss(_empty), do: {false, nil, "empty body"}

  defp xpath_nodes(node, expr), do: :xmerl_xpath.string(expr, node)

  defp xpath_attr(node, expr) do
    case :xmerl_xpath.string(expr, node) do
      [attr | _rest] -> elem(attr, 8) |> List.to_string()
      [] -> nil
    end
  end

  defp xpath_text(node, expr) do
    case :xmerl_xpath.string(expr, node) do
      [element | _rest] ->
        element
        |> elem(8)
        |> Enum.filter(&(elem(&1, 0) == :xmlText))
        |> Enum.map_join("", &(elem(&1, 4) |> List.to_string()))

      [] ->
        nil
    end
  end
end

KogenRssDriver.run(System.argv())
