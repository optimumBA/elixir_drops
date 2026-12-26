defmodule FixSponsorsPageCtaAndAnalytics.PageTest do
  # Prints what GET /sponsors serves; the step file asserts the expected values.
  use ElixirDropsWeb.ConnCase, async: false

  defp text(node), do: node |> Floki.text(sep: " ") |> String.split() |> Enum.join(" ")

  defp parse(conn), do: conn |> html_response(200) |> Floki.parse_document!()

  defp canonicals(doc), do: Floki.attribute(doc, ~s(link[rel="canonical"]), "href")

  defp analytics_scripts(doc) do
    doc
    |> Floki.find("head script[data-domain]")
    |> Enum.map(fn {_tag, attrs, _children} -> Map.new(attrs) end)
  end

  test "observes the sponsors page", %{conn: conn} do
    response = get(conn, "/sponsors")
    html = html_response(response, 200)
    doc = Floki.parse_document!(html)
    main = Floki.find(doc, "main")
    canonical = url(~p"/sponsors")
    {:ok, sitemap_path} = ElixirDrops.Sitemap.generate_full()
    sitemap = File.read!(sitemap_path)

    mailto_links =
      main
      |> Floki.find(~s(a[href^="mailto:"]))
      |> Enum.map(fn link ->
        %{href: link |> List.wrap() |> Floki.attribute("href") |> List.first(), text: text(link)}
      end)

    figures =
      main
      |> Floki.find("figure")
      |> Enum.map(fn figure ->
        %{
          label: figure |> Floki.attribute(~s([role="img"]), "aria-label") |> Enum.join(" "),
          caption: figure |> Floki.find("figcaption") |> text()
        }
      end)

    observed = %{
      html: html,
      main_text: text(main),
      mailto_links: mailto_links,
      skip_analytics_set: Map.has_key?(response.assigns, :skip_analytics),
      analytics_scripts: analytics_scripts(doc),
      archive_analytics_scripts: conn |> get(~p"/archive") |> parse() |> analytics_scripts(),
      analytics_domain: ElixirDropsWeb.Endpoint.host(),
      title: doc |> Floki.find("head title") |> text(),
      expected_canonical: canonical,
      canonicals: canonicals(doc),
      trailing_slash_canonicals: conn |> get("/sponsors/") |> parse() |> canonicals(),
      sitemap_entries: length(String.split(sitemap, "<loc>#{canonical}</loc>")) - 1,
      footer_sponsors_links:
        doc |> Floki.find(~s(footer a[href="/sponsors"])) |> Enum.map(&text/1),
      figures: figures,
      list_items: main |> Floki.find("li") |> Enum.map(&text/1)
    }

    IO.puts("SPONSORS_OBSERVED " <> Jason.encode!(observed))
  end
end
