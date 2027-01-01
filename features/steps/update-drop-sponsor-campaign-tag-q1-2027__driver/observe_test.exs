defmodule UpdateDropSponsorCampaignTag.ObserveTest do
  use ElixirDropsWeb.ConnCase, async: false

  import ElixirDrops.AccountsFixtures
  import ElixirDrops.DropsFixtures
  import Phoenix.LiveViewTest

  alias ElixirDrops.Drops.Drop
  alias ElixirDrops.Repo
  alias ElixirDrops.Sponsors.SponsorEvent

  defp redirect_response(conn, path) do
    response = get(conn, path)
    %{status: response.status, location: get_resp_header(response, "location")}
  end

  test "observes the sponsor redirects and the Drop page", %{conn: conn} do
    paths = ["/go/appsignal/drop-banner", "/go/appsignal/drop-sidebar"]
    redirects = Map.new(paths, &{&1, redirect_response(conn, &1)})
    Repo.delete_all(SponsorEvent)

    drop = drop_fixture(%Drop{}, user_fixture())
    {:ok, view, _html} = live(conn, ~p"/d/#{drop.short_id}/#{drop.slug}")
    page = render(view)
    document = Floki.parse_document!(page)
    links = document |> Floki.find("a") |> Floki.attribute("href")

    placements =
      Map.new(["#appsignal-drop-banner", "#appsignal-drop-sidebar"], fn selector ->
        element = Floki.find(document, selector)
        text = element |> Floki.text(sep: " ") |> String.split() |> Enum.join(" ")
        {selector, %{href: Floki.attribute(element, "href"), text: text}}
      end)

    render_hook(view, "sponsor_impression", %{
      "drop_id" => drop.short_id,
      "placements" => ["drop-banner", "drop-sidebar"]
    })

    followed =
      for %{href: [href]} <- Map.values(placements),
          do: redirect_response(conn, href).location

    events =
      SponsorEvent
      |> Repo.all()
      |> Enum.map(&"#{&1.kind} #{&1.placement}")

    IO.puts(
      "DROP_CAMPAIGN_OBSERVED " <>
        Jason.encode!(%{
          redirects: redirects,
          links: links,
          followed: followed,
          placements: placements,
          events: events
        })
    )
  end
end
