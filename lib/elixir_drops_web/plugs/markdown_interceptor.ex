defmodule ElixirDropsWeb.Plugs.MarkdownInterceptor do
  @moduledoc """
  Serves the Markdown representations that routes alone cannot express.

  Handles the `/d/:short_id.md` extension, which Phoenix does not support in
  dynamic route parameters, and `Accept` negotiation between HTML and Markdown on
  `/`, `/archive` and `/d/:short_id/:slug`. A Markdown request for a Drop without
  its current slug is redirected like an HTML one. All other requests pass through
  unchanged.
  """

  import Plug.Conn

  alias ElixirDrops.Drops
  alias ElixirDropsWeb.MarkdownController
  alias ElixirDropsWeb.Plugs.CanonicalDropSlug
  alias Phoenix.Controller
  alias Plug.Conn

  @type conn :: Conn.t()

  @spec init(any()) :: any()
  def init(opts), do: opts

  @spec call(conn(), any()) :: conn()
  def call(%{path_info: ["d" | drop_path]} = conn, _opts), do: maybe_handle_drop(conn, drop_path)

  def call(%{path_info: []} = conn, _opts),
    do: maybe_negotiate(conn, &MarkdownController.index(&1, %{}))

  def call(%{path_info: ["archive"]} = conn, _opts),
    do: maybe_negotiate(conn, &MarkdownController.archive(&1, %{}))

  # Pass through all other requests unchanged
  def call(conn, _opts), do: conn

  # Binary pattern match for exactly 8 chars + ".md"
  defp maybe_handle_drop(conn, [<<short_id::binary-size(8), ".md">>]) do
    conn
    |> put_resp_content_type("text/markdown")
    |> MarkdownController.show(%{"short_id" => short_id})
    |> halt()
  end

  defp maybe_handle_drop(conn, [short_id]),
    do: maybe_negotiate(conn, &serve_drop(&1, short_id))

  defp maybe_handle_drop(conn, [_id, "code_snippet"]), do: conn

  defp maybe_handle_drop(conn, [short_id, _slug]),
    do: maybe_negotiate(conn, &serve_drop(&1, short_id))

  defp maybe_handle_drop(conn, _path), do: conn

  # The redirect is decided from the database, not the Markdown cache, so that a
  # cached slug can never send a client to an outdated address permanently.
  # An unknown Drop gets the same 404 as its `.md` URL.
  defp serve_drop(conn, short_id) do
    case Drops.get_drop_by_short_id(short_id) do
      nil ->
        show_drop(conn, short_id)

      %{slug: slug} ->
        case CanonicalDropSlug.maybe_redirect(conn, short_id, slug) do
          %{halted: true} = redirected -> redirected
          canonical -> show_drop(canonical, short_id)
        end
    end
  end

  defp show_drop(conn, short_id), do: MarkdownController.show(conn, %{"short_id" => short_id})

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
