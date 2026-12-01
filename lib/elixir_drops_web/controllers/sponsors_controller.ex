defmodule ElixirDropsWeb.SponsorsController do
  use ElixirDropsWeb, :controller

  @sponsors_description "Where sponsorship formats appear on ElixirDrops, how sponsored units are labelled, and how to inquire."

  @type conn :: Plug.Conn.t()
  @type params :: map()

  @spec index(conn(), params()) :: conn()
  def index(conn, _params) do
    sponsors_url = url(~p"/sponsors")

    conn
    |> assign(:page_title, "Sponsorship | ElixirDrops")
    |> assign(:seo_attributes, %{
      canonical_url: sponsors_url,
      description: @sponsors_description,
      title: "Sponsorship | ElixirDrops",
      type: "website",
      url: sponsors_url
    })
    |> assign(:skip_analytics, true)
    |> render(:index)
  end
end
