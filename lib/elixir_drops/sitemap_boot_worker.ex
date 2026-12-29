defmodule ElixirDrops.SitemapBootWorker do
  @moduledoc false

  use Task, restart: :temporary

  alias ElixirDrops.Sitemap

  require Logger

  @type generator :: (-> {:ok, Sitemap.path()} | {:error, Sitemap.error_reason()})
  @type option :: {:enabled, boolean()} | {:generator, generator()}
  @type options :: [option()]
  @type process_id :: pid()

  @spec start_link(options()) :: {:ok, process_id()} | :ignore
  def start_link(opts \\ []) do
    if Keyword.get(opts, :enabled, true) do
      generator = Keyword.get(opts, :generator, &Sitemap.generate_full/0)
      Task.start_link(fn -> regenerate(generator) end)
    else
      :ignore
    end
  end

  @spec regenerate(generator()) :: :ok
  def regenerate(generator \\ &Sitemap.generate_full/0) do
    case generator.() do
      {:ok, _path} ->
        :ok

      {:error, reason} ->
        Logger.warning("Boot sitemap generation failed: #{inspect(reason)}")
        :ok
    end
  rescue
    error ->
      Logger.warning("Boot sitemap generation raised: #{Exception.message(error)}")
      :ok
  catch
    :exit, reason ->
      Logger.warning("Boot sitemap generation exited: #{inspect(reason)}")
      :ok
  end
end
