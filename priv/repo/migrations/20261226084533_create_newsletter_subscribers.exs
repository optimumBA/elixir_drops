defmodule ElixirDrops.Repo.Migrations.CreateNewsletterSubscribers do
  use Ecto.Migration

  @spec change() :: term()
  def change do
    create table(:newsletter_subscribers, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :email, :string, null: false
      add :status, :string, null: false, default: "pending"
      add :confirm_token, :string
      add :confirm_token_expires_at, :utc_datetime_usec
      add :confirmation_sent_at, :utc_datetime_usec
      add :unsubscribe_token, :string
      add :confirmed_at, :utc_datetime_usec
      add :unsubscribed_at, :utc_datetime_usec

      timestamps(type: :utc_datetime_usec)
    end

    create unique_index(:newsletter_subscribers, [:email])
    create unique_index(:newsletter_subscribers, [:confirm_token])
    create unique_index(:newsletter_subscribers, [:unsubscribe_token])
  end
end
