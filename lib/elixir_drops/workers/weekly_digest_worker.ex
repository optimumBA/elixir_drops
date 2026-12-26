defmodule ElixirDrops.Workers.WeeklyDigestWorker do
  @moduledoc """
  Oban cron worker that delivers the weekly ElixirDrops digest to active subscribers.
  """

  use Oban.Worker, queue: :default, max_attempts: 3

  alias ElixirDrops.Newsletter

  @impl Oban.Worker
  def perform(%Oban.Job{}) do
    Newsletter.deliver_weekly_digest()
  end
end
