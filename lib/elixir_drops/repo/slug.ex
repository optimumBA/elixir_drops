defmodule ElixirDrops.Repo.Slug do
  @moduledoc """
  The URL slug of a title, as stored in the database.

  Shared by the `Drop` changeset and the migration that filled existing rows, so
  it must stay a pure function with no schema or context dependency.
  """

  @type text :: String.t()

  @doc """
  Builds a slug: lowercase ASCII letters and digits, with every other run of
  characters replaced by a single `-`. Accents are removed. A title with nothing
  left gives `"drop"`.
  """
  @spec from_title(text()) :: text()
  def from_title(title) when is_binary(title) do
    slug =
      title
      |> String.normalize(:nfd)
      |> String.replace(~r/\p{M}/u, "")
      |> String.downcase()
      |> String.replace(~r/[^a-z0-9]+/, "-")
      |> String.trim("-")

    if slug == "", do: "drop", else: slug
  end
end
