defmodule ElixirDrops.Repo.Migrations.AddShortIdToUsers do
  use Ecto.Migration

  import Ecto.Query, only: [from: 2]

  @allowed_chars ~c"ABCDEFGHJKLMNPQRTUVWXYZabcdefghijkmnopqrstuvwxyz12346789"

  @spec up() :: term()
  def up do
    alter table(:users) do
      add :short_id, :string
    end

    flush()

    id_query = from(u in "users", select: u.id)
    ids = repo().all(id_query)
    _used = Enum.reduce(ids, MapSet.new(), &backfill_user/2)

    alter table(:users) do
      modify :short_id, :string, null: false
    end

    create unique_index(:users, [:short_id])
  end

  @spec down() :: term()
  def down do
    drop_if_exists unique_index(:users, [:short_id])

    alter table(:users) do
      remove :short_id
    end
  end

  defp backfill_user(id, used) do
    short_id = unique_short_id(used)
    query = from(u in "users", where: u.id == ^id)
    {1, nil} = repo().update_all(query, set: [short_id: short_id])

    MapSet.put(used, short_id)
  end

  defp unique_short_id(used) do
    short_id =
      @allowed_chars
      |> Enum.shuffle()
      |> Enum.take(8)
      |> List.to_string()

    if MapSet.member?(used, short_id), do: unique_short_id(used), else: short_id
  end
end
