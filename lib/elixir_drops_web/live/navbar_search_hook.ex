defmodule ElixirDropsWeb.NavbarSearchHook do
  @moduledoc """
  on_mount hook for shared navbar search functionality across LiveViews.

  It also serves the mobile search on the Drop page, bookmarks and the public
  profile. The home page and the own Drops page handle those events themselves.
  """

  use ElixirDropsWeb, :live_view

  alias ElixirDrops.Search
  alias ElixirDropsWeb.BookmarkLive
  alias ElixirDropsWeb.DropLive
  alias ElixirDropsWeb.ProfileLive
  alias ElixirDropsWeb.SearchHelper
  alias ElixirDropsWeb.SiteHeaderLive

  @mobile_search_pages [BookmarkLive.Index, DropLive.Show, ProfileLive.Show, SiteHeaderLive]

  @type hook :: atom()
  @type params :: map()
  @type session :: map()
  @type socket :: Phoenix.LiveView.Socket.t()

  # Runs on the dead render and, under :resume, is reused on the connected render
  # (the hook does not re-run on a warm connect). So it must load plainly — no
  # connected?/1 guard, no placeholder — otherwise the placeholder would stick on a
  # resumed connect. See ElixirDropsWeb.LiveHelpers for the same pattern.
  @spec on_mount(hook(), params(), session(), socket()) :: {:cont, socket()}
  def on_mount(:navbar_search, _params, _session, socket) do
    user_id =
      if socket.assigns.current_user do
        socket.assigns.current_user.id
      end

    {:cont,
     socket
     |> SearchHelper.initialize_search_assigns(user_id)
     |> assign(:navbar_search_query, "")
     |> assign(:search_suggestions, [])
     |> assign(:show_suggestions?, false)
     |> attach_hook(:navbar_search_events, :handle_event, &handle_navbar_search_events/3)}
  end

  defp handle_navbar_search_events("focus_navbar_search", _params, socket) do
    {:noreply, updated_socket} =
      SearchHelper.handle_focus_search_input(socket, :search_suggestions)

    {:halt, updated_socket}
  end

  defp handle_navbar_search_events("blur_navbar_search", _params, socket) do
    {:halt, assign(socket, :show_suggestions?, false)}
  end

  defp handle_navbar_search_events("load_navbar_suggestions", %{"query" => query}, socket)
       when is_binary(query) do
    {:halt,
     socket
     |> assign(:navbar_search_query, query)
     |> assign_typed_suggestions(query)}
  end

  defp handle_navbar_search_events("load_navbar_suggestions", _params, socket) do
    {:halt, socket}
  end

  defp handle_navbar_search_events("navbar_search_submit", _params, socket) do
    # Let the LiveView handle its own navbar_search_submit logic
    {:cont, socket}
  end

  defp handle_navbar_search_events("delete_navbar_search_history", %{"id" => history_id}, socket) do
    {:noreply, updated_socket} =
      SearchHelper.handle_delete_search_history(history_id, socket, :search_suggestions)

    {:halt, updated_socket}
  end

  defp handle_navbar_search_events("delete_navbar_search_history", _params, socket) do
    {:halt, socket}
  end

  defp handle_navbar_search_events(event, params, %{view: view} = socket)
       when view in @mobile_search_pages do
    handle_mobile_search_events(event, params, socket)
  end

  defp handle_navbar_search_events(_event, _params, socket) do
    {:cont, socket}
  end

  defp handle_mobile_search_events("focus_search_input", _params, socket) do
    {:noreply, updated_socket} =
      SearchHelper.handle_focus_search_input(socket, :search_suggestions)

    {:halt, updated_socket}
  end

  defp handle_mobile_search_events("load_suggestions", %{"query" => query}, socket)
       when is_binary(query) do
    {:halt, assign_typed_suggestions(socket, query)}
  end

  defp handle_mobile_search_events(event, _params, socket)
       when event in ["blur_search_input", "close_search_overlay"] do
    {:halt, assign(socket, :show_suggestions?, false)}
  end

  defp handle_mobile_search_events("clear_search", _params, socket) do
    {:halt,
     socket
     |> assign(:navbar_search_query, "")
     |> assign(:search_suggestions, [])
     |> assign(:show_suggestions?, false)}
  end

  defp handle_mobile_search_events("delete_search_history", %{"id" => history_id}, socket) do
    {:noreply, updated_socket} =
      SearchHelper.handle_delete_search_history(history_id, socket, :search_suggestions)

    {:halt, updated_socket}
  end

  defp handle_mobile_search_events("search_submit", %{"query" => query}, socket) do
    trimmed_query =
      query
      |> to_string()
      |> String.trim()

    # The filters of the home search, so the recorded result count matches it
    SearchHelper.track_search(
      trimmed_query,
      socket,
      SearchHelper.home_search_filters(trimmed_query)
    )

    path = if trimmed_query == "", do: ~p"/", else: ~p"/?q=#{trimmed_query}"

    {:halt, push_navigate(socket, to: path)}
  end

  defp handle_mobile_search_events(_event, _params, socket) do
    {:cont, socket}
  end

  # Helper functions
  defp assign_typed_suggestions(socket, query) do
    trimmed_query = String.trim(query)
    suggestions = get_navbar_suggestions(trimmed_query, socket.assigns.current_user)
    show_suggestions? = String.length(trimmed_query) >= 2 && suggestions != []

    socket
    |> assign(:search_suggestions, suggestions)
    |> assign(:show_suggestions?, show_suggestions?)
  end

  defp get_navbar_suggestions(query, _user) when byte_size(query) < 2, do: []

  defp get_navbar_suggestions(query, %{id: user_id}) do
    Search.get_search_suggestions(user_id, query)
  end

  defp get_navbar_suggestions(query, nil) do
    Search.get_popular_search_suggestions(query, 5)
  end
end
