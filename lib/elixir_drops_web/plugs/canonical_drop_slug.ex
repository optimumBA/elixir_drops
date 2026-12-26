defmodule ElixirDropsWeb.Plugs.CanonicalDropSlug do
  @moduledoc """
  Permanently redirects a Drop request to `/d/:short_id/:slug` unless it already
  uses the stored slug. Drops are looked up by their immutable short ID only.
  """

  use ElixirDropsWeb, :verified_routes

  import Plug.Conn

  alias ElixirDrops.Drops
  alias ElixirDrops.Drops.Drop
  alias Plug.Conn

  @type conn :: Conn.t()
  @type text :: String.t()

  @spec init(any()) :: any()
  def init(opts), do: opts

  @spec call(conn(), any()) :: conn()
  def call(%{path_params: %{"short_id" => short_id}} = conn, _opts) do
    case Drops.get_drop_by_short_id(short_id) do
      nil -> raise Ecto.NoResultsError, queryable: Drop
      %Drop{slug: slug} -> maybe_redirect(conn, short_id, slug)
    end
  end

  @doc """
  Passes the request through when its path carries `slug`, and otherwise answers
  with a 301 to the Drop's canonical path, keeping the query string.
  """
  @spec maybe_redirect(conn(), text(), text()) :: conn()
  def maybe_redirect(%{path_params: %{"slug" => slug}} = conn, _short_id, slug), do: conn

  def maybe_redirect(conn, short_id, slug) do
    location = ~p"/d/#{short_id}/#{slug}" <> query_suffix(conn.query_string)

    conn
    |> put_resp_header("location", location)
    |> send_resp(:moved_permanently, "")
    |> halt()
  end

  defp query_suffix(""), do: ""
  defp query_suffix(query), do: "?" <> query
end
