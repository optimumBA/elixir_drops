defmodule ElixirDrops.DropTags do
  @moduledoc """
  The topic tags of a Drop: their stored form and the rules a list of them follows.
  """

  import Ecto.Changeset

  @max_count 5
  @max_length 40
  @format ~r/\A[a-z0-9-]+\z/

  @type changeset :: Ecto.Changeset.t()
  @type tag :: String.t()

  @doc """
  Normalizes a change of `:tags` and rejects the tags that break the rules.
  """
  @spec validate_tags(changeset()) :: changeset()
  def validate_tags(changeset) do
    changeset
    |> update_change(:tags, &normalize/1)
    |> validate_length(:tags, max: @max_count, message: "may have at most %{count} tags")
    |> validate_change(:tags, fn :tags, tags -> Enum.flat_map(tags, &tag_errors/1) end)
  end

  @doc """
  Brings tags to their stored form: trimmed, lowercased, with spaces and
  underscores replaced by `-`, without blanks and duplicates, in the given order.

  It does not reject anything; `validate_tags/1` does that.

      iex> ElixirDrops.DropTags.normalize(["Phoenix LiveView", " ", "ecto_sql", "ECTO-SQL"])
      ["phoenix-liveview", "ecto-sql"]

  """
  @spec normalize([tag() | nil] | nil) :: [tag()]
  def normalize(nil), do: []

  def normalize(tags) do
    tags
    |> Enum.map(&normalize_tag/1)
    |> Enum.reject(&(&1 == ""))
    |> Enum.uniq()
  end

  @doc """
  Tells whether a string is a tag as it can be stored.
  """
  @spec valid?(tag()) :: boolean()
  def valid?(tag), do: tag_errors(tag) == []

  defp normalize_tag(nil), do: ""

  defp normalize_tag(tag) do
    tag
    |> String.trim()
    |> String.downcase()
    |> String.replace(~r/[\s_]+/u, "-")
  end

  defp tag_errors(tag) do
    cond do
      not (tag =~ @format) ->
        [tags: {"%{tag} may only use the letters a-z, numbers and hyphens", tag: tag}]

      String.length(tag) > @max_length ->
        [tags: {"%{tag} is longer than %{max} characters", tag: tag, max: @max_length}]

      true ->
        []
    end
  end
end
