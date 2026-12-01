defmodule ElixirdropsSponsorsPage20261121.PageTest do
  use ElixirDropsWeb.ConnCase, async: false

  import ElixirDrops.AccountsFixtures
  import ElixirDrops.DropsFixtures
  import Phoenix.LiveViewTest

  alias ElixirDrops.Drops.Drop

  defp text(node), do: node |> Floki.text(sep: " ") |> String.split() |> Enum.join(" ")

  defp attr(attrs, name) do
    case List.keyfind(attrs, name, 0) do
      {_name, value} -> value
      nil -> nil
    end
  end

  defp parse(html), do: Floki.parse_document!(html)

  # Every anchor with its ancestor trail (nearest first) as {tag, attrs} pairs.
  defp anchors(html), do: html |> parse() |> walk([])

  defp walk(nodes, trail) when is_list(nodes), do: Enum.flat_map(nodes, &walk(&1, trail))

  defp walk({tag, attrs, children} = node, trail) when is_binary(tag) do
    here = {tag, attrs}

    own =
      if tag == "a",
        do: [%{attrs: attrs, href: attr(attrs, "href"), text: text(node), trail: [here | trail]}],
        else: []

    own ++ walk(children, [here | trail])
  end

  defp walk(_other, _trail), do: []

  defp hidden?({_tag, attrs}) do
    classes =
      (attr(attrs, "class") || "")
      |> String.split()
      |> Enum.map(&(&1 |> String.split(":") |> List.last()))

    attr(attrs, "hidden") != nil or attr(attrs, "aria-hidden") == "true" or
      Enum.any?(classes, &(&1 in ["hidden", "sr-only", "invisible"]))
  end

  defp assert_footer_link(html, label) do
    links = Enum.filter(anchors(html), &(&1.href == "/sponsors"))

    footer_links =
      Enum.filter(links, fn a -> Enum.any?(a.trail, fn {tag, _} -> tag == "footer" end) end)

    case footer_links do
      [link] ->
        assert link.text == "Sponsorship", "#{label}: footer link text is #{inspect(link.text)}"
        refute Enum.any?(link.trail, &hidden?/1), "#{label}: Sponsorship footer link is hidden"

        refute Enum.any?(link.trail, fn {tag, _} -> tag in ["header", "nav"] end),
               "#{label}: Sponsorship link is inside the header or nav"

        for name <- ["phx-click", "data-phx-link", "target", "download"] do
          assert attr(link.attrs, name) == nil, "#{label}: Sponsorship link has #{name}"
        end

      other ->
        flunk("#{label}: expected exactly one footer link to /sponsors, got #{length(other)}")
    end
  end

  defp page_html(conn, path), do: html_response(get(conn, path), 200)

  # Page copy: visible text, link targets, title and meta content.
  defp page_copy(html) do
    doc = html |> parse() |> Floki.filter_out("script") |> Floki.filter_out("style")
    hrefs = doc |> Floki.attribute("a", "href") |> Enum.join(" ")
    metas = doc |> Floki.attribute("meta", "content") |> Enum.join(" ")
    body = doc |> Floki.find("body") |> text()
    title = doc |> Floki.find("title") |> text()
    Enum.join([title, metas, body, hrefs], " ")
  end

  # The product contact is the account the site already publishes as twitter:site.
  defp contact_handle(conn) do
    doc = conn |> page_html(~p"/") |> parse()
    [content] = Floki.attribute(doc, ~s(meta[name="twitter:site"]), "content")
    content |> String.trim_leading("@") |> String.downcase()
  end

  defp contact?(href, handle) do
    uri = URI.parse(href)
    uri.scheme == "https" and String.downcase(String.trim(uri.path || "", "/")) == handle
  end

  test "public pages render one visible Sponsorship footer link", %{conn: conn} do
    user = user_fixture()
    drop = drop_fixture(%Drop{}, user, %{title: "Footer link drop"})

    for {label, path} <- [
          {"homepage", ~p"/"},
          {"archive", ~p"/archive"},
          {"Drop page", ~p"/d/#{drop.short_id}"},
          {"sponsors page", "/sponsors"}
        ] do
      assert_footer_link(page_html(conn, path), "#{label} initial HTML")
    end

    {:ok, _view, html} = live(conn, ~p"/")
    assert_footer_link(html, "homepage connected render")

    {:ok, _view, html} = live(conn, ~p"/d/#{drop.short_id}")
    assert_footer_link(html, "Drop page connected render")
  end

  test "sponsors page copy is complete and free of private commercial details", %{conn: conn} do
    html = page_html(conn, "/sponsors")
    doc = parse(html)
    main = Floki.find(doc, "main")
    main_text = text(main)

    assert length(Floki.find(main, "h1")) == 1, "expected exactly one h1"

    # Three labelled diagrams, one per format.
    figures = Floki.find(main, "figure")
    assert length(figures) >= 3, "expected at least 3 figures, got #{length(figures)}"

    for figure <- figures do
      assert text(Floki.find(figure, "figcaption")) != "", "figure without a caption"

      labels = Floki.attribute(figure, ~s([role="img"]), "aria-label")
      assert Enum.any?(labels, &(String.trim(&1) != "")), "figure without a labelled diagram"
    end

    for {name, pattern} <- [
          {"Sponsor Link", ~r/sponsor link/i},
          {"detail banner", ~r/banner/i},
          {"desktop sidebar", ~r/sidebar/i}
        ] do
      assert Enum.any?(figures, &Regex.match?(pattern, text(Floki.find(&1, "figcaption")))),
             "no figure caption names the #{name}"
    end

    # Width visibility is described, availability is not promised.
    assert main_text =~ ~r/desktop|wide/i, "no desktop/wide visibility wording"
    assert main_text =~ ~r/mobile|narrow|small/i, "no mobile/narrow visibility wording"
    assert main_text =~ ~r/label+ed/i, "ads are not described as labelled"
    assert main_text =~ ~r/independent/i, "editorial independence is not stated"
    assert main_text =~ ~r/inquiry/i, "no inquiry wording"

    # Exactly one external link in the page body: the inquiry link to the product contact.
    handle = contact_handle(conn)

    external =
      main
      |> Floki.attribute("a", "href")
      |> Enum.filter(&String.starts_with?(&1, "http"))

    assert [contact] = external, "expected exactly one external link, got #{inspect(external)}"
    assert contact?(contact, handle), "external link #{contact} is not the account #{handle}"

    inquiry = Floki.find(main, ~s(a[href="#{contact}"]))
    assert text(inquiry) != "", "inquiry link has no visible text"
    refute Enum.any?(Floki.attribute(doc, "a", "href"), &String.contains?(&1, "/go/"))

    # Protections sit beside the inquiry link, in the innermost section holding it.
    sections =
      main
      |> Floki.find("section")
      |> Enum.filter(&(Floki.find(&1, ~s(a[href="#{contact}"])) != []))

    assert sections != [], "inquiry link is not inside a section"
    near = sections |> List.last() |> text()
    assert near =~ ~r/visitor/i, "visitor protections are not beside the inquiry link"
    assert near =~ ~r/label+ed/i, "labelled-ads protection is not beside the inquiry link"
    assert near =~ ~r/independent/i, "editorial independence is not beside the inquiry link"

    # Private commercial details in the page copy.
    copy = page_copy(html)
    refute main_text =~ ~r/\d/, "page copy contains digits: #{main_text}"
    refute copy =~ ~r/[$€£]/, "page copy contains a currency symbol"
    refute copy =~ ~r/%|discount|utm_/i
    refute copy =~ ~r/appsignal|dnsimple/i, "page copy names a current sponsor"
    refute copy =~ ~r/exclusiv|guarante|sold out|always available|limited spots/i

    # The complete response body, scripts and attributes included, names no analytics vendor.
    refute html =~ ~r/plausible|cloudflare|dashboard/i,
           "sponsors page HTML names an analytics vendor or dashboard"

    # Every other page keeps its analytics script.
    assert page_html(conn, ~p"/") =~ "plausible.io"
  end

  test "sponsors page has one canonical route and sitemap discovery", %{conn: conn} do
    html = page_html(conn, "/sponsors")
    doc = parse(html)
    canonical = ElixirDropsWeb.Endpoint.url() <> "/sponsors"

    assert doc |> Floki.find("title") |> text() =~ ~r/sponsor/i

    [description] = Floki.attribute(doc, ~s(meta[name="description"]), "content")
    assert description =~ ~r/sponsor/i
    refute description =~ ~r/\d|[$€£%]/

    [home_description] =
      conn |> page_html(~p"/") |> parse() |> Floki.attribute(~s(meta[name="description"]), "content")

    refute description == home_description, "description is the site default"

    assert Floki.attribute(doc, ~s(link[rel="canonical"]), "href") == [canonical]
    refute Floki.attribute(doc, ~s(meta[name="robots"]), "content") |> Enum.join(" ") =~ "noindex"

    assert page_html(conn, "/sponsors/") |> parse() |> Floki.attribute(~s(link[rel="canonical"]), "href") ==
             [canonical]

    {:ok, path} = ElixirDrops.Sitemap.generate_full()
    sitemap = File.read!(path)
    assert length(String.split(sitemap, "<loc>#{canonical}</loc>")) == 2
    refute sitemap =~ ~r/plausible|cloudflare|[$€£]|discount/i
  end
end
