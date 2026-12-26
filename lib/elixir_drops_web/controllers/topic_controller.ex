defmodule ElixirDropsWeb.TopicController do
  use ElixirDropsWeb, :controller

  alias ElixirDrops.Drops
  alias ElixirDrops.Drops.Drop
  alias ElixirDrops.DropTags

  @type conn :: Plug.Conn.t()
  @type params :: map()

  @spec show(conn(), params()) :: conn()
  def show(conn, %{"tag" => tag}) do
    topic_url = url(~p"/tags/#{tag}")
    title = "#{tag} drops | ElixirDrops"

    conn
    |> assign(:page_title, title)
    |> assign(:seo_attributes, %{
      canonical_url: topic_url,
      description:
        "Practical Elixir, Phoenix and OTP tips about #{tag}, published on ElixirDrops.",
      title: title,
      type: "website",
      url: topic_url
    })
    |> render(:show, drops: fetch_topic_drops!(tag), tag: tag)
  end

  # A topic exists only while a published Drop carries it. A path that cannot be
  # a tag is not looked up at all.
  defp fetch_topic_drops!(tag) do
    with true <- DropTags.valid?(tag),
         [_drop | _drops] = drops <- Drops.list_published_drops_by_tag(tag) do
      drops
    else
      _no_topic -> raise Ecto.NoResultsError, queryable: Drop
    end
  end
end
