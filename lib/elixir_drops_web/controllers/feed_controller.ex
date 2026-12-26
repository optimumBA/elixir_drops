defmodule ElixirDropsWeb.FeedController do
  use ElixirDropsWeb, :controller

  alias ElixirDrops.Drops

  @channel_title "ElixirDrops"
  @channel_description "Short, focused tips for Elixir, Phoenix and OTP, with code examples and explanations."
  @feed_limit 50
  @excerpt_max_length 300

  @type conn :: Plug.Conn.t()
  @type params :: map()

  @spec index(conn(), params()) :: conn()
  def index(conn, _params) do
    drops = Drops.list_drops(%{}, @feed_limit)
    xml = build_rss(drops)

    conn
    |> put_resp_content_type("application/rss+xml")
    |> send_resp(200, xml)
  end

  @spec redirect_to_feed(conn(), params()) :: conn()
  def redirect_to_feed(conn, _params) do
    conn
    |> put_status(:moved_permanently)
    |> redirect(to: ~p"/feed.xml")
  end

  defp build_rss(drops) do
    items_xml = Enum.map_join(drops, "\n", &build_item/1)

    """
    <?xml version="1.0" encoding="UTF-8"?>
    <rss version="2.0">
      <channel>
        <title>#{escape_xml(@channel_title)}</title>
        <link>#{escape_xml(url(~p"/"))}</link>
        <description>#{escape_xml(@channel_description)}</description>
    #{items_xml}
      </channel>
    </rss>
    """
  end

  defp build_item(drop) do
    item_url = url(~p"/d/#{drop.short_id}")
    description = excerpt(drop.body)
    pub_date = format_rfc822_utc(drop.inserted_at)

    """
        <item>
          <title>#{escape_xml(drop.title)}</title>
          <link>#{escape_xml(item_url)}</link>
          <guid>#{escape_xml(item_url)}</guid>
          <description>#{escape_xml(description)}</description>
          <pubDate>#{pub_date}</pubDate>
        </item>
    """
  end

  defp excerpt(body) do
    plain = strip_markdown(body)

    if String.length(plain) > @excerpt_max_length do
      String.slice(plain, 0, @excerpt_max_length - 3) <> "..."
    else
      plain
    end
  end

  defp strip_markdown(nil), do: ""

  defp strip_markdown(markdown) do
    markdown
    |> String.replace(~r/```[\s\S]*?```/, " ")
    |> String.replace(~r/!\[([^\]]*)\]\([^\)]+\)/, "")
    |> String.replace(~r/\[([^\]]+)\]\([^\)]+\)/, "\\1")
    |> String.replace(~r/`([^`]+)`/, "\\1")
    |> String.replace(~r/(\*\*|__)(.*?)\1/, "\\2")
    |> String.replace(~r/(?<!\w)\*([^\*]+)\*(?!\w)/, "\\1")
    |> String.replace(~r/(?<!\w)_([^_]+)_(?!\w)/, "\\1")
    |> String.replace("~~", "")
    |> String.replace(~r/^\s{0,3}#+\s+/m, "")
    |> String.replace(~r/\s+/, " ")
    |> String.trim()
  end

  defp format_rfc822_utc(datetime) do
    Calendar.strftime(datetime, "%a, %d %b %Y %H:%M:%S +0000")
  end

  defp escape_xml(string) do
    string
    |> String.replace("&", "&amp;")
    |> String.replace("<", "&lt;")
    |> String.replace(">", "&gt;")
    |> String.replace("\"", "&quot;")
    |> String.replace("'", "&apos;")
  end
end
