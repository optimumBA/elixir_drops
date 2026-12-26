defmodule ElixirDrops.SitemapTags do
  @moduledoc """
  The topic pages the sitemap lists: one for each tag of the published Drops.
  """

  use Phoenix.VerifiedRoutes,
    endpoint: ElixirDropsWeb.Endpoint,
    router: ElixirDropsWeb.Router,
    statics: []

  alias ElixirDrops.Drops

  @type topic_url :: String.t()

  @spec topic_urls() :: [topic_url()]
  def topic_urls, do: Enum.map(Drops.list_published_tags(), &url(~p"/tags/#{&1}"))
end
