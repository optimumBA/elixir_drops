defmodule ElixirDropsWeb.SiteHeaderLive do
  @moduledoc false

  use ElixirDropsWeb, :live_view

  alias ElixirDrops.Notifications
  alias ElixirDropsWeb.NotificationHelpers
  alias ElixirDropsWeb.SearchHelper

  on_mount {ElixirDropsWeb.LiveAcceptance, :default}
  on_mount {ElixirDropsWeb.UserAuth, :assign_current_user}
  on_mount {ElixirDropsWeb.NavbarSearchHook, :navbar_search}
  on_mount {ElixirDropsWeb.LiveHelpers, :assign_notifications}

  @impl Phoenix.LiveView
  def mount(:not_mounted_at_router, %{"current_url" => current_url}, socket) do
    {:ok,
     socket
     |> assign(:current_url, current_url)
     |> assign(:end_of_notifications_timeline?, false)}
  end

  @impl Phoenix.LiveView
  def on_connect(socket) do
    user = socket.assigns.current_user
    if user, do: Notifications.subscribe(user.id)
    super(socket)
  end

  @impl Phoenix.LiveView
  def render(assigns) do
    ~H"""
    <Layouts.site_header
      current_url={@current_url}
      current_user={@current_user}
      end_of_notifications_timeline?={@end_of_notifications_timeline?}
      notification_count={@notification_count}
      notifications={@streams.notifications}
      search_query={@navbar_search_query}
      search_suggestions={@search_suggestions}
      show_suggestions?={@show_suggestions?}
    />
    """
  end

  @impl Phoenix.LiveView
  def handle_event("load_more_notifications", _params, socket),
    do: NotificationHelpers.load_more(socket)

  def handle_event("navbar_search_submit", %{"query" => query}, socket) do
    trimmed_query = String.trim(query)

    SearchHelper.track_search(
      trimmed_query,
      socket,
      SearchHelper.home_search_filters(trimmed_query)
    )

    path = if trimmed_query == "", do: ~p"/", else: ~p"/?q=#{trimmed_query}"

    {:noreply, push_navigate(socket, to: path)}
  end

  @impl Phoenix.LiveView
  def handle_info(
        {:new_notification, notification},
        %{assigns: %{notification_count: count}} = socket
      ) do
    {:noreply,
     socket
     |> assign(:notification_count, count + 1)
     |> stream_insert(:notifications, notification, at: 0)}
  end
end
