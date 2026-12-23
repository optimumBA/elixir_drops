defmodule ElixirDropsWeb.SearchHelper do
  @moduledoc """
  Shared search functionality for LiveViews.
  """

  import Phoenix.Component, only: [assign: 3]

  alias ElixirDrops.Drops
  alias ElixirDrops.Search

  @type assign_key :: atom()
  @type filters :: map()
  @type id :: binary()
  @type query :: String.t()
  @type socket :: Phoenix.LiveView.Socket.t()
  @type suggestion :: map()

  @doc """
  Filters for a home-page search (completed and skipped Drops matching `query`).
  """
  @spec home_search_filters(query()) :: filters()
  def home_search_filters(query) do
    %{screenshot_status: [:completed, :skipped], search: query}
  end

  @doc """
  Tracks search history and popular searches for a given query.
  """
  @spec track_search(query(), socket(), filters()) :: :ok
  def track_search(query, socket, filters) do
    trimmed_query =
      query
      |> to_string()
      |> String.trim()

    # Track search history and popular searches
    if trimmed_query != "" do
      track_search_for_user(trimmed_query, socket.assigns.current_user, filters)
    end

    :ok
  end

  defp track_search_for_user(query, nil, _filters) do
    # For unauthenticated users, only track popular searches
    Task.Supervisor.start_child(ElixirDrops.TaskSupervisor, fn ->
      Search.track_popular_search(query)
    end)
  end

  defp track_search_for_user(query, user, filters) do
    # Count matching drops for the query without any pagination cursor
    count_filters =
      filters
      |> Map.drop([:search_after, :older_than, :newer_than])
      |> Map.put(:search, query)

    drops_count = length(Drops.list_drops(count_filters, 100))

    Task.Supervisor.start_child(ElixirDrops.TaskSupervisor, fn ->
      Search.create_search_history(%{
        user_id: user.id,
        query: query,
        results_count: drops_count
      })

      Search.track_popular_search(query)
    end)
  end

  @doc """
  Gets recent search history suggestions for focus event.
  Returns tuple of {suggestions, show_suggestions_flag}.
  """
  @spec get_focus_search_suggestions(id() | nil) :: {list(suggestion()), boolean()}
  def get_focus_search_suggestions(user_id) do
    # Use get_search_suggestions with empty query to get initial suggestions
    suggestions = Search.get_search_suggestions(user_id, "")
    {suggestions, suggestions != []}
  end

  @doc """
  Handles focus search input event for both authenticated and unauthenticated users.
  """
  @spec handle_focus_search_input(socket(), assign_key()) ::
          {:noreply, socket()}
  def handle_focus_search_input(socket, suggestions_assign_key) do
    if socket.assigns.current_user do
      user_id = socket.assigns.current_user.id
      {suggestions, show_suggestions?} = get_focus_search_suggestions(user_id)

      {:noreply,
       socket
       |> assign(suggestions_assign_key, suggestions)
       |> assign(:show_suggestions?, show_suggestions?)}
    else
      # For unauthenticated users, show top popular searches
      suggestions =
        Search.list_popular_searches()
        |> Enum.take(5)
        |> Enum.map(&%{query: &1.query, type: :popular})

      {:noreply,
       socket
       |> assign(suggestions_assign_key, suggestions)
       |> assign(:show_suggestions?, suggestions != [])}
    end
  end

  @doc """
  Handles delete search history event.
  """
  @spec handle_delete_search_history(id(), socket(), assign_key()) ::
          {:noreply, socket()}
  def handle_delete_search_history(id, socket, suggestions_assign_key) do
    if socket.assigns.current_user do
      case Search.delete_search_history(id, socket.assigns.current_user.id) do
        {:ok, _search_history} ->
          # Re-fetch suggestions to update the list
          user_id = socket.assigns.current_user.id
          {suggestions, _show?} = get_focus_search_suggestions(user_id)
          {:noreply, assign(socket, suggestions_assign_key, suggestions)}

        {:error, _reason} ->
          {:noreply, socket}
      end
    else
      {:noreply, socket}
    end
  end

  @doc """
  Initializes search-related assigns for LiveView mount.
  """
  @spec initialize_search_assigns(socket(), id() | nil) ::
          socket()
  def initialize_search_assigns(socket, current_user_id) do
    {initial_suggestions, _show_suggestions?} = get_focus_search_suggestions(current_user_id)

    socket
    |> assign(:navbar_search_query, "")
    |> assign(:search_suggestions, initial_suggestions)
    |> assign(:searching, false)
    |> assign(:show_suggestions?, false)
  end

  @doc """
  Initializes search-related assigns for user profile LiveView mount (includes profile search).
  """
  @spec initialize_profile_search_assigns(socket(), id() | nil) ::
          socket()
  def initialize_profile_search_assigns(socket, current_user_id) do
    {initial_suggestions, _show_suggestions?} = get_focus_search_suggestions(current_user_id)

    socket
    |> assign(:navbar_search_query, "")
    |> assign(:profile_search_suggestions, initial_suggestions)
    |> assign(:search_suggestions, initial_suggestions)
    |> assign(:searching, false)
    |> assign(:show_profile_suggestions?, false)
    |> assign(:show_suggestions?, false)
  end
end
