defmodule ElixirDropsWeb.Plugs.MarkdownInterceptor do
  @moduledoc """
  Serves the Markdown representations that routes alone cannot express.

  Handles the `/d/:short_id.md` extension, which Phoenix does not support in
  dynamic route parameters, and `Accept` negotiation between HTML and Markdown on
  `/`, `/archive` and `/d/:short_id`. All other requests pass through unchanged.
  """

  import Plug.Conn

  alias ElixirDropsWeb.MarkdownController
  alias Phoenix.Controller
  alias Plug.Conn

  @type conn :: Conn.t()

  @spec init(any()) :: any()
  def init(opts), do: opts

  @spec call(conn(), any()) :: conn()
  def call(conn, _opts) do
    case conn.path_info do
      ["d", <<short_id::binary-size(8), ".md">>] ->
        # Binary pattern match for exactly 8 chars + ".md"
        conn
        |> put_resp_content_type("text/markdown")
        |> MarkdownController.show(%{"short_id" => short_id})
        |> halt()

      [] ->
        maybe_negotiate(conn, &MarkdownController.index(&1, %{}))

      ["archive"] ->
        maybe_negotiate(conn, &MarkdownController.archive(&1, %{}))

      ["d", short_id] ->
        maybe_negotiate(conn, &MarkdownController.show(&1, %{"short_id" => short_id}))

      _path ->
        # Pass through all other requests unchanged
        conn
    end
  end

  # HTML comes first, so it also answers `*/*` and requests without a preference.
  defp maybe_negotiate(conn, serve_markdown) do
    conn =
      conn
      |> put_resp_header("vary", "Accept")
      |> Controller.accepts(["html", "markdown"])

    case Controller.get_format(conn) do
      "html" ->
        conn

      "markdown" ->
        conn
        |> serve_markdown.()
        |> halt()
    end
  end
end
