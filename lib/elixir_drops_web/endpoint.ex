defmodule ElixirDropsWeb.Endpoint do
  use Phoenix.Endpoint, otp_app: :elixir_drops

  # Let PhoenixTest.Playwright.Case handle sandbox setup automatically

  # The session will be stored in the cookie and signed,
  # this means its contents can be read but not tampered with.
  # Set :encryption_salt if you would also like to encrypt it.
  @session_options [
    store: :cookie,
    key: "_elixir_drops_key",
    signing_salt: "PMzFJID2",
    same_site: "Lax"
  ]

  socket "/live", Phoenix.LiveView.Socket,
    websocket: [connect_info: [:user_agent, session: @session_options]],
    longpoll: [connect_info: [:user_agent, session: @session_options]]

  # Serve at "/" the static files from "priv/static" directory.
  #
  # You should set gzip to true if you are running phx.digest
  # when deploying your static files in production.
  plug Plug.Static,
    at: "/",
    from: :elixir_drops,
    gzip: Application.compile_env(:elixir_drops, :serve_gzip_assets, true),
    only: ElixirDropsWeb.static_paths()

  if Code.ensure_loaded?(Tidewave) do
    plug Tidewave
  end

  # Code reloading can be explicitly enabled under the
  # :code_reloader configuration of your endpoint.
  if code_reloading? do
    socket "/phoenix/live_reload/socket", Phoenix.LiveReloader.Socket
    plug Phoenix.LiveReloader
    plug Phoenix.CodeReloader
    plug Phoenix.Ecto.CheckRepoStatus, otp_app: :elixir_drops
  end

  plug Phoenix.LiveDashboard.RequestLogger,
    param_key: "request_logger",
    cookie_key: "request_logger"

  plug Plug.RequestId

  plug Plug.Telemetry,
    event_prefix: [:phoenix, :endpoint],
    log: {__MODULE__, :log_level, []}

  @type conn :: Plug.Conn.t()

  @spec log_level(conn()) :: false | :info
  def log_level(%{path_info: ["health" | _rest]}), do: false
  def log_level(_conn), do: :info

  # SQL Sandbox for feature tests
  if Application.compile_env(:elixir_drops, :sql_sandbox) do
    plug Phoenix.Ecto.SQL.Sandbox
  end

  plug Plug.Parsers,
    parsers: [:urlencoded, :multipart, :json],
    pass: ["*/*"],
    json_decoder: Phoenix.json_library()

  plug Plug.MethodOverride
  plug :remember_head_request
  plug Plug.Head
  plug Plug.Session, @session_options
  plug ElixirDropsWeb.Plugs.UnroutedPageSession
  plug ElixirDropsWeb.Router

  # Plug.Head normalizes HEAD to GET; keep that distinction for click counting.
  defp remember_head_request(conn, _opts) do
    Plug.Conn.put_private(conn, :head_request, conn.method == "HEAD")
  end
end
