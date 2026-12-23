defmodule ElixirDrops.SearchTrackingHelpers do
  @moduledoc """
  Test helper for the search tracking, which runs in a supervised task.
  """

  @doc """
  Waits until the tasks recording submitted searches have finished.
  """
  @spec await_search_tracking() :: :ok
  def await_search_tracking do
    for pid <- Task.Supervisor.children(ElixirDrops.TaskSupervisor) do
      ref = Process.monitor(pid)

      receive do
        {:DOWN, ^ref, :process, _pid, _reason} -> :ok
      end
    end

    :ok
  end
end
