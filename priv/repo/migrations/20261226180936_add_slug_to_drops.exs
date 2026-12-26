defmodule ElixirDrops.Repo.Migrations.AddSlugToDrops do
  use Ecto.Migration

  import Ecto.Query, only: [from: 2]

  alias ElixirDrops.Repo.Slug

  @spec up() :: term()
  def up do
    alter table(:drops) do
      add :slug, :string
    end

    flush()

    drops_query = from(d in "drops", select: {d.id, d.title})

    drops_query
    |> repo().all()
    |> Enum.each(&backfill_drop/1)

    alter table(:drops) do
      modify :slug, :string, null: false
    end
  end

  @spec down() :: term()
  def down do
    alter table(:drops) do
      remove :slug
    end
  end

  defp backfill_drop({id, title}) do
    query = from(d in "drops", where: d.id == ^id)
    {1, nil} = repo().update_all(query, set: [slug: Slug.from_title(title)])
  end
end
