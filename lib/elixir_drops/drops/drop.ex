defmodule ElixirDrops.Drops.Drop do
  @moduledoc false

  use Ecto.Schema

  import Ecto.Changeset

  alias ElixirDrops.Accounts.User
  alias ElixirDrops.Drops.Screenshot
  alias ElixirDrops.DropTags

  @type attrs :: map()
  @type changeset :: Ecto.Changeset.t()
  @type t :: %__MODULE__{}

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id
  schema "drops" do
    field :body, :string
    field :bookmark_id, :binary_id, virtual: true
    field :bookmarked, :boolean, virtual: true, default: false
    field :bookmarked_at, :utc_datetime_usec, virtual: true
    field :comment_count, :integer, virtual: true
    field :relevance_rank, :float, virtual: true
    embeds_one :screenshot, Screenshot, on_replace: :update
    field :search_vector, :string, load_in_query: false
    field :short_id, :string
    field :tags, {:array, :string}, default: []
    field :title, :string

    belongs_to :user, User

    timestamps()
  end

  @spec changeset(t(), attrs()) :: changeset()
  def changeset(%__MODULE__{} = drop, attrs \\ %{}) do
    drop
    |> cast(attrs, [:body, :short_id, :tags, :title, :user_id])
    |> DropTags.validate_tags()
    |> cast_embed(:screenshot)
    |> validate_required([:body, :short_id, :title])
    |> validate_length(:title, max: 255)
    |> unique_constraint(:short_id)
  end
end
