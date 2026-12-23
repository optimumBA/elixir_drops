defmodule ElixirDropsWeb.UserDropLive.Index do
  use ElixirDropsWeb, :live_view

  alias ElixirDrops.Bookmarks
  alias ElixirDrops.Drops
  alias ElixirDrops.Drops.Drop
  alias ElixirDrops.Notifications
  alias ElixirDropsWeb.DropComponents
  alias ElixirDropsWeb.DropsListHelper
  alias ElixirDropsWeb.NotificationHelpers
  alias ElixirDropsWeb.SearchHelper
  alias ElixirDropsWeb.UserDropLive.FormComponent

  @impl Phoenix.LiveView
  def mount(_params, _session, socket) do
    {:ok,
     socket
     |> stream_configure(:drops, dom_id: &"drop-#{&1.id}")
     |> assign(:batch_size, 15)
     |> assign(:drop_filters, %{user_id: socket.assigns.current_user.id})
     |> assign(:drops_empty?, true)
     |> assign(:end_of_notifications_timeline?, false)
     |> assign(:end_of_timeline?, false)
     |> assign(:loading_more, false)
     |> assign(:page, 1)
     |> assign(:search_query, "")
     |> assign(:viewport_height, nil)
     |> assign(:viewport_width, nil)
     |> SearchHelper.initialize_profile_search_assigns(socket.assigns.current_user.id)}
  end

  @impl Phoenix.LiveView
  def on_connect(socket) do
    user_id = socket.assigns.current_user.id
    Drops.subscribe()
    Notifications.subscribe(user_id)
    super(socket)
  end

  @impl Phoenix.LiveView
  def handle_params(params, _url, socket) do
    search_query = params["q"] || ""

    socket =
      socket
      |> assign(:search_query, search_query)
      |> assign(:searching, search_query != "")
      |> update_search_filters(search_query)
      |> DropsListHelper.assign_drops()

    {:noreply, apply_action(socket, socket.assigns.live_action, params)}
  end

  defp update_search_filters(socket, search_query) do
    current_filters = socket.assigns.drop_filters

    filters =
      if search_query != "" do
        Map.put(current_filters, :search, search_query)
      else
        Map.delete(current_filters, :search)
      end

    assign(socket, :drop_filters, filters)
  end

  @impl Phoenix.LiveView
  def handle_event("load_more_complete", _params, socket) do
    {:noreply, assign(socket, :loading_more, false)}
  end

  def handle_event("load_more_notifications", _params, socket),
    do: NotificationHelpers.load_more(socket)

  def handle_event("search_submit", %{"query" => query}, socket) do
    trimmed_query =
      query
      |> to_string()
      |> String.trim()

    # Track search history and popular searches
    SearchHelper.track_search(trimmed_query, socket, %{
      user_id: socket.assigns.current_user.id,
      search: trimmed_query
    })

    socket =
      socket
      |> assign(:profile_search_suggestions, [])
      |> assign(:search_query, trimmed_query)
      |> assign(:show_profile_suggestions?, false)

    # Stay on profile page with search query
    if trimmed_query != "" do
      {:noreply, push_navigate(socket, to: ~p"/profile?q=#{trimmed_query}")}
    else
      {:noreply, push_navigate(socket, to: ~p"/profile")}
    end
  end

  def handle_event("close_search_overlay", _params, socket) do
    {:noreply, assign(socket, :show_profile_suggestions?, false)}
  end

  def handle_event("clear_search", _params, socket) do
    {:noreply,
     socket
     |> assign(:profile_search_suggestions, [])
     |> assign(:search_query, "")
     |> assign(:show_profile_suggestions?, false)
     |> push_patch(to: ~p"/profile")}
  end

  def handle_event("load_suggestions", %{"query" => query}, socket) when is_binary(query) do
    user_id = socket.assigns.current_user.id
    suggestions = ElixirDrops.Search.get_search_suggestions(user_id, query)

    {:noreply,
     socket
     |> assign(:profile_search_suggestions, suggestions)
     |> assign(:show_profile_suggestions?, suggestions != [])}
  end

  def handle_event("load_suggestions", _params, socket) do
    {:noreply, assign(socket, :show_profile_suggestions?, false)}
  end

  def handle_event("delete_search_history", %{"id" => id}, socket) do
    case ElixirDrops.Search.delete_search_history(id, socket.assigns.current_user.id) do
      {:ok, _search_history} ->
        # Re-fetch suggestions to update the list
        user_id = socket.assigns.current_user.id
        {suggestions, _show_suggestions?} = SearchHelper.get_focus_search_suggestions(user_id)
        {:noreply, assign(socket, :profile_search_suggestions, suggestions)}

      {:error, _reason} ->
        {:noreply, socket}
    end
  end

  def handle_event("blur_search_input", _params, socket) do
    {:noreply, assign(socket, :show_profile_suggestions?, false)}
  end

  def handle_event("focus_search_input", _params, socket) do
    user_id = socket.assigns.current_user.id
    {suggestions, show_suggestions?} = SearchHelper.get_focus_search_suggestions(user_id)

    {:noreply,
     socket
     |> assign(:profile_search_suggestions, suggestions)
     |> assign(:show_profile_suggestions?, show_suggestions?)}
  end

  # Handle navbar search submit - navigate to homepage with search
  def handle_event("navbar_search_submit", %{"query" => query}, socket) do
    trimmed_query = String.trim(query)
    # Track search history and popular searches
    SearchHelper.track_search(
      trimmed_query,
      socket,
      SearchHelper.home_search_filters(trimmed_query)
    )

    socket =
      socket
      |> assign(:navbar_search_query, trimmed_query)
      |> assign(:search_suggestions, [])
      |> assign(:show_suggestions?, false)

    # Navigate to homepage with search query
    if trimmed_query != "" do
      {:noreply, push_navigate(socket, to: ~p"/?q=#{trimmed_query}")}
    else
      {:noreply, push_navigate(socket, to: ~p"/")}
    end
  end

  defp apply_action(socket, :edit, %{"short_id" => short_id}) do
    filters = %{
      short_id: short_id,
      user_id: socket.assigns.current_user.id
    }

    assign_user_drop(socket, filters)
  end

  defp apply_action(socket, :new, _params) do
    socket
    |> assign(:drop, %Drop{})
    |> assign(:page_title, "Create Drop")
  end

  defp apply_action(socket, :index, _params) do
    socket
    |> assign(:drop, nil)
    |> assign(:page_title, "ElixirDrops | #{socket.assigns.current_user.github_username}")
  end

  defp assign_user_drop(socket, filters) do
    case Drops.get_drop(filters) do
      nil ->
        socket
        |> assign(:drop, nil)
        |> put_flash(:error, "This Drop was not found, or you can only edit your own Drops.")
        |> push_navigate(to: ~p"/")

      %Drop{} = drop ->
        socket
        |> assign(:drop, drop)
        |> assign(:page_title, "Edit Drop")
    end
  end

  @impl Phoenix.LiveView
  def handle_info(
        {Drops, [:drop, :created], %{user_id: user_id}},
        %{assigns: %{current_user: %{id: user_id}}} = socket
      ) do
    {:noreply,
     socket
     |> assign(:page, 1)
     |> DropsListHelper.assign_drops()}
  end

  def handle_info({Drops, [:drop, :created], _drop}, socket) do
    {:noreply, socket}
  end

  # The topic carries the Drops of every author. These clauses match the owner of
  # the broadcast Drop against the signed-in user; other Drops are ignored below.
  def handle_info(
        {Drops, [:drop, :screenshot_generation_started], %{user_id: user_id} = drop},
        %{assigns: %{current_user: %{id: user_id}, live_action: action}} = socket
      )
      when action in [:edit, :new] do
    screenshot = %{
      drop_short_id: drop.short_id,
      progress_value: 0,
      status: :pending,
      url: nil
    }

    send_update(FormComponent, id: "drops-form", screenshot: screenshot)

    {:noreply, socket}
  end

  def handle_info(
        {Drops, [:drop, :screenshot_generation_completion], %{user_id: user_id} = drop, progress,
         status, _metadata},
        %{assigns: %{current_user: %{id: user_id}, live_action: action}} = socket
      )
      when action in [:edit, :new] do
    screenshot = %{
      drop_short_id: drop.short_id,
      progress_value: progress,
      status: status,
      url: drop.screenshot.internal_url
    }

    send_update(FormComponent,
      id: "drops-form",
      screenshot: screenshot
    )

    {:noreply, socket}
  end

  def handle_info(
        {Drops, [:drop, :screenshot_generation_started], %{user_id: user_id}},
        %{assigns: %{current_user: %{id: user_id}}} = socket
      ) do
    {:noreply, DropsListHelper.assign_drops(socket)}
  end

  def handle_info(
        {Drops, [:drop, :screenshot_generation_completion], %{user_id: user_id} = drop, _progress,
         :completed, _metadata},
        %{assigns: %{current_user: %{id: user_id}}} = socket
      ) do
    # The broadcast drop comes straight from the worker without its :user
    # association loaded. Reload it (preloaded) before inserting; a drop that no
    # longer exists returns nil and is ignored.
    case Drops.get_drop(%{drop_id: drop.id, user_id: user_id}) do
      nil -> {:noreply, socket}
      reloaded -> {:noreply, stream_insert(socket, :drops, mark_saved(reloaded, user_id))}
    end
  end

  def handle_info(
        {Drops, [:drop, :screenshot_generation_completion], _drop, _progress, _status, _metadata},
        socket
      ) do
    {:noreply, socket}
  end

  def handle_info(
        {:new_notification, notification},
        %{assigns: %{notification_count: count}} = socket
      ) do
    {:noreply,
     socket
     |> assign(:notification_count, count + 1)
     |> stream_insert(:notifications, notification, at: 0)}
  end

  def handle_info(_message, socket) do
    {:noreply, socket}
  end

  defp mark_saved(drop, user_id), do: Bookmarks.mark_bookmarked_drop(drop, user_id)
end
