defmodule ElixirDrops.Newsletter.NewsletterDigestDelivery do
  @moduledoc """
  Schema recording weekly digest deliveries per subscriber and ISO week.
  """

  use Ecto.Schema

  import Ecto.Changeset

  alias ElixirDrops.Newsletter.NewsletterSubscriber

  @type attrs :: map()
  @type changeset :: Ecto.Changeset.t()
  @type t :: %__MODULE__{}

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id
  schema "newsletter_digest_deliveries" do
    field :iso_week, :string

    belongs_to :newsletter_subscriber, NewsletterSubscriber

    timestamps(type: :utc_datetime_usec, updated_at: false)
  end

  @doc """
  Builds a changeset for recording a weekly digest delivery.
  """
  @spec changeset(t(), attrs()) :: changeset()
  def changeset(%__MODULE__{} = delivery, attrs) do
    delivery
    |> cast(attrs, [:iso_week, :newsletter_subscriber_id])
    |> validate_required([:iso_week, :newsletter_subscriber_id])
    |> foreign_key_constraint(:newsletter_subscriber_id)
    |> unique_constraint([:newsletter_subscriber_id, :iso_week])
  end
end
