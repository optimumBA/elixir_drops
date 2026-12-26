defmodule ElixirDrops.Newsletter.RateLimiter do
  @moduledoc """
  Sliding-window per-IP rate limiter for newsletter subscription requests.
  """

  use GenServer

  @type client_ip :: :inet.ip_address() | String.t()
  @type option ::
          {:max_requests, pos_integer()}
          | {:name, GenServer.name() | nil}
          | {:window_ms, pos_integer()}
  @type options :: [option()]
  @type server :: GenServer.server()

  @default_max_requests 10
  @default_window_ms 3_600_000

  @doc """
  Starts the rate limiter process.
  """
  @spec start_link(options()) :: GenServer.on_start()
  def start_link(opts \\ []) do
    case Keyword.get(opts, :name, __MODULE__) do
      nil -> GenServer.start_link(__MODULE__, opts)
      name -> GenServer.start_link(__MODULE__, opts, name: name)
    end
  end

  @doc """
  Checks whether a request from `client_ip` is within the hourly limit and records it if allowed.
  """
  @spec allow?(client_ip(), server()) :: boolean()
  def allow?(client_ip, server \\ __MODULE__) do
    now = System.monotonic_time(:millisecond)
    GenServer.call(server, {:allow, normalize_ip(client_ip), now})
  end

  @doc """
  Clears all tracked IP windows.
  """
  @spec reset(server()) :: :ok
  def reset(server \\ __MODULE__) do
    GenServer.call(server, :reset)
  end

  @impl GenServer
  def init(opts) do
    state = %{
      entries: %{},
      max_requests: Keyword.get(opts, :max_requests, @default_max_requests),
      window_ms: Keyword.get(opts, :window_ms, @default_window_ms)
    }

    {:ok, state}
  end

  @impl GenServer
  def handle_call({:allow, ip_key, now}, _from, state) do
    cutoff = now - state.window_ms

    recent =
      state.entries
      |> Map.get(ip_key, [])
      |> Enum.filter(&(&1 > cutoff))

    if length(recent) < state.max_requests do
      updated_entries = Map.put(state.entries, ip_key, [now | recent])
      {:reply, true, %{state | entries: updated_entries}}
    else
      updated_entries = update_entry(state.entries, ip_key, recent)
      {:reply, false, %{state | entries: updated_entries}}
    end
  end

  def handle_call(:reset, _from, state) do
    {:reply, :ok, %{state | entries: %{}}}
  end

  defp update_entry(entries, ip_key, []), do: Map.delete(entries, ip_key)
  defp update_entry(entries, ip_key, recent), do: Map.put(entries, ip_key, recent)

  defp normalize_ip(ip) when is_tuple(ip) do
    ip
    |> :inet.ntoa()
    |> List.to_string()
  end

  defp normalize_ip(ip) when is_binary(ip), do: ip
end
