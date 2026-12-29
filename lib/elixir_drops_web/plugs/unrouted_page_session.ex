defmodule ElixirDropsWeb.Plugs.UnroutedPageSession do
  @moduledoc false

  import Plug.Conn

  alias ElixirDropsWeb.Router
  alias ElixirDropsWeb.UserAuth
  alias Phoenix.Controller
  alias Plug.Conn

  @type conn :: Conn.t()

  @spec init(any()) :: any()
  def init(opts), do: opts

  @spec call(conn(), any()) :: conn()
  def call(%{method: "GET"} = conn, _opts) do
    case Phoenix.Router.route_info(Router, conn.method, conn.request_path, conn.host) do
      :error ->
        conn
        |> fetch_session()
        |> Controller.protect_from_forgery()
        |> Controller.put_secure_browser_headers()
        |> UserAuth.fetch_current_user(%{})

      _route ->
        conn
    end
  end

  def call(conn, _opts), do: conn
end
