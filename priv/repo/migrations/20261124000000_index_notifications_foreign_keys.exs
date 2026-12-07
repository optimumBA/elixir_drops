defmodule ElixirDrops.Repo.Migrations.IndexNotificationsForeignKeys do
  use Ecto.Migration

  @spec change() :: term()
  def change do
    create index(:notifications, [:recipient_id])
    create index(:notifications, [:actor_id])
    create index(:notifications, [:comment_id])
  end
end
