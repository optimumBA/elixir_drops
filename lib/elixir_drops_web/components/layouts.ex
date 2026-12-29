defmodule ElixirDropsWeb.Layouts do
  @moduledoc """
  This module holds different layouts used by your application.

  See the `layouts` directory for all templates available.
  The "root" layout is a skeleton rendered as part of the
  application router. The "app" layout is set as the default
  layout on both `use ElixirDropsWeb, :controller` and
  `use ElixirDropsWeb, :live_view`.
  """
  use ElixirDropsWeb, :html

  alias ElixirDrops.Accounts.User
  alias ElixirDropsWeb.DropComponents
  alias ElixirDropsWeb.SiteHeaderLive

  @type assigns :: map()
  @type conn :: Plug.Conn.t()
  @type path :: String.t()
  @type rendered :: Phoenix.LiveView.Rendered.t()

  # Embed all files in layouts/* within this module.
  # The default root.html.heex file contains the HTML
  # skeleton of your application, namely HTML headers
  # and other static content.
  embed_templates "layouts/*"

  @doc """
  Renders your app layout.

  This function is typically invoked from every template,
  and it often contains your application menu, sidebar,
  or similar.

  ## Examples

      <Layouts.app flash={@flash}>
        <h1>Content</h1>
      </Layouts.app>

  """

  attr :flash, :map, required: true, doc: "the map of flash messages"

  attr :current_scope, :map,
    default: nil,
    doc: "the current [scope](https://hexdocs.pm/phoenix/scopes.html)"

  attr :conn, Plug.Conn, default: nil
  attr :socket, Phoenix.LiveView.Socket, default: nil
  attr :current_url, :string, default: "/"
  attr :current_user, User, default: nil
  attr :end_of_notifications_timeline?, :boolean, default: false
  attr :live_action, :atom, default: nil
  attr :mobile_search_query, :string, default: nil
  attr :mobile_search_suggestions, :list, default: nil
  attr :mobile_show_suggestions?, :boolean, default: nil
  attr :notification_count, :integer, default: 0
  attr :notifications, :any, default: []
  attr :search_query, :string, default: ""
  attr :search_suggestions, :list, default: []
  attr :show_suggestions?, :boolean, default: false

  slot :inner_block, required: true

  @spec app(assigns()) :: rendered()
  def app(assigns) do
    ~H"""
    <main class="min-h-[100vh] w-full">
      <div class="h-full">
        <.flash_group flash={@flash} />
        <%= cond do %>
          <% @socket -> %>
            <.site_header
              current_url={@current_url}
              current_user={@current_user}
              end_of_notifications_timeline?={@end_of_notifications_timeline?}
              live_action={@live_action}
              mobile_search_query={@mobile_search_query}
              mobile_search_suggestions={@mobile_search_suggestions}
              mobile_show_suggestions?={@mobile_show_suggestions?}
              notification_count={@notification_count}
              notifications={@notifications}
              search_query={@search_query}
              search_suggestions={@search_suggestions}
              show_suggestions?={@show_suggestions?}
            />
          <% session_fetched?(@conn) -> %>
            {live_render(header_conn(@conn), SiteHeaderLive,
              session: %{"current_url" => return_path(@conn)}
            )}
          <% true -> %>
            <.site_header
              current_url={if @conn, do: return_path(@conn), else: @current_url}
              live?={false}
            />
        <% end %>
        <div id="main-page-body">
          {render_slot(@inner_block)}
        </div>
      </div>
    </main>
    <footer class="border-t border-gray-200 py-6">
      <div class="site-column">
        <.link href={~p"/sponsors"} class="text-sm font-medium text-[#656565] hover:text-[#5947F1]">
          Sponsorship
        </.link>
      </div>
    </footer>
    """
  end

  attr :current_url, :string, required: true
  attr :current_user, User, default: nil
  attr :end_of_notifications_timeline?, :boolean, default: false
  attr :live?, :boolean, default: true
  attr :live_action, :atom, default: nil
  attr :mobile_search_query, :string, default: nil
  attr :mobile_search_suggestions, :list, default: nil
  attr :mobile_show_suggestions?, :boolean, default: nil
  attr :notification_count, :integer, default: 0
  attr :notifications, :any, default: []
  attr :search_query, :string, default: ""
  attr :search_suggestions, :list, default: []
  attr :show_suggestions?, :boolean, default: false

  @spec site_header(assigns()) :: rendered()
  def site_header(assigns) do
    ~H"""
    <DropComponents.notification_component
      :if={@live?}
      end_of_notifications_timeline?={@end_of_notifications_timeline?}
      notifications={@notifications}
      notification_count={@notification_count}
    />
    <DropComponents.navbar
      current_url={@current_url}
      current_user={@current_user}
      live?={@live?}
      live_action={@live_action}
      notification_count={@notification_count}
      search_query={@search_query}
      search_suggestions={@search_suggestions}
      show_suggestions?={@show_suggestions?}
    />
    <DropComponents.signin_popup_message />
    <DropComponents.search_overlay_mobile
      current_user={@current_user}
      live?={@live?}
      search_query={@mobile_search_query || @search_query}
      search_suggestions={@mobile_search_suggestions || @search_suggestions}
      show_suggestions?={
        if is_nil(@mobile_show_suggestions?),
          do: @show_suggestions?,
          else: @mobile_show_suggestions?
      }
    />
    <DropComponents.create_drop_button_mobile
      :if={@live_action not in [:new, :edit]}
      current_user={@current_user}
    />
    """
  end

  @spec return_path(conn() | nil) :: path()
  def return_path(%Plug.Conn{method: "GET"} = conn), do: Phoenix.Controller.current_path(conn)
  def return_path(_conn), do: "/"

  defp session_fetched?(%Plug.Conn{private: %{plug_session_fetch: :done}}), do: true
  defp session_fetched?(_conn), do: false

  defp header_conn(conn) do
    %{
      conn
      | private: Map.delete(conn.private, :phoenix_live_view),
        req_cookies: header_cookies(conn)
    }
  end

  defp header_cookies(%{status: 404, req_cookies: cookies}),
    do: Map.delete(cookies, "__phoenix_reload_status__")

  defp header_cookies(%{req_cookies: cookies}), do: cookies

  @doc """
  Shows the flash group with standard titles and content.

  ## Examples

      <.flash_group flash={@flash} />
  """
  attr :flash, :map, required: true, doc: "the map of flash messages"
  attr :id, :string, default: "flash-group", doc: "the optional id of flash container"

  @spec flash_group(assigns()) :: rendered()
  def flash_group(assigns) do
    ~H"""
    <div id={@id}>
      <.flash kind={:info} title={gettext("Success")} flash={@flash} />
      <.flash kind={:error} title={gettext("Error")} flash={@flash} />
      <.flash
        id="client-error"
        phx-no-format
        kind={:error}
        title={gettext("Connection lost")}
        phx-disconnected={show(".phx-client-error #client-error")}
        phx-connected={hide("#client-error")}
        hidden
      >
        {gettext("Reconnecting. If you just saved something, check that it saved before trying again.")}
        <.icon name="hero-arrow-path" class="ml-1 h-3 w-3 animate-spin" />
      </.flash>

      <.flash
        id="server-error"
        phx-no-format
        kind={:error}
        title={gettext("Server error")}
        phx-disconnected={show(".phx-server-error #server-error")}
        phx-connected={hide("#server-error")}
        hidden
      >
        {gettext("Reconnecting to the server. If you just saved something, check that it saved before trying again.")}
        <.icon name="hero-arrow-path" class="ml-1 h-3 w-3 animate-spin" />
      </.flash>
    </div>
    """
  end
end
