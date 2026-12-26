defmodule ElixirDrops.SearchSuggestionsDedup do
  @moduledoc """
  Collapses repeated searches in a user's search history.
  """

  alias ElixirDrops.Search.SearchHistory

  @type limit :: non_neg_integer()
  @type search_history :: SearchHistory.t()

  @doc """
  Returns up to `limit` entries, one per identical `query`.

  Keeps the first entry of each query and the given order, so a newest-first list
  yields the newest search of every query.
  """
  @spec take_unique([search_history()], limit()) :: [search_history()]
  def take_unique(history, limit) do
    history
    |> Enum.uniq_by(& &1.query)
    |> Enum.take(limit)
  end
end
