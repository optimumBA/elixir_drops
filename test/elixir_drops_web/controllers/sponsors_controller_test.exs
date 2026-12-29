defmodule ElixirDropsWeb.SponsorsControllerTest do
  use ElixirDropsWeb.ConnCase, async: true

  @analytics_script ~s(head script[src="https://plausible.io/js/script.outbound-links.js"])

  setup %{conn: conn} do
    conn = get(conn, ~p"/sponsors")
    html = html_response(conn, 200)

    %{conn: conn, document: Floki.parse_document!(html), html: html}
  end

  defp text(document, selector) do
    document
    |> Floki.find(selector)
    |> Floki.text(sep: " ")
    |> String.split()
    |> Enum.join(" ")
  end

  test "offers the sponsor inquiry email", %{document: document} do
    assert text(document, ~s(main a[href="mailto:almir@optimum.ba"])) == "almir@optimum.ba"
  end

  test "states the sidebar limit without publishing prices", %{document: document, html: html} do
    main = text(document, "main")

    assert main =~ "rotating Drop sidebar"
    assert main =~ "up to 4 sponsors"
    refute html =~ "$200"
    refute html =~ "$500"
    refute html =~ "$"
  end

  test "drops the Sponsor Link diagram and the X inquiry", %{html: html} do
    refute html =~ "Sponsor Link"
    refute html =~ "x.com/optimumBA"
    refute html =~ "Start an inquiry on X"
  end

  test "runs analytics like other public pages", %{conn: conn, document: document} do
    refute Map.has_key?(conn.assigns, :skip_analytics)

    assert Floki.attribute(document, @analytics_script, "data-domain") == [
             ElixirDropsWeb.Endpoint.host()
           ]
  end

  test "keeps the canonical link and the footer Sponsorship link", %{document: document} do
    assert Floki.attribute(document, ~s(link[rel="canonical"]), "href") == [url(~p"/sponsors")]
    assert text(document, ~s(footer a[href="/sponsors"])) == "Sponsorship"
  end
end
