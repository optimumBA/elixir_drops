defmodule ElixirDrops.Repo.Migrations.CreateNewsletterDigestDeliveries do
  use Ecto.Migration

  @spec change() :: term()
  def change do
    create table(:newsletter_digest_deliveries, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :iso_week, :string, null: false

      add :newsletter_subscriber_id,
          references(:newsletter_subscribers, type: :binary_id, on_delete: :delete_all),
          null: false

      timestamps(type: :utc_datetime_usec, updated_at: false)
    end

    create unique_index(:newsletter_digest_deliveries, [:newsletter_subscriber_id, :iso_week])
  end
end
