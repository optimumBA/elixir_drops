defmodule ElixirDrops.Newsletter.NewsletterSubscriber do
  @moduledoc """
  Schema for double-opt-in newsletter subscribers.
  """

  use Ecto.Schema

  import Ecto.Changeset

  @type attrs :: map()
  @type changeset :: Ecto.Changeset.t()
  @type t :: %__MODULE__{}
  @type text :: String.t()

  @email_format ~r/^[^\s@]+@[^\s@]+\.[^\s@]+$/
  @email_max_length 254
  @statuses ~w(active pending unsubscribed)

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id
  schema "newsletter_subscribers" do
    field :confirm_token, :string
    field :confirm_token_expires_at, :utc_datetime_usec
    field :confirmation_sent_at, :utc_datetime_usec
    field :confirmed_at, :utc_datetime_usec
    field :email, :string
    field :status, :string, default: "pending"
    field :unsubscribe_token, :string
    field :unsubscribed_at, :utc_datetime_usec

    timestamps(type: :utc_datetime_usec)
  end

  @doc """
  Normalizes an email address by trimming surrounding whitespace and lowercasing.
  """
  @spec normalize_email(term()) :: text() | nil
  def normalize_email(email) when is_binary(email) do
    email
    |> String.trim()
    |> String.downcase()
  end

  def normalize_email(_email), do: nil

  @doc """
  Builds a changeset for creating or updating a newsletter subscriber.
  """
  @spec changeset(t(), attrs()) :: changeset()
  def changeset(%__MODULE__{} = subscriber, attrs) do
    subscriber
    |> cast(attrs, [
      :confirm_token,
      :confirm_token_expires_at,
      :confirmation_sent_at,
      :confirmed_at,
      :email,
      :status,
      :unsubscribe_token,
      :unsubscribed_at
    ])
    |> update_change(:email, &normalize_email/1)
    |> validate_required([:email, :status])
    |> validate_length(:email, max: @email_max_length)
    |> validate_format(:email, @email_format)
    |> validate_inclusion(:status, @statuses)
    |> unique_constraint(:email)
  end

  @doc """
  Validates an email address input without persisting a subscriber.
  """
  @spec email_changeset(attrs()) :: changeset()
  def email_changeset(attrs) do
    %__MODULE__{}
    |> cast(attrs, [:email])
    |> update_change(:email, &normalize_email/1)
    |> validate_required([:email])
    |> validate_length(:email, max: @email_max_length)
    |> validate_format(:email, @email_format)
  end
end
