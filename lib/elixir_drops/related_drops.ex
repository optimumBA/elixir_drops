defmodule ElixirDrops.RelatedDrops do
  @moduledoc """
  Deterministic server-side query for related Drops on Drop detail pages.
  """

  import Ecto.Query

  alias ElixirDrops.Drops
  alias ElixirDrops.Drops.Drop
  alias ElixirDrops.Repo

  @lexical_rank_fragment "COALESCE(ts_rank(?, plainto_tsquery('english', ?)), 0)"

  @tag_overlap_fragment """
  COALESCE((SELECT count(DISTINCT tag) FROM unnest(?) AS tag WHERE tag = ANY(?::varchar[])), 0)
  """

  @type drop :: Drop.t()
  @type limit :: integer()

  @doc """
  Lists published Drops related to `drop` by shared tags or lexical relevance,
  ordered deterministically without padding unrelated results.
  """
  @spec list(drop(), limit()) :: [drop()]
  def list(drop, limit \\ 3)

  def list(%Drop{}, limit) when limit <= 0, do: []

  def list(%Drop{id: id} = drop, limit) when is_integer(limit) do
    tags =
      drop.tags
      |> List.wrap()
      |> Enum.uniq()

    lexical_query = build_lexical_query(drop)

    if tags == [] and lexical_query == "" do
      []
    else
      Drops.published_query()
      |> where([drop: d], d.id != ^id)
      |> where(
        [drop: d],
        fragment("? && ?::varchar[]", d.tags, ^tags) or
          fragment("? @@ plainto_tsquery('english', ?)", d.search_vector, ^lexical_query)
      )
      |> order_by(
        [drop: d],
        desc: fragment(@tag_overlap_fragment, d.tags, ^tags),
        desc: fragment(@lexical_rank_fragment, d.search_vector, ^lexical_query),
        desc: d.inserted_at,
        desc: d.id
      )
      |> limit(^limit)
      |> preload([:user])
      |> Repo.all()
    end
  end

  defp build_lexical_query(%Drop{title: title, tags: tags}) do
    [title | List.wrap(tags)]
    |> Enum.reject(&is_nil/1)
    |> Enum.map(&String.trim/1)
    |> Enum.reject(&(&1 == ""))
    |> Enum.join(" ")
  end
end
